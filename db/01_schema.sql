-- 01_schema.sql — Tablas en orden de dependencia (Clínica Salud Total)
CREATE TABLE roles (
  id_rol      SERIAL PRIMARY KEY,
  nombre      VARCHAR(30) NOT NULL UNIQUE,
  descripcion VARCHAR(200)
);

CREATE TABLE permisos (
  id_permiso  SERIAL PRIMARY KEY,
  modulo      VARCHAR(40) NOT NULL,
  accion      VARCHAR(20) NOT NULL,
  descripcion VARCHAR(200),
  UNIQUE (modulo, accion)
);

CREATE TABLE rol_permiso (
  id_rol_permiso   SERIAL PRIMARY KEY,
  id_rol           INTEGER NOT NULL REFERENCES roles(id_rol) ON DELETE CASCADE,
  id_permiso       INTEGER NOT NULL REFERENCES permisos(id_permiso) ON DELETE CASCADE,
  fecha_asignacion DATE NOT NULL DEFAULT CURRENT_DATE,
  UNIQUE (id_rol, id_permiso)
);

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

CREATE TABLE profesionales (
  id_profesional       SERIAL PRIMARY KEY,
  documento            VARCHAR(20) NOT NULL,
  nombre               VARCHAR(60) NOT NULL,
  apellido             VARCHAR(60) NOT NULL,
  tipo_registro        VARCHAR(20) NOT NULL DEFAULT 'MEDICO',
  registro_profesional VARCHAR(30) NOT NULL,
  fecha_vinculacion    DATE NOT NULL DEFAULT CURRENT_DATE,
  estado               BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE especialidades (
  id_especialidad SERIAL PRIMARY KEY,
  nombre          VARCHAR(60) NOT NULL UNIQUE,
  descripcion     VARCHAR(200)
);

CREATE TABLE prof_especialidad (
  id_prof_esp      SERIAL PRIMARY KEY,
  id_profesional   INTEGER NOT NULL REFERENCES profesionales(id_profesional),
  id_especialidad  INTEGER NOT NULL REFERENCES especialidades(id_especialidad),
  fecha_asignacion DATE NOT NULL DEFAULT CURRENT_DATE,
  UNIQUE (id_profesional, id_especialidad)
);

CREATE TABLE historias_clinicas (
  id_historia    SERIAL PRIMARY KEY,
  id_paciente    INTEGER NOT NULL UNIQUE REFERENCES pacientes(id_paciente),
  fecha_apertura DATE NOT NULL DEFAULT CURRENT_DATE
);

CREATE TABLE citas (
  id_cita         SERIAL PRIMARY KEY,
  fecha_hora      TIMESTAMPTZ NOT NULL,
  estado          VARCHAR(12) NOT NULL DEFAULT 'PROGRAMADA',
  motivo_consulta VARCHAR(300),
  id_paciente     INTEGER NOT NULL REFERENCES pacientes(id_paciente),
  id_profesional  INTEGER NOT NULL REFERENCES profesionales(id_profesional),
  id_especialidad INTEGER REFERENCES especialidades(id_especialidad)
);

CREATE TABLE consultas (
  id_consulta         SERIAL PRIMARY KEY,
  fecha_hora          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  presion_sistolica   SMALLINT,
  presion_diastolica  SMALLINT,
  temperatura         NUMERIC(4,1),
  frecuencia_cardiaca SMALLINT,
  peso_kg             NUMERIC(5,1),
  talla_cm            NUMERIC(5,1),
  observaciones       TEXT,
  id_cita             INTEGER NOT NULL REFERENCES citas(id_cita),
  id_profesional      INTEGER NOT NULL REFERENCES profesionales(id_profesional),
  id_paciente         INTEGER NOT NULL REFERENCES pacientes(id_paciente)
);

CREATE TABLE diagnosticos (
  id_diagnostico SERIAL PRIMARY KEY,
  codigo_cie10   VARCHAR(10) NOT NULL,
  descripcion    VARCHAR(300) NOT NULL,
  tipo           VARCHAR(15) NOT NULL DEFAULT 'PRINCIPAL',
  id_consulta    INTEGER NOT NULL REFERENCES consultas(id_consulta) ON DELETE CASCADE
);

CREATE TABLE tratamientos (
  id_tratamiento  SERIAL PRIMARY KEY,
  descripcion     VARCHAR(300) NOT NULL,
  duracion        SMALLINT,
  unidad_duracion VARCHAR(10),
  id_consulta     INTEGER NOT NULL REFERENCES consultas(id_consulta) ON DELETE CASCADE
);

CREATE TABLE medicamentos_rec (
  id_medicamento_rec SERIAL PRIMARY KEY,
  nombre             VARCHAR(100) NOT NULL,
  dosis              VARCHAR(50) NOT NULL,
  frecuencia         VARCHAR(50) NOT NULL,
  duracion           VARCHAR(50),
  id_consulta        INTEGER NOT NULL REFERENCES consultas(id_consulta) ON DELETE CASCADE
);

CREATE TABLE procedimientos (
  id_procedimiento SERIAL PRIMARY KEY,
  nombre           VARCHAR(100) NOT NULL,
  descripcion      VARCHAR(300),
  costo            NUMERIC(12,2) NOT NULL DEFAULT 0,
  id_consulta      INTEGER NOT NULL REFERENCES consultas(id_consulta) ON DELETE CASCADE
);

CREATE TABLE servicios (
  id_servicio SERIAL PRIMARY KEY,
  nombre      VARCHAR(100) NOT NULL UNIQUE,
  descripcion VARCHAR(300),
  valor_base  NUMERIC(12,2) NOT NULL,
  estado      BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE facturas (
  id_factura    SERIAL PRIMARY KEY,
  fecha         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  total_valor   NUMERIC(12,2) NOT NULL DEFAULT 0,
  estado_pago   BOOLEAN NOT NULL DEFAULT FALSE,
  anulada       BOOLEAN NOT NULL DEFAULT FALSE,
  observaciones VARCHAR(300),
  id_paciente   INTEGER NOT NULL REFERENCES pacientes(id_paciente)
);

CREATE TABLE factura_detalle (
  id_detalle     SERIAL PRIMARY KEY,
  cantidad       SMALLINT NOT NULL,
  valor_unitario NUMERIC(12,2) NOT NULL,
  subtotal       NUMERIC(12,2) GENERATED ALWAYS AS (cantidad * valor_unitario) STORED,
  id_factura     INTEGER NOT NULL REFERENCES facturas(id_factura) ON DELETE CASCADE,
  id_servicio    INTEGER NOT NULL REFERENCES servicios(id_servicio)
);

CREATE TABLE usuarios (
  id_usuario     SERIAL PRIMARY KEY,
  username       VARCHAR(50) NOT NULL UNIQUE,
  password_hash  VARCHAR(255),  -- NULL: Supabase Auth guarda el hash bcrypt en auth.users (RNF09)
  auth_uid       UUID UNIQUE REFERENCES auth.users(id) ON DELETE SET NULL,
  email          VARCHAR(120) NOT NULL UNIQUE,
  estado         BOOLEAN NOT NULL DEFAULT TRUE,
  id_rol         INTEGER NOT NULL REFERENCES roles(id_rol),
  id_profesional INTEGER REFERENCES profesionales(id_profesional),
  id_paciente    INTEGER REFERENCES pacientes(id_paciente)
);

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
