-- 05_procedures.sql — Procedimientos almacenados + funciones envoltorio para supabase.rpc()
-- (PostgREST solo expone FUNCTIONS; cada función llama al PROCEDURE correspondiente.)

-- ===== Registrar consulta completa en una sola transacción (RF11–RF15, CU03) =====
-- p_diagnosticos:   [{"codigo_cie10":"J00","descripcion":"Rinofaringitis","tipo":"PRINCIPAL"}]
-- p_tratamientos:   [{"descripcion":"Reposo","duracion":3,"unidad_duracion":"DIAS"}]
-- p_medicamentos:   [{"nombre":"Acetaminofén","dosis":"500 mg","frecuencia":"8 h","duracion":"5 días"}]
-- p_procedimientos: [{"nombre":"Nebulización","descripcion":"","costo":20000}]
CREATE OR REPLACE PROCEDURE sp_registrar_consulta_completa(
  p_id_cita INTEGER, p_observaciones TEXT,
  p_diagnosticos JSONB, p_tratamientos JSONB, p_medicamentos JSONB, p_procedimientos JSONB)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_cita citas%ROWTYPE;
  v_id_consulta INTEGER;
BEGIN
  SELECT * INTO v_cita FROM citas WHERE id_cita = p_id_cita FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'La cita % no existe', p_id_cita; END IF;
  IF get_current_role() IS DISTINCT FROM 'ADMINISTRADOR' AND v_cita.id_profesional IS DISTINCT FROM mi_profesional() THEN
    RAISE EXCEPTION 'Solo el médico asignado a la cita puede registrar la consulta';
  END IF;
  IF v_cita.estado NOT IN ('PROGRAMADA','CONFIRMADA') THEN
    RAISE EXCEPTION 'La cita está en estado % y no admite consulta', v_cita.estado;
  END IF;
  IF jsonb_array_length(COALESCE(p_diagnosticos, '[]')) = 0 THEN
    RAISE EXCEPTION 'La consulta debe tener al menos un diagnóstico';
  END IF;

  -- La fila puede existir si el enfermero ya registró signos vitales
  INSERT INTO consultas (id_cita, id_profesional, id_paciente, observaciones)
  VALUES (p_id_cita, v_cita.id_profesional, v_cita.id_paciente, p_observaciones)
  ON CONFLICT (id_cita) DO UPDATE SET observaciones = EXCLUDED.observaciones, fecha_hora = NOW()
  RETURNING id_consulta INTO v_id_consulta;

  INSERT INTO diagnosticos (codigo_cie10, descripcion, tipo, id_consulta)
  SELECT x->>'codigo_cie10', x->>'descripcion', COALESCE(x->>'tipo','PRINCIPAL'), v_id_consulta
  FROM jsonb_array_elements(p_diagnosticos) x;

  INSERT INTO tratamientos (descripcion, duracion, unidad_duracion, id_consulta)
  SELECT x->>'descripcion', NULLIF(x->>'duracion','')::smallint, NULLIF(x->>'unidad_duracion',''), v_id_consulta
  FROM jsonb_array_elements(COALESCE(p_tratamientos,'[]')) x;

  INSERT INTO medicamentos_rec (nombre, dosis, frecuencia, duracion, id_consulta)
  SELECT x->>'nombre', x->>'dosis', x->>'frecuencia', x->>'duracion', v_id_consulta
  FROM jsonb_array_elements(COALESCE(p_medicamentos,'[]')) x;

  INSERT INTO procedimientos (nombre, descripcion, costo, id_consulta)
  SELECT x->>'nombre', x->>'descripcion', COALESCE(NULLIF(x->>'costo','')::numeric, 0), v_id_consulta
  FROM jsonb_array_elements(COALESCE(p_procedimientos,'[]')) x;

  IF v_cita.estado = 'PROGRAMADA' THEN
    UPDATE citas SET estado = 'CONFIRMADA' WHERE id_cita = p_id_cita;
  END IF;
  UPDATE citas SET estado = 'ATENDIDA' WHERE id_cita = p_id_cita;
END $$;

CREATE OR REPLACE FUNCTION registrar_consulta_completa(
  p_id_cita INTEGER, p_observaciones TEXT,
  p_diagnosticos JSONB, p_tratamientos JSONB DEFAULT '[]', p_medicamentos JSONB DEFAULT '[]', p_procedimientos JSONB DEFAULT '[]')
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  CALL sp_registrar_consulta_completa(p_id_cita, p_observaciones, p_diagnosticos, p_tratamientos, p_medicamentos, p_procedimientos);
  RETURN (SELECT id_consulta FROM consultas WHERE id_cita = p_id_cita);
END $$;

