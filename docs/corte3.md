# Corte 3 — Contenido para el documento (§21 a §29)

> Texto listo para pegar en el Word. Los bloques de código van en cuadro de texto con fuente Courier.
> Las capturas referenciadas están en `docs/img/`.

---

## 21. Implementación de la base de datos — DDL

La base de datos se implementó en PostgreSQL 17, alojado en Supabase (plan gratuito). El código completo está en la carpeta `db/` del repositorio y se ejecuta en el SQL Editor de Supabase en orden numérico.

### 21.1 Estructura de archivos SQL

| Archivo | Contenido |
|---|---|
| db/01_schema.sql | CREATE TABLE de las 19 tablas, en orden de dependencia. |
| db/02_constraints.sql | UNIQUE, CHECK e índices (Tabla 42). |
| db/03_views.sql | 5 vistas con `security_invoker = true` para que respeten RLS. |
| db/04_functions.sql | Funciones de negocio (edad, disponibilidad, total factura) y de seguridad (`get_current_role()`). |
| db/05_procedures.sql | Procedimientos `sp_registrar_consulta_completa` y `sp_cancelar_cita`, más las funciones RPC que los invocan. |
| db/06_triggers.sql | Auditoría, validación de citas, protección de facturas pagadas, apertura de historia clínica, enlace con Supabase Auth. |
| db/07_security.sql | REVOKE/GRANT y 40+ políticas RLS por rol. |
| db/08_seed.sql | Datos de prueba: 6 roles, 32 permisos, 4 especialidades, 4 profesionales, 8 pacientes, 5 servicios, citas, consultas, facturas y 7 usuarios. |
| db/09_test_queries.sql | Pruebas funcionales, de seguridad, de integridad y EXPLAIN ANALYZE. |

### 21.2 Fragmentos representativos

**Tabla pacientes**
```sql
CREATE TABLE pacientes (
  id_paciente  SERIAL PRIMARY KEY,
  documento    VARCHAR(20) NOT NULL,
  tipo_doc     VARCHAR(5)  NOT NULL DEFAULT 'CC',
  nombre       VARCHAR(60) NOT NULL,
  apellido     VARCHAR(60) NOT NULL,
  fecha_nac    DATE NOT NULL,
  telefono     VARCHAR(20),
  email        VARCHAR(120),
  direccion    VARCHAR(150),
  antecedentes TEXT,
  estado       BOOLEAN NOT NULL DEFAULT TRUE
);
ALTER TABLE pacientes ADD CONSTRAINT uq_pacientes_documento UNIQUE (documento);
ALTER TABLE pacientes ADD CONSTRAINT ck_pacientes_tipo_doc CHECK (tipo_doc IN ('CC','TI','CE','RC','PA'));
ALTER TABLE pacientes ADD CONSTRAINT ck_pacientes_fecha_nac CHECK (fecha_nac <= CURRENT_DATE);
CREATE INDEX IF NOT EXISTS idx_pacientes_documento ON pacientes (documento);
```

**Tabla citas** (el solapamiento de horarios se controla con el trigger `trg_validar_cita`, §22.4, porque depende de la duración de la cita y del estado)
```sql
CREATE TABLE citas (
  id_cita         SERIAL PRIMARY KEY,
  fecha_hora      TIMESTAMPTZ NOT NULL,
  estado          VARCHAR(12) NOT NULL DEFAULT 'PROGRAMADA',
  motivo_consulta VARCHAR(300),
  id_paciente     INTEGER NOT NULL REFERENCES pacientes(id_paciente),
  id_profesional  INTEGER NOT NULL REFERENCES profesionales(id_profesional),
  id_especialidad INTEGER REFERENCES especialidades(id_especialidad)
);
ALTER TABLE citas ADD CONSTRAINT ck_citas_estado
  CHECK (estado IN ('PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA'));
CREATE INDEX IF NOT EXISTS idx_citas_fecha_hora ON citas (fecha_hora, id_profesional);
```

