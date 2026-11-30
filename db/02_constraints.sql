-- 02_constraints.sql — Restricciones adicionales e índices
ALTER TABLE pacientes ADD CONSTRAINT uq_pacientes_documento UNIQUE (documento);
ALTER TABLE pacientes ADD CONSTRAINT ck_pacientes_tipo_doc CHECK (tipo_doc IN ('CC','TI','CE','RC','PA'));
ALTER TABLE pacientes ADD CONSTRAINT ck_pacientes_fecha_nac CHECK (fecha_nac <= CURRENT_DATE);
ALTER TABLE profesionales ADD CONSTRAINT uq_profesionales_documento UNIQUE (documento);
ALTER TABLE profesionales ADD CONSTRAINT uq_profesionales_registro UNIQUE (registro_profesional);
ALTER TABLE profesionales ADD CONSTRAINT ck_profesionales_tipo CHECK (tipo_registro IN ('MEDICO','ENFERMERO'));
ALTER TABLE citas ADD CONSTRAINT ck_citas_estado CHECK (estado IN ('PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA'));
ALTER TABLE consultas ADD CONSTRAINT uq_consultas_cita UNIQUE (id_cita);
ALTER TABLE consultas ADD CONSTRAINT ck_consultas_signos CHECK (
  (temperatura IS NULL OR temperatura BETWEEN 30 AND 45) AND
  (frecuencia_cardiaca IS NULL OR frecuencia_cardiaca BETWEEN 20 AND 250) AND
  (peso_kg IS NULL OR peso_kg > 0) AND (talla_cm IS NULL OR talla_cm > 0));
ALTER TABLE diagnosticos ADD CONSTRAINT ck_diagnosticos_tipo CHECK (tipo IN ('PRINCIPAL','SECUNDARIO'));
ALTER TABLE tratamientos ADD CONSTRAINT ck_tratamientos_unidad CHECK (unidad_duracion IS NULL OR unidad_duracion IN ('DIAS','SEMANAS','MESES'));
ALTER TABLE servicios ADD CONSTRAINT ck_servicios_valor CHECK (valor_base >= 0);
ALTER TABLE factura_detalle ADD CONSTRAINT ck_detalle_cantidad CHECK (cantidad > 0);
ALTER TABLE facturas ADD CONSTRAINT ck_facturas_total CHECK (total_valor >= 0);
-- Un usuario se asocia como máximo a un profesional o a un paciente
ALTER TABLE usuarios ADD CONSTRAINT ck_usuarios_vinculo CHECK (NOT (id_profesional IS NOT NULL AND id_paciente IS NOT NULL));
ALTER TABLE auditoria_log ADD CONSTRAINT ck_auditoria_operacion CHECK (operacion IN ('INSERT','UPDATE','DELETE','LOGIN'));

-- Índices (Tabla 42)
CREATE INDEX IF NOT EXISTS idx_pacientes_documento ON pacientes (documento);
CREATE INDEX IF NOT EXISTS idx_citas_fecha_hora    ON citas (fecha_hora, id_profesional);
CREATE INDEX IF NOT EXISTS idx_consultas_paciente  ON consultas (id_paciente);
CREATE INDEX IF NOT EXISTS idx_auditoria_fecha     ON auditoria_log (fecha_hora);
CREATE INDEX IF NOT EXISTS idx_facturas_paciente   ON facturas (id_paciente, estado_pago);
CREATE INDEX IF NOT EXISTS idx_citas_paciente      ON citas (id_paciente);
