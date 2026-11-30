-- 03_views.sql — Vistas para consultas frecuentes.
-- security_invoker = true: la vista respeta el RLS del usuario que consulta.

CREATE OR REPLACE VIEW v_pacientes_activos WITH (security_invoker = true) AS
SELECT id_paciente, tipo_doc, documento, nombre, apellido, fecha_nac,
       date_part('year', age(fecha_nac))::int AS edad, telefono, email
FROM pacientes
WHERE estado;

CREATE OR REPLACE VIEW v_agenda_medico WITH (security_invoker = true) AS
SELECT c.id_cita, c.fecha_hora, c.estado, c.motivo_consulta,
       c.id_profesional, pr.nombre || ' ' || pr.apellido AS profesional,
       c.id_paciente, pa.documento, pa.nombre || ' ' || pa.apellido AS paciente,
       e.nombre AS especialidad
FROM citas c
JOIN pacientes pa     ON pa.id_paciente = c.id_paciente
JOIN profesionales pr ON pr.id_profesional = c.id_profesional
LEFT JOIN especialidades e ON e.id_especialidad = c.id_especialidad;

CREATE OR REPLACE VIEW v_historia_clinica WITH (security_invoker = true) AS
SELECT h.id_historia, h.id_paciente, co.id_consulta, co.fecha_hora,
       pr.nombre || ' ' || pr.apellido AS profesional,
       co.presion_sistolica, co.presion_diastolica, co.temperatura,
       co.frecuencia_cardiaca, co.peso_kg, co.talla_cm, co.observaciones,
       (SELECT string_agg(d.codigo_cie10 || ' ' || d.descripcion, '; ') FROM diagnosticos d WHERE d.id_consulta = co.id_consulta) AS diagnosticos,
       (SELECT string_agg(t.descripcion, '; ') FROM tratamientos t WHERE t.id_consulta = co.id_consulta) AS tratamientos,
       (SELECT string_agg(m.nombre || ' ' || m.dosis || ' c/' || m.frecuencia, '; ') FROM medicamentos_rec m WHERE m.id_consulta = co.id_consulta) AS medicamentos,
       (SELECT string_agg(p.nombre, '; ') FROM procedimientos p WHERE p.id_consulta = co.id_consulta) AS procedimientos
FROM historias_clinicas h
JOIN consultas co     ON co.id_paciente = h.id_paciente
JOIN profesionales pr ON pr.id_profesional = co.id_profesional;

CREATE OR REPLACE VIEW v_facturas_pendientes WITH (security_invoker = true) AS
SELECT f.id_factura, f.fecha, f.total_valor, f.id_paciente,
       pa.documento, pa.nombre || ' ' || pa.apellido AS paciente
FROM facturas f
JOIN pacientes pa ON pa.id_paciente = f.id_paciente
WHERE NOT f.estado_pago AND NOT f.anulada;

-- Franjas de 30 min (8:00–17:30, próximos 7 días, lun-sáb) libres por profesional.
-- Horario de la clínica en America/Bogota.
CREATE OR REPLACE VIEW v_disponibilidad_medico WITH (security_invoker = true) AS
SELECT pr.id_profesional, pr.nombre || ' ' || pr.apellido AS profesional, s.franja
FROM profesionales pr
CROSS JOIN LATERAL (
  SELECT (d + interval '8 hour' + n * interval '30 min') AT TIME ZONE 'America/Bogota' AS franja
  FROM generate_series(CURRENT_DATE::timestamp, CURRENT_DATE::timestamp + interval '6 day', interval '1 day') d,
       generate_series(0, 19) n   -- 20 franjas: 08:00 … 17:30
  WHERE extract(isodow FROM d) < 7
) s
WHERE pr.estado AND pr.tipo_registro = 'MEDICO'
  AND s.franja > NOW()
  AND NOT EXISTS (
    SELECT 1 FROM citas c
    WHERE c.id_profesional = pr.id_profesional
      AND c.estado <> 'CANCELADA'
      AND c.fecha_hora < s.franja + interval '30 min'
      AND c.fecha_hora + interval '30 min' > s.franja);