**Tabla auditoria_log**
```sql
CREATE TABLE auditoria_log (
  id_log        BIGSERIAL PRIMARY KEY,
  tabla         VARCHAR(60) NOT NULL,
  id_registro   VARCHAR(50),
  operacion     VARCHAR(10) NOT NULL,
  fecha_hora    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  usuario_bd    VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
  ip            INET,
  valor_antes   JSONB,
  valor_despues JSONB,
  id_usuario    INTEGER REFERENCES usuarios(id_usuario) ON DELETE SET NULL
);
ALTER TABLE auditoria_log ADD CONSTRAINT ck_auditoria_operacion
  CHECK (operacion IN ('INSERT','UPDATE','DELETE','LOGIN'));
CREATE INDEX IF NOT EXISTS idx_auditoria_fecha ON auditoria_log (fecha_hora);
```
Ningún rol de la aplicación puede escribir en esta tabla (`REVOKE INSERT, UPDATE, DELETE ON auditoria_log FROM authenticated`); solo la llena el trigger `fn_auditoria`, que guarda la fila completa antes y después del cambio en formato JSONB, la IP del cliente y el usuario de la aplicación que hizo la operación.

---

## 22. Objetos de base de datos

### 22.1 Vistas

| Vista | Propósito | Tablas |
|---|---|---|
| v_pacientes_activos | Pacientes activos con edad calculada. | pacientes |
| v_agenda_medico | Citas con datos del paciente, profesional y especialidad. | citas, pacientes, profesionales, especialidades |
| v_historia_clinica | Cronología de consultas con diagnósticos, tratamientos, medicamentos y procedimientos. | historias_clinicas, consultas, diagnosticos, tratamientos, medicamentos_rec, procedimientos, profesionales |
| v_facturas_pendientes | Facturas no pagadas ni anuladas. | facturas, pacientes |
| v_disponibilidad_medico | Franjas de 30 min libres (lun–sáb, 8:00–17:30, próximos 7 días). | profesionales, citas |

Todas se crean con `WITH (security_invoker = true)`: la vista se ejecuta con los permisos de quien consulta, de modo que las políticas RLS también se aplican sobre ella.

```sql
CREATE OR REPLACE VIEW v_agenda_medico WITH (security_invoker = true) AS
SELECT c.id_cita, c.fecha_hora, c.estado, c.motivo_consulta,
       c.id_profesional, pr.nombre || ' ' || pr.apellido AS profesional,
       c.id_paciente, pa.documento, pa.nombre || ' ' || pa.apellido AS paciente,
       e.nombre AS especialidad
FROM citas c
JOIN pacientes pa     ON pa.id_paciente = c.id_paciente
JOIN profesionales pr ON pr.id_profesional = c.id_profesional
LEFT JOIN especialidades e ON e.id_especialidad = c.id_especialidad;
```

```sql
CREATE OR REPLACE VIEW v_historia_clinica WITH (security_invoker = true) AS
SELECT h.id_historia, h.id_paciente, co.id_consulta, co.fecha_hora,
       pr.nombre || ' ' || pr.apellido AS profesional,
       co.presion_sistolica, co.presion_diastolica, co.temperatura,
       co.frecuencia_cardiaca, co.peso_kg, co.talla_cm, co.observaciones,
       (SELECT string_agg(d.codigo_cie10 || ' ' || d.descripcion, '; ')
          FROM diagnosticos d WHERE d.id_consulta = co.id_consulta) AS diagnosticos,
       (SELECT string_agg(t.descripcion, '; ')
          FROM tratamientos t WHERE t.id_consulta = co.id_consulta) AS tratamientos,
       ...
FROM historias_clinicas h
JOIN consultas co     ON co.id_paciente = h.id_paciente
JOIN profesionales pr ON pr.id_profesional = co.id_profesional;
```

### 22.2 Funciones

