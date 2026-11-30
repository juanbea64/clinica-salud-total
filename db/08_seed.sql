-- 08_seed.sql — Datos de prueba
-- Usuarios demo (créelos en Authentication → Users → Add user, con "Auto Confirm User"):
--   admin@clinica.demo, medico@clinica.demo, medico2@clinica.demo, recepcion@clinica.demo,
--   facturador@clinica.demo, enfermero@clinica.demo, paciente@clinica.demo
-- Se vinculan solos por email (trigger trg_vincular_auth o el UPDATE final de este archivo).

-- Deja la BD vacía y los contadores SERIAL en 1: el seed se puede re-ejecutar (¡borra todos los datos!)
TRUNCATE roles, permisos, rol_permiso, pacientes, profesionales, especialidades, prof_especialidad,
         historias_clinicas, citas, consultas, diagnosticos, tratamientos, medicamentos_rec, procedimientos,
         servicios, facturas, factura_detalle, usuarios, auditoria_log
RESTART IDENTITY CASCADE;

INSERT INTO roles (nombre, descripcion) VALUES
 ('ADMINISTRADOR','Acceso completo al sistema'),
 ('MEDICO','Registra información clínica de sus pacientes'),
 ('RECEPCIONISTA','Gestiona pacientes y citas'),
 ('FACTURADOR','Gestiona servicios y facturas'),
 ('PACIENTE','Consulta su propia información'),
 ('ENFERMERO','Registra signos vitales de las citas del día');

INSERT INTO permisos (modulo, accion, descripcion)
SELECT m, a, a || ' en ' || m
FROM unnest(ARRAY['PACIENTES','PROFESIONALES','CITAS','CONSULTA','HISTORIA','FACTURACION','SEGURIDAD','REPORTES']) m,
     unnest(ARRAY['CONSULTAR','CREAR','MODIFICAR','ELIMINAR']) a;

INSERT INTO rol_permiso (id_rol, id_permiso)
SELECT r.id_rol, p.id_permiso FROM roles r JOIN permisos p ON
  r.nombre = 'ADMINISTRADOR'
  OR (r.nombre = 'RECEPCIONISTA' AND p.modulo IN ('PACIENTES','CITAS') AND p.accion <> 'ELIMINAR')
  OR (r.nombre = 'MEDICO' AND p.modulo IN ('CONSULTA','HISTORIA','CITAS') AND p.accion <> 'ELIMINAR')
  OR (r.nombre = 'FACTURADOR' AND p.modulo = 'FACTURACION' AND p.accion <> 'ELIMINAR')
  OR (r.nombre = 'ENFERMERO' AND p.modulo = 'CONSULTA' AND p.accion IN ('CONSULTAR','CREAR'))
  OR (r.nombre = 'PACIENTE' AND p.modulo IN ('HISTORIA','CITAS','FACTURACION') AND p.accion = 'CONSULTAR');

INSERT INTO especialidades (nombre, descripcion) VALUES
 ('Medicina General','Atención primaria'),
 ('Pediatría','Atención de niños y adolescentes'),
 ('Cardiología','Enfermedades del corazón'),
 ('Dermatología','Enfermedades de la piel');

INSERT INTO profesionales (documento, nombre, apellido, tipo_registro, registro_profesional, fecha_vinculacion) VALUES
 ('80100100','Andrés','Rojas','MEDICO','RM-10001','2020-02-01'),
 ('52200200','Laura','Martínez','MEDICO','RM-10002','2021-06-15'),
 ('79300300','Carlos','Gómez','MEDICO','RM-10003','2019-09-10'),
 ('53400400','Diana','Pérez','ENFERMERO','RE-20001','2022-01-20');

INSERT INTO prof_especialidad (id_profesional, id_especialidad) VALUES (1,1),(1,3),(2,2),(3,4),(3,1);

INSERT INTO pacientes (documento, tipo_doc, nombre, apellido, fecha_nac, telefono, email, antecedentes) VALUES
 ('1010101010','CC','María','López','1990-04-12','3001112233','paciente@clinica.demo','Alergia a penicilina'),
 ('1020202020','CC','Juan','Ramírez','1985-11-03','3002223344','juan.ramirez@mail.com','Hipertensión'),
 ('1030303030','CC','Ana','Torres','1978-07-22','3003334455','ana.torres@mail.com',NULL),
 ('1040404040','TI','Sofía','Castro','2012-01-30','3004445566',NULL,'Asma infantil'),
 ('1050505050','CC','Pedro','Vargas','1965-03-18','3005556677','pedro.vargas@mail.com','Diabetes tipo 2'),
 ('1060606060','CC','Lucía','Moreno','1999-09-09','3006667788',NULL,NULL),
 ('1070707070','CE','Diego','Herrera','1972-12-01','3007778899',NULL,NULL),
 ('1080808080','CC','Valentina','Díaz','2001-05-25','3008889900',NULL,NULL);

INSERT INTO servicios (nombre, descripcion, valor_base) VALUES
 ('Consulta medicina general','Consulta de 30 minutos',60000),
 ('Consulta especialista','Consulta con especialista',120000),
 ('Electrocardiograma','ECG de 12 derivaciones',85000),
 ('Nebulización','Terapia respiratoria',25000),
 ('Curación','Curación simple',30000);

