-- 09_test_queries.sql — Pruebas (§26) y rendimiento (§27).
-- Ejecute cada bloque por separado en el SQL Editor de Supabase y copie el resultado al documento.
-- Los bloques que "deben fallar" muestran el error esperado.

-- ================= Pruebas funcionales =================
-- PF01: registrar paciente con documento único → OK
INSERT INTO pacientes (documento, nombre, apellido, fecha_nac) VALUES ('1999000111','Prueba','Uno','2000-01-01') RETURNING id_paciente;

-- PF02: documento duplicado → ERROR duplicate key (uq_pacientes_documento)
INSERT INTO pacientes (documento, nombre, apellido, fecha_nac) VALUES ('1010101010','Duplicado','X','2000-01-01');

-- PF03: agendar cita con médico disponible → OK
INSERT INTO citas (fecha_hora, motivo_consulta, id_paciente, id_profesional)
VALUES (date_trunc('day', NOW()) + interval '5 day 15 hour', 'Prueba PF03', 7, 2) RETURNING id_cita;

-- PF04: misma hora y médico → ERROR 'Solapamiento: el médico ya tiene una cita en ese horario'
INSERT INTO citas (fecha_hora, motivo_consulta, id_paciente, id_profesional)
VALUES (date_trunc('day', NOW()) + interval '5 day 15 hour 10 minute', 'Prueba PF04', 8, 2);

-- Nota: set_config va ANTES de SET LOCAL role (con el rol authenticated, RLS no deja leer usuarios)
-- PF05: consulta completa en una transacción (como el médico 1, sobre la cita PROGRAMADA de hoy del paciente 1)
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='arojas'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
SELECT registrar_consulta_completa(
  (SELECT id_cita FROM citas WHERE id_paciente = 1 AND estado = 'PROGRAMADA' ORDER BY fecha_hora LIMIT 1),
  'Paciente con fiebre',
  '[{"codigo_cie10":"J06.9","descripcion":"Infección respiratoria aguda"}]',
  '[{"descripcion":"Reposo","duracion":3,"unidad_duracion":"DIAS"}]',
  '[{"nombre":"Ibuprofeno","dosis":"400 mg","frecuencia":"8 horas","duracion":"3 días"}]');
COMMIT;

-- PF06: factura con servicios (como facturador) → total = 2*60000 + 25000 = 145000
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='facturador'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
SELECT generar_factura(3, '[{"id_servicio":1,"cantidad":2},{"id_servicio":4,"cantidad":1}]') AS id_factura;
COMMIT;
SELECT id_factura, total_valor, total_factura(id_factura) FROM facturas ORDER BY id_factura DESC LIMIT 1;

-- PF06b: factura sin servicios → ERROR 'Una factura debe tener al menos un servicio'
-- (mismo bloque anterior con '[]')

-- PF07: historia clínica del paciente 1
SELECT * FROM v_historia_clinica WHERE id_paciente = 1 ORDER BY fecha_hora;

-- ================= Pruebas de seguridad (RLS) =================
-- PS01: médico 2 (lmartinez) consulta historia del paciente 2, a quien NO atiende → 0 filas
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='lmartinez'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
SELECT count(*) AS filas FROM v_historia_clinica WHERE id_paciente = 2;
ROLLBACK;

-- PS02: paciente (mlopez, id 1) intenta ver facturas del paciente 2 → 0 filas
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='mlopez'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
SELECT count(*) AS filas FROM facturas WHERE id_paciente = 2;
ROLLBACK;

-- PS03: recepcionista lee auditoria_log → 0 filas; intenta escribir → ERROR permission denied
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='recepcion'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
SELECT count(*) AS filas FROM auditoria_log;
DELETE FROM auditoria_log;
ROLLBACK;

-- PS04: facturador intenta registrar una consulta → ERROR 'Solo el médico asignado...' / RLS
BEGIN;
SELECT set_config('request.jwt.claims', json_build_object('sub', (SELECT auth_uid FROM usuarios WHERE username='facturador'), 'role','authenticated')::text, true);
SET LOCAL role authenticated;
INSERT INTO consultas (id_cita, id_profesional, id_paciente) VALUES (4, 1, 1);
ROLLBACK;

-- ================= Integridad referencial =================
-- PI01: cita con paciente inexistente → ERROR foreign key
INSERT INTO citas (fecha_hora, id_paciente, id_profesional) VALUES (NOW() + interval '10 day', 9999, 1);
-- PI02: estado de cita inválido → ERROR check ck_citas_estado
UPDATE citas SET estado = 'PERDIDA' WHERE id_cita = 4;
-- PI03: pasar de CANCELADA a ATENDIDA → ERROR 'Cambio de estado no permitido'
UPDATE citas SET estado = 'ATENDIDA' WHERE estado = 'CANCELADA';
-- PI04: eliminar factura pagada → ERROR 'está pagada: no se elimina, se anula'
DELETE FROM facturas WHERE id_factura = 1;

-- ================= Auditoría: últimas 24 horas =================
SELECT fecha_hora, tabla, operacion, id_registro, usuario_bd, id_usuario
FROM auditoria_log WHERE fecha_hora > NOW() - interval '24 hours' ORDER BY fecha_hora DESC;

-- ================= Rendimiento (§27): EXPLAIN ANALYZE =================
-- Para ver la diferencia, cargue datos masivos, mida sin índice (DROP INDEX), y vuelva a medir con índice.
INSERT INTO pacientes (documento, nombre, apellido, fecha_nac)
SELECT 'X' || g, 'Nombre' || g, 'Apellido' || g, DATE '1950-01-01' + (g % 20000)
FROM generate_series(1, 50000) g;
ANALYZE pacientes;

-- Q1: buscar paciente por documento
DROP INDEX IF EXISTS idx_pacientes_documento;
ALTER TABLE pacientes DROP CONSTRAINT uq_pacientes_documento;   -- el UNIQUE también crea índice
EXPLAIN ANALYZE SELECT * FROM pacientes WHERE documento = 'X25000';   -- Seq Scan
CREATE INDEX idx_pacientes_documento ON pacientes (documento);
ALTER TABLE pacientes ADD CONSTRAINT uq_pacientes_documento UNIQUE (documento);
EXPLAIN ANALYZE SELECT * FROM pacientes WHERE documento = 'X25000';   -- Index Scan

-- Q2: agenda del día de un médico
EXPLAIN ANALYZE SELECT * FROM citas
WHERE id_profesional = 1 AND fecha_hora >= date_trunc('day', NOW()) AND fecha_hora < date_trunc('day', NOW()) + interval '1 day';

-- Q3: historia clínica de un paciente
EXPLAIN ANALYZE SELECT * FROM consultas WHERE id_paciente = 1;

-- Limpieza de datos masivos
DELETE FROM historias_clinicas WHERE id_paciente IN (SELECT id_paciente FROM pacientes WHERE documento LIKE 'X%');
DELETE FROM pacientes WHERE documento LIKE 'X%';