- **calcular_edad(p_fecha_nac DATE) RETURNS INTEGER**: edad en años cumplidos. La usa la pantalla de inicio del paciente vía `supabase.rpc('calcular_edad')`.
```sql
CREATE FUNCTION calcular_edad(p_fecha_nac DATE) RETURNS INTEGER
LANGUAGE sql IMMUTABLE AS $$
  SELECT date_part('year', age(CURRENT_DATE, p_fecha_nac))::int;
$$;
```
- **medico_disponible(p_id_profesional INT, p_fecha_hora TIMESTAMPTZ, p_excluir_cita INT) RETURNS BOOLEAN**: TRUE si el profesional está activo y no tiene otra cita no cancelada que se cruce con la franja de 30 minutos. La usan el botón "Verificar disponibilidad" y el trigger de citas.
```sql
SELECT EXISTS (SELECT 1 FROM profesionales WHERE id_profesional = p_id_profesional AND estado)
   AND NOT EXISTS (
     SELECT 1 FROM citas
     WHERE id_profesional = p_id_profesional AND estado <> 'CANCELADA'
       AND id_cita IS DISTINCT FROM p_excluir_cita
       AND fecha_hora < p_fecha_hora + interval '30 min'
       AND fecha_hora + interval '30 min' > p_fecha_hora);
```
- **total_factura(p_id_factura INT) RETURNS NUMERIC**: suma de los subtotales del detalle (el subtotal es una columna generada `cantidad * valor_unitario`).
- **get_current_role() RETURNS TEXT**, **mi_profesional()**, **mi_paciente()**, **medico_atiende(p_id_paciente)**: funciones `SECURITY DEFINER` que traducen el usuario autenticado (`auth.uid()`) a su rol y vínculos; las usan las políticas RLS (§23.3).
- **generar_factura(p_id_paciente, p_items JSONB)**, **anular_factura(id, motivo)**, **registrar_signos_vitales(...)**: funciones transaccionales llamadas desde la app.

### 22.3 Procedimientos almacenados

PostgREST (la API de Supabase) solo expone funciones, así que cada procedimiento tiene una función homónima que lo invoca con `CALL`.

**sp_registrar_consulta_completa(p_id_cita, p_observaciones, p_diagnosticos JSONB, p_tratamientos JSONB, p_medicamentos JSONB, p_procedimientos JSONB)**: en una sola transacción valida que quien registra es el médico asignado a la cita, que la cita esté activa y que haya al menos un diagnóstico; crea o completa la fila de `consultas` (el enfermero pudo haber registrado antes los signos vitales), inserta diagnósticos, tratamientos, medicamentos y procedimientos, y pasa la cita a ATENDIDA. Si cualquier paso falla, no se guarda nada.
```sql
SELECT * INTO v_cita FROM citas WHERE id_cita = p_id_cita FOR UPDATE;
IF v_cita.id_profesional IS DISTINCT FROM mi_profesional() THEN
  RAISE EXCEPTION 'Solo el médico asignado a la cita puede registrar la consulta';
END IF;
INSERT INTO consultas (id_cita, id_profesional, id_paciente, observaciones)
VALUES (p_id_cita, v_cita.id_profesional, v_cita.id_paciente, p_observaciones)
ON CONFLICT (id_cita) DO UPDATE SET observaciones = EXCLUDED.observaciones
RETURNING id_consulta INTO v_id_consulta;
INSERT INTO diagnosticos (codigo_cie10, descripcion, tipo, id_consulta)
SELECT x->>'codigo_cie10', x->>'descripcion', COALESCE(x->>'tipo','PRINCIPAL'), v_id_consulta
FROM jsonb_array_elements(p_diagnosticos) x;
-- ... tratamientos, medicamentos, procedimientos ...
UPDATE citas SET estado = 'ATENDIDA' WHERE id_cita = p_id_cita;
```

**sp_cancelar_cita(p_id_cita)**: verifica que quien cancela sea administrador, recepcionista o el médico de la cita, y cambia el estado a CANCELADA. El trigger de auditoría deja el registro con el estado anterior y el nuevo.

### 22.4 Triggers

| Trigger | Tabla / momento | Qué hace |
|---|---|---|
| trg_aud_* (7) | pacientes, profesionales, citas, consultas, diagnosticos, facturas, usuarios — AFTER INSERT/UPDATE/DELETE | Llama a `fn_auditoria()`, que escribe en `auditoria_log` la tabla, el id, la operación, la IP, el usuario y las filas antes/después en JSONB. |
| trg_validar_cita | citas — BEFORE INSERT/UPDATE | Impide doble agenda del médico y del paciente, citas con profesional inactivo y cambios de estado inválidos (solo PROGRAMADA→CONFIRMADA/CANCELADA y CONFIRMADA→ATENDIDA/CANCELADA). |
| trg_proteger_factura | facturas — BEFORE DELETE | Rechaza borrar una factura pagada (debe anularse). |
| trg_crear_historia | pacientes — AFTER INSERT | Abre automáticamente la historia clínica (relación 1:1). |
| trg_vincular_auth | auth.users — AFTER INSERT | Enlaza el usuario creado en Supabase Auth con la fila de `usuarios` que tenga el mismo email. |

