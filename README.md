# Clínica Salud Total — Sistema Integral de Gestión (BD III)

**Arquitectura:** Angular + TypeScript → `@supabase/supabase-js` → PostgREST → PostgreSQL (Supabase).
No hay backend propio. Supabase Auth maneja el login (JWT), RLS aplica los permisos por rol en cada consulta,
y la lógica transaccional vive en funciones, procedimientos y triggers de PostgreSQL.

```
db/                 Scripts SQL (ejecutar en orden 01 → 08; 09 son pruebas)
web/                Aplicativo Angular
  src/environments/environment.ts   URL y publishable key de Supabase
  src/app/core/                     Cliente Supabase, perfil/rol, base de páginas
  src/app/pages/                    Un archivo por módulo
```

## 1. Base de datos (Supabase → SQL Editor)
1. Abrir **SQL Editor → New query**, pegar el contenido de cada archivo y dar **Run**, en orden:
   `01_schema` → `02_constraints` → `03_views` → `04_functions` → `05_procedures` → `06_triggers` → `07_security`.
2. **Authentication → Users → Add user → Create new user** (marcar *Auto Confirm User*) para cada uno:

   | Email | Rol |
   |---|---|
   | admin@clinica.demo | ADMINISTRADOR |
   | medico@clinica.demo | MÉDICO (Andrés Rojas) |
   | medico2@clinica.demo | MÉDICO (Laura Martínez) |
   | recepcion@clinica.demo | RECEPCIONISTA |
   | facturador@clinica.demo | FACTURADOR |
   | enfermero@clinica.demo | ENFERMERO |
   | paciente@clinica.demo | PACIENTE (María López) |

   Use la misma contraseña de demo para todos y anótela fuera del repositorio.
3. Ejecutar `08_seed.sql`. Enlaza cada usuario de Auth con la tabla `usuarios` por email.
4. Ejecutar los bloques de `09_test_queries.sql` uno a uno y copiar los resultados al documento (§26, §27).

Para empezar de cero: **Database → Schemas → public → borrar** (o `DROP SCHEMA public CASCADE; CREATE SCHEMA public; GRANT ALL ON SCHEMA public TO postgres, anon, authenticated, service_role;`) y repetir.

## 2. Aplicativo local
```
cd web
npm install
npm start          # http://localhost:4200
```

## 3. Despliegue gratis (Vercel)
1. Subir el repositorio a GitHub.
2. vercel.com → **Add New → Project** → importar el repo.
3. **Root Directory:** `web` · **Framework:** Angular · **Build:** `npm run build` · **Output:** `dist/web/browser`.
4. Deploy. `web/vercel.json` redirige todas las rutas a `index.html`.
5. En Supabase → **Authentication → URL Configuration** agregar la URL de Vercel como *Site URL*.

## Reglas de negocio y dónde se cumplen
| Regla | Implementación |
|---|---|
| Documento de paciente único | `uq_pacientes_documento` |
| Sin solapamiento de citas (médico y paciente) | trigger `trg_validar_cita` + `medico_disponible()` |
| Flujo de estados de cita | trigger `trg_validar_cita` |
| Profesional inactivo no recibe citas | trigger `trg_validar_cita` |
| Consulta solo por el médico de la cita | `registrar_consulta_completa()` |
| Factura con al menos un servicio | `generar_factura()` |
| Factura pagada no se elimina, se anula | trigger `trg_proteger_factura` + `anular_factura()` |
| Enfermero solo citas del día | `registrar_signos_vitales()` + RLS |
| Médico ve solo sus pacientes; paciente solo lo suyo | políticas RLS en `07_security.sql` |
| Auditoría de operaciones críticas | trigger `fn_auditoria` → `auditoria_log` |
| Contraseñas con hash | Supabase Auth (bcrypt); la app nunca las guarda |