-- ===== Cancelar cita (RF10) — el trigger de auditoría deja el log =====
CREATE OR REPLACE PROCEDURE sp_cancelar_cita(p_id_cita INTEGER)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_cita citas%ROWTYPE;
BEGIN
  SELECT * INTO v_cita FROM citas WHERE id_cita = p_id_cita FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'La cita % no existe', p_id_cita; END IF;
  IF COALESCE(get_current_role(), '') NOT IN ('ADMINISTRADOR','RECEPCIONISTA')
     AND v_cita.id_profesional IS DISTINCT FROM mi_profesional() THEN
    RAISE EXCEPTION 'No tiene permiso para cancelar esta cita';
  END IF;
  UPDATE citas SET estado = 'CANCELADA' WHERE id_cita = p_id_cita;
END $$;

CREATE OR REPLACE FUNCTION cancelar_cita(p_id_cita INTEGER) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN CALL sp_cancelar_cita(p_id_cita); END $$;

-- ===== Signos vitales (CU10, rol ENFERMERO): solo citas activas del día =====
CREATE OR REPLACE FUNCTION registrar_signos_vitales(
  p_id_cita INTEGER, p_sistolica SMALLINT, p_diastolica SMALLINT, p_temperatura NUMERIC,
  p_frecuencia SMALLINT, p_peso NUMERIC, p_talla NUMERIC)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_cita citas%ROWTYPE; v_id INTEGER;
BEGIN
  IF COALESCE(get_current_role(), '') NOT IN ('ENFERMERO','ADMINISTRADOR') THEN
    RAISE EXCEPTION 'Solo el enfermero registra signos vitales';
  END IF;
  SELECT * INTO v_cita FROM citas WHERE id_cita = p_id_cita;
  IF NOT FOUND OR v_cita.estado NOT IN ('PROGRAMADA','CONFIRMADA')
     OR (v_cita.fecha_hora AT TIME ZONE 'America/Bogota')::date <> (NOW() AT TIME ZONE 'America/Bogota')::date THEN
    RAISE EXCEPTION 'Solo se registran signos vitales de citas activas del día';
  END IF;
  INSERT INTO consultas (id_cita, id_profesional, id_paciente, presion_sistolica, presion_diastolica,
                         temperatura, frecuencia_cardiaca, peso_kg, talla_cm)
  VALUES (p_id_cita, v_cita.id_profesional, v_cita.id_paciente, p_sistolica, p_diastolica,
          p_temperatura, p_frecuencia, p_peso, p_talla)
  ON CONFLICT (id_cita) DO UPDATE SET
    presion_sistolica = EXCLUDED.presion_sistolica, presion_diastolica = EXCLUDED.presion_diastolica,
    temperatura = EXCLUDED.temperatura, frecuencia_cardiaca = EXCLUDED.frecuencia_cardiaca,
    peso_kg = EXCLUDED.peso_kg, talla_cm = EXCLUDED.talla_cm
  RETURNING id_consulta INTO v_id;
  RETURN v_id;
END $$;

-- ===== Generar factura (RF18): p_items = [{"id_servicio":1,"cantidad":2}] =====
CREATE OR REPLACE FUNCTION generar_factura(p_id_paciente INTEGER, p_items JSONB, p_observaciones TEXT DEFAULT NULL)
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id INTEGER;
BEGIN
  IF COALESCE(get_current_role(), '') NOT IN ('FACTURADOR','ADMINISTRADOR') THEN
    RAISE EXCEPTION 'Solo el facturador genera facturas';
  END IF;
  IF jsonb_array_length(COALESCE(p_items,'[]')) = 0 THEN
    RAISE EXCEPTION 'Una factura debe tener al menos un servicio';
  END IF;
  INSERT INTO facturas (id_paciente, observaciones) VALUES (p_id_paciente, p_observaciones)
  RETURNING id_factura INTO v_id;
  INSERT INTO factura_detalle (id_factura, id_servicio, cantidad, valor_unitario)
  SELECT v_id, s.id_servicio, (x->>'cantidad')::smallint, s.valor_base
  FROM jsonb_array_elements(p_items) x
  JOIN servicios s ON s.id_servicio = (x->>'id_servicio')::int AND s.estado;
  IF NOT FOUND THEN RAISE EXCEPTION 'Ningún servicio válido'; END IF;
  UPDATE facturas SET total_valor = total_factura(v_id) WHERE id_factura = v_id;
  RETURN v_id;
END $$;

-- Una factura no se elimina: se anula (queda en auditoría)
CREATE OR REPLACE FUNCTION anular_factura(p_id_factura INTEGER, p_motivo TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF COALESCE(get_current_role(), '') NOT IN ('FACTURADOR','ADMINISTRADOR') THEN
    RAISE EXCEPTION 'Sin permiso para anular facturas';
  END IF;
  UPDATE facturas SET anulada = TRUE, observaciones = COALESCE(observaciones || ' | ', '') || 'ANULADA: ' || p_motivo
  WHERE id_factura = p_id_factura;
END $$;