```sql
CREATE FUNCTION fn_validar_cita() RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.estado <> OLD.estado THEN
    IF NOT ((OLD.estado = 'PROGRAMADA' AND NEW.estado IN ('CONFIRMADA','CANCELADA'))
         OR (OLD.estado = 'CONFIRMADA' AND NEW.estado IN ('ATENDIDA','CANCELADA'))) THEN
      RAISE EXCEPTION 'Cambio de estado no permitido: % → %', OLD.estado, NEW.estado;
    END IF;
  END IF;
  IF NEW.estado IN ('PROGRAMADA','CONFIRMADA') AND (...cambió horario o es nueva...) THEN
    IF NOT medico_disponible(NEW.id_profesional, NEW.fecha_hora, NEW.id_cita) THEN
      RAISE EXCEPTION 'Solapamiento: el médico ya tiene una cita en ese horario';
    END IF;
    -- también valida que el paciente no tenga otra cita activa a la misma hora
  END IF;
  RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validar_cita BEFORE INSERT OR UPDATE ON citas
FOR EACH ROW EXECUTE FUNCTION fn_validar_cita();
```

---

## 23. Seguridad: roles, permisos y auditoría

### 23.1 Roles y permisos
Los 6 roles (ADMINISTRADOR, MEDICO, RECEPCIONISTA, FACTURADOR, PACIENTE, ENFERMERO) están en la tabla `roles`; los permisos por módulo y acción en `permisos` y `rol_permiso`. En PostgreSQL se aplican en dos capas:
1. **GRANT/REVOKE** sobre los roles de conexión de Supabase: `anon` (sin sesión) no tiene ningún acceso; `authenticated` no puede escribir en `auditoria_log` ni borrar facturas.
2. **RLS** sobre las 19 tablas: cada política consulta el rol de negocio con `get_current_role()`.

La matriz aplicada corresponde a la Tabla 37, más el rol ENFERMERO: lectura de citas y pacientes del día y registro de signos vitales mediante `registrar_signos_vitales()`.

### 23.2 Políticas RLS implementadas
```sql
-- Administrador: acceso completo (se crea en un bucle para todas las tablas)
CREATE POLICY admin_all ON <tabla> FOR ALL TO authenticated
  USING (get_current_role() = 'ADMINISTRADOR') WITH CHECK (get_current_role() = 'ADMINISTRADOR');

-- MÉDICO sobre consultas: solo las suyas o las de pacientes que atiende
CREATE POLICY medico_consultas ON consultas FOR ALL TO authenticated
  USING (get_current_role() = 'MEDICO' AND (id_profesional = mi_profesional() OR medico_atiende(id_paciente)))
  WITH CHECK (get_current_role() = 'MEDICO' AND id_profesional = mi_profesional());

-- PACIENTE sobre su historia clínica, sus citas y sus facturas
CREATE POLICY paciente_consultas ON consultas FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());
CREATE POLICY paciente_facturas ON facturas FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());

-- RECEPCIONISTA sobre citas: gestión completa
CREATE POLICY recep_citas ON citas FOR ALL TO authenticated
  USING (get_current_role() = 'RECEPCIONISTA') WITH CHECK (get_current_role() = 'RECEPCIONISTA');

-- ENFERMERO: solo las citas del día (hora de Colombia)
CREATE POLICY enfermero_citas ON citas FOR SELECT TO authenticated
  USING (get_current_role() = 'ENFERMERO'
         AND (fecha_hora AT TIME ZONE 'America/Bogota')::date = (NOW() AT TIME ZONE 'America/Bogota')::date);
```

### 23.3 Mecanismo de autenticación
1. **Registro**: el administrador crea la fila en `usuarios` (username, email, rol, vínculo con profesional o paciente) desde la pantalla "Usuarios y auditoría", y crea el mismo email en Supabase Auth. El trigger `trg_vincular_auth` copia el `id` de `auth.users` en `usuarios.auth_uid`.
2. **Contraseña**: Supabase Auth la almacena con hash bcrypt en `auth.users`; la tabla `usuarios` nunca guarda la contraseña en texto plano (RNF09).
3. **Login**: la app llama a `supabase.auth.signInWithPassword()`; Supabase devuelve un JWT firmado cuyo claim `sub` es el `auth.uid()` del usuario.
4. **JWT**: el cliente `supabase-js` adjunta el JWT en cada petición. PostgREST ejecuta la consulta con el rol `authenticated` y expone los claims a PostgreSQL.
5. **get_current_role()** traduce `auth.uid()` al rol de negocio:
```sql
CREATE FUNCTION get_current_role() RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.nombre FROM usuarios u JOIN roles r ON r.id_rol = u.id_rol
  WHERE u.auth_uid = auth.uid() AND u.estado;
$$;
```
6. **Políticas RLS**: cada SELECT/INSERT/UPDATE/DELETE se filtra según ese rol. Un usuario desactivado (`estado = FALSE`) obtiene rol NULL y no ve ninguna fila.