-- Citas: pasadas (atendidas) y de hoy/próximos días (hora de Bogotá)
INSERT INTO citas (fecha_hora, estado, motivo_consulta, id_paciente, id_profesional, id_especialidad) VALUES
 ((date_trunc('day', NOW() AT TIME ZONE 'America/Bogota' - interval '7 day') + interval '9 hour') AT TIME ZONE 'America/Bogota', 'ATENDIDA', 'Dolor de garganta', 1, 1, 1),
 ((date_trunc('day', NOW() AT TIME ZONE 'America/Bogota' - interval '3 day') + interval '10 hour') AT TIME ZONE 'America/Bogota', 'ATENDIDA', 'Control de presión', 2, 1, 3),
 ((date_trunc('day', NOW() AT TIME ZONE 'America/Bogota' - interval '2 day') + interval '11 hour') AT TIME ZONE 'America/Bogota', 'CANCELADA', 'Revisión de lunar', 3, 3, 4);
INSERT INTO citas (fecha_hora, estado, motivo_consulta, id_paciente, id_profesional, id_especialidad)
SELECT (date_trunc('day', NOW() AT TIME ZONE 'America/Bogota') + d + h) AT TIME ZONE 'America/Bogota', e, m, pa, pr, es
FROM (VALUES
 (interval '0 day', interval '14 hour', 'PROGRAMADA','Fiebre y tos', 1, 1, 1),
 (interval '0 day', interval '15 hour', 'CONFIRMADA','Control de diabetes', 5, 1, 1),
 (interval '0 day', interval '16 hour', 'PROGRAMADA','Control niño sano', 4, 2, 2),
 (interval '1 day', interval '9 hour',  'PROGRAMADA','Dolor en el pecho', 2, 1, 3),
 (interval '2 day', interval '10 hour', 'PROGRAMADA','Brote en la piel', 6, 3, 4)
) v(d, h, e, m, pa, pr, es);

-- Consultas de las citas atendidas
INSERT INTO consultas (fecha_hora, presion_sistolica, presion_diastolica, temperatura, frecuencia_cardiaca, peso_kg, talla_cm, observaciones, id_cita, id_profesional, id_paciente)
SELECT c.fecha_hora, 118, 76, 38.2, 88, 62.0, 165, 'Faringe eritematosa', c.id_cita, 1, 1 FROM citas c WHERE c.id_cita = 1
UNION ALL
SELECT c.fecha_hora, 145, 92, 36.7, 80, 84.5, 172, 'Hipertensión no controlada', c.id_cita, 1, 2 FROM citas c WHERE c.id_cita = 2;

INSERT INTO diagnosticos (codigo_cie10, descripcion, tipo, id_consulta) VALUES
 ('J02.9','Faringitis aguda','PRINCIPAL',1),
 ('I10','Hipertensión esencial','PRINCIPAL',2);
INSERT INTO tratamientos (descripcion, duracion, unidad_duracion, id_consulta) VALUES
 ('Reposo e hidratación',3,'DIAS',1),
 ('Dieta baja en sodio y control mensual',1,'MESES',2);
INSERT INTO medicamentos_rec (nombre, dosis, frecuencia, duracion, id_consulta) VALUES
 ('Acetaminofén','500 mg','8 horas','5 días',1),
 ('Losartán','50 mg','24 horas','30 días',2);

-- Facturas de ejemplo (una pagada, una pendiente)
INSERT INTO facturas (id_paciente, estado_pago) VALUES (1, TRUE), (2, FALSE);
INSERT INTO factura_detalle (id_factura, id_servicio, cantidad, valor_unitario) VALUES
 (1, 1, 1, 60000), (2, 2, 1, 120000), (2, 3, 1, 85000);
UPDATE facturas SET total_valor = total_factura(id_factura);

-- Usuarios de la aplicación (enlazados a Supabase Auth por email)
INSERT INTO usuarios (username, email, id_rol, id_profesional, id_paciente)
SELECT v.u, v.e, r.id_rol, v.pr, v.pa
FROM (VALUES
 ('admin',      'admin@clinica.demo',      'ADMINISTRADOR', NULL::int, NULL::int),
 ('arojas',     'medico@clinica.demo',     'MEDICO',        1, NULL),
 ('lmartinez',  'medico2@clinica.demo',    'MEDICO',        2, NULL),
 ('recepcion',  'recepcion@clinica.demo',  'RECEPCIONISTA', NULL, NULL),
 ('facturador', 'facturador@clinica.demo', 'FACTURADOR',    NULL, NULL),
 ('dperez',     'enfermero@clinica.demo',  'ENFERMERO',     4, NULL),
 ('mlopez',     'paciente@clinica.demo',   'PACIENTE',      NULL, 1)
) v(u, e, rol, pr, pa)
JOIN roles r ON r.nombre = v.rol;

-- Si los usuarios de Auth se crearon antes que este seed, enlazarlos ahora
UPDATE usuarios u SET auth_uid = a.id
FROM auth.users a
WHERE lower(a.email) = lower(u.email) AND u.auth_uid IS NULL;