### 23.4 Auditoría
Se auditan INSERT, UPDATE y DELETE sobre pacientes, profesionales, citas, consultas, diagnosticos, facturas y usuarios. Cada registro guarda la tabla, el id afectado, la operación, la fecha, el usuario de la BD, la IP del cliente (encabezado `x-forwarded-for` de la petición), el usuario de la aplicación y las filas antes y después en JSONB. El administrador consulta los últimos 100 registros en la pantalla "Usuarios y auditoría".

Consulta de las últimas 24 horas:
```sql
SELECT fecha_hora, tabla, operacion, id_registro, usuario_bd, id_usuario
FROM auditoria_log
WHERE fecha_hora > NOW() - interval '24 hours'
ORDER BY fecha_hora DESC;
```

---

## 24. Aplicativo — arquitectura técnica

**Arquitectura adoptada, sin backend propio:** Angular + TypeScript → Supabase JS Client → PostgREST → PostgreSQL.

| Capa | Tecnología | Responsabilidad |
|---|---|---|
| Frontend | Angular 20 + TypeScript (componentes standalone, signals) | Interfaz, formularios, navegación por rol, consumo de la API. |
| Cliente HTTP | @supabase/supabase-js | Llamadas REST/RPC; maneja el JWT automáticamente. |
| Auth | Supabase Auth | Login, sesiones JWT, refresh tokens, hash bcrypt de contraseñas. |
| API Gateway | PostgREST (Supabase) | Expone el esquema como API REST automática. |
| Seguridad | RLS + GRANT | Filtra filas y operaciones según el rol del usuario. |
| Base de datos | PostgreSQL 17 (Supabase) | Datos, vistas, funciones, procedimientos y triggers. |
| Lógica de negocio | SQL (funciones, procedimientos, triggers) | Transacciones y reglas de negocio en el servidor de BD. |
| Hosting | Netlify (frontend) + Supabase (BD), plan gratuito | Despliegue público en https://clinica-salud-total.netlify.app |

El navegador solo conoce la llave pública (*publishable key*). Toda la autorización ocurre dentro de PostgreSQL, así que aunque alguien llame la API directamente sin la app, RLS aplica las mismas reglas.

![Diagrama de arquitectura técnica del aplicativo](img/arquitectura.png)

---

## 25. Desarrollo del aplicativo

### 25.1 Estructura del proyecto
```
clinica-salud-total/
├── db/                        Scripts SQL 01–09
├── docs/                      Documentación y capturas
├── netlify.toml               Configuración de despliegue
└── web/                       Aplicativo Angular
    └── src/
        ├── environments/environment.ts   URL y llave pública de Supabase
        ├── styles.css                    Estilos globales (claro/oscuro)
        └── app/
            ├── app.ts                    Layout con menú lateral según rol
            ├── app.routes.ts             Rutas + guard por rol
            ├── app.config.ts             Providers, locale es-CO
            ├── core/
            │   ├── supabase.service.ts   Cliente Supabase, login, perfil/rol
            │   └── pagina.ts             Base de pantallas (mensajes de error/éxito)
            └── pages/
                ├── login.ts  inicio.ts  pacientes.ts  profesionales.ts
                ├── citas.ts  signos.ts  consulta.ts  historia.ts
                └── facturacion.ts  admin.ts  reportes.ts
```

### 25.2 Módulos implementados

| Módulo | Pantallas / funcionalidades | Estado |
|---|---|---|
| Autenticación | Login, logout, redirección por rol, guard de rutas | Completado |
| Pacientes | Listar, registrar, editar, buscar, activar/desactivar | Completado |
| Profesionales | Listar, registrar, crear y asignar especialidades, activar/desactivar | Completado |
| Citas | Agendar, ver franjas libres, verificar disponibilidad, reprogramar, confirmar, cancelar, filtrar | Completado |
| Signos vitales | Citas del día, registro de signos (enfermero) | Completado |
| Consulta médica | Registrar consulta con diagnósticos, tratamientos, medicamentos y procedimientos | Completado |
| Historia clínica | Cronología por paciente (médico) o propia (paciente) | Completado |
| Facturación | Servicios, generar factura, marcar pagada, anular, filtrar | Completado |
| Administración | Usuarios, cambio de rol, activar/desactivar, matriz de permisos, auditoría | Completado |
| Reportes | Citas por estado y profesional, diagnósticos y medicamentos frecuentes, facturación | Completado |

### 25.3 Fragmentos de código representativos

**(a) Inicialización del cliente Supabase** — `core/supabase.service.ts`
```ts
@Injectable({ providedIn: 'root' })
export class SupabaseService {
  readonly db = createClient(environment.supabaseUrl, environment.supabaseKey);
  readonly perfil = signal<Perfil | null>(null);

  async login(email: string, password: string) {
    const { error } = await this.db.auth.signInWithPassword({ email, password });
    if (error) throw error;
    const p = await this.cargarPerfil();      // rpc('mi_perfil') → rol del usuario
    if (!p) { await this.logout(); throw new Error('El usuario no tiene rol asignado'); }
    return p;
  }
}
```

**(b) Consulta con RLS activo** — `pages/consulta.ts`. El código no filtra por médico: RLS devuelve solo las citas del médico autenticado.
```ts
const citas = await this.db.from('v_agenda_medico').select('*')
  .in('estado', ['PROGRAMADA', 'CONFIRMADA'])
  .order('fecha_hora');
```

**(c) Llamada a un procedimiento almacenado vía `supabase.rpc()`**
```ts
await this.db.rpc('registrar_consulta_completa', {
  p_id_cita: cita.id_cita,
  p_observaciones: this.f.observaciones,
  p_diagnosticos: this.f.diagnosticos,      // [{ codigo_cie10, descripcion, tipo }]
  p_tratamientos: this.f.tratamientos,
  p_medicamentos: this.f.medicamentos,
  p_procedimientos: this.f.procedimientos,
});
```

**(d) Guard de rutas por rol** — `app.routes.ts`
```ts
const rol = (...roles: Rol[]): CanActivateFn => async () => {
  const sb = inject(SupabaseService);
  const p = await sb.cargarPerfil();
  if (!p) return inject(Router).parseUrl('/login');
  return sb.tiene(...roles) || inject(Router).parseUrl('/');
};
```

---

## 26. Pruebas
(Resultados obtenidos y capturas: ver `docs/pruebas.md`.)

## 27. Análisis de rendimiento
(Ver `docs/pruebas.md`.)

---

## 28. Manual técnico

### 28.1 Requisitos del sistema
- Node.js 20 LTS o superior (probado con 26) y npm 10+.
- Angular CLI 20 (`npm i -g @angular/cli`).
- Git.
- Cuenta gratuita de Supabase (base de datos + Auth).
- Cuenta gratuita de Netlify (hosting) y de GitHub (repositorio).

Configuración (`web/src/environments/environment.ts`, equivalente al `.env`):
```ts
export const environment = {
  supabaseUrl: 'https://<proyecto>.supabase.co',
  supabaseKey: 'sb_publishable_...',   // llave pública; NUNCA la service_role
};
```

### 28.2 Instalación y configuración
1. Clonar el repositorio: `git clone https://github.com/<usuario>/clinica-salud-total.git`
2. Crear un proyecto en supabase.com y copiar *Project URL* y *Publishable key* en `environment.ts`.
3. En el SQL Editor de Supabase, ejecutar en orden `db/01_schema.sql` … `db/07_security.sql`.
4. En Authentication → Users crear los usuarios de prueba con "Auto Confirm User": admin, medico, medico2, recepcion, facturador, enfermero, paciente (`@clinica.demo`).
5. Ejecutar `db/08_seed.sql` (carga datos y enlaza los usuarios por email).
6. Instalar dependencias y levantar el servidor:
```
cd web
npm install
npm start        # http://localhost:4200
```

### 28.3 Despliegue en producción
1. Subir el repositorio a GitHub.
2. En Netlify: Add new site → Import an existing project → GitHub → elegir el repositorio.
3. El archivo `netlify.toml` configura la compilación: carpeta base `web`, comando `npm run build`, carpeta publicada `dist/web/browser`, y redirige todas las rutas a `index.html` (aplicación de una sola página).
4. Deploy. Cada `git push` a `main` vuelve a publicar automáticamente.
5. En Supabase → Authentication → URL Configuration, registrar la URL pública como *Site URL*.

No se requieren variables de entorno en Netlify: la llave publicada es pública por diseño y la seguridad la aplica RLS.

### 28.4 Manual de usuario
(Ver `docs/manual_usuario.md`, con capturas por rol.)

---

## 29. Conclusiones

### 29.1 Cumplimiento de objetivos
| # | Objetivo específico | Cómo se cumplió | Evidencia |
|---|---|---|---|
| 1 | Analizar los procesos de atención de pacientes | Se describió el flujo recepción → enfermería → consulta → facturación. | §2, §12 |
| 2 | Identificar actores y necesidades | 6 actores con su alcance, incluido el Enfermero. | §8 |
| 3 | Definir requerimientos | 23 RF, 10 RNF y las reglas de negocio con su origen. | §9–§11 |
| 4 | Elaborar modelos UML | Casos de uso, clases, secuencia, actividades y componentes. | §13–§16 |
| 5 | Diseñar el MER | Entidades y relaciones del dominio clínico. | §17 |
| 6 | Transformar a modelo relacional | 19 tablas con PK/FK; M:N resueltas con tablas intermedias. | §18 |
| 7 | Normalizar hasta 3FN | Ejemplos de 1FN, 2FN y 3FN con justificación. | §19 |
| 8 | Diseñar el modelo físico | Diccionario de datos con tipos PostgreSQL y restricciones. | §20 |
| 9 | Implementar tablas, relaciones, restricciones e índices | 19 tablas, 16 restricciones adicionales y 6 índices. | §21, db/01–02 |
| 10 | Implementar vistas, funciones, procedimientos y triggers | 5 vistas, 14 funciones, 2 procedimientos y 11 triggers. | §22, db/03–06 |
| 11 | Autenticación, autorización y auditoría | Supabase Auth (JWT + bcrypt), RLS por rol y auditoría con JSONB. | §23, db/07 |
| 12 | Construir el aplicativo | App Angular con 9 módulos, publicada en Netlify. | §24–§25 |
| 13 | Diseñar y ejecutar casos de prueba | Pruebas funcionales, de seguridad (RLS) y de integridad. | §26 |
| 14 | Analizar rendimiento | EXPLAIN ANALYZE con y sin índice en 3 consultas. | §27 |
| 15 | Documentar la solución | Manual técnico, manual de usuario y este documento. | §28 |

### 29.2 Aprendizajes y reflexiones
Lo más exigente fue llevar las reglas de negocio a la base de datos en lugar de dejarlas en la interfaz. Validar el solapamiento de citas en un trigger, y no solo en el formulario, garantiza que la regla se cumpla aunque alguien use la API directamente o haya dos recepcionistas agendando al mismo tiempo. Lo mismo ocurre con el registro de una consulta: al hacerlo en un procedimiento con una sola transacción, nunca queda una consulta sin diagnóstico o a medio guardar.

Nos sorprendió la capacidad de PostgreSQL para cumplir el papel que normalmente tiene un backend. Con Row Level Security, cada consulta se filtra según el rol del usuario autenticado sin escribir código de servidor, y la misma regla protege la aplicación, la API y cualquier otro cliente. También aprendimos detalles prácticos: las vistas deben declararse con `security_invoker` para respetar RLS, PostgREST no expone procedimientos sino funciones, y los contadores `SERIAL` no se revierten cuando una transacción falla.

En un proyecto futuro definiríamos desde el inicio las pruebas de seguridad por rol y las automatizaríamos, y modelaríamos la duración de las citas y los horarios de cada profesional como datos configurables en lugar de valores fijos.

### 29.3 Trabajo futuro y limitaciones
- Portal de autoservicio para que el paciente agende sus propias citas.
- Notificaciones por correo, SMS o WhatsApp (recordatorios de cita).
- Dashboard analítico con gráficos para los reportes.
- Integración con la historia clínica electrónica nacional y los RIPS.
- Horarios por profesional y duración de cita configurable (hoy: 30 minutos, lunes a sábado de 8:00 a 17:30).
- Recuperación de contraseña por correo desde la app (Supabase lo soporta, pero no se habilitó).
- Pasarela de pagos en línea.
