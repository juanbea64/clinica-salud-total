-- 06_triggers.sql — Auditoría y validaciones automáticas

-- ===== Auditoría genérica (RNF04, RF22) =====
CREATE OR REPLACE FUNCTION fn_auditoria() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_antes JSONB := CASE WHEN TG_OP IN ('UPDATE','DELETE') THEN to_jsonb(OLD) END;
  v_despues JSONB := CASE WHEN TG_OP IN ('INSERT','UPDATE') THEN to_jsonb(NEW) END;
  v_ip TEXT;
BEGIN
  -- IP del cliente: PostgREST la entrega en los headers de la petición
  BEGIN
    v_ip := split_part(current_setting('request.headers', true)::json->>'x-forwarded-for', ',', 1);
  EXCEPTION WHEN OTHERS THEN v_ip := NULL;
  END;
  INSERT INTO auditoria_log (tabla, id_registro, operacion, ip, valor_antes, valor_despues, id_usuario)
  VALUES (TG_TABLE_NAME,
          COALESCE(v_despues, v_antes)->>(TG_ARGV[0]),
          TG_OP,
          NULLIF(v_ip, '')::inet,
          v_antes, v_despues,
          get_current_user_id());
  RETURN COALESCE(NEW, OLD);
END $$;

CREATE TRIGGER trg_aud_pacientes     AFTER INSERT OR UPDATE OR DELETE ON pacientes     FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_paciente');
CREATE TRIGGER trg_aud_profesionales AFTER INSERT OR UPDATE OR DELETE ON profesionales FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_profesional');
CREATE TRIGGER trg_aud_citas         AFTER INSERT OR UPDATE OR DELETE ON citas         FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_cita');
CREATE TRIGGER trg_aud_consultas     AFTER INSERT OR UPDATE OR DELETE ON consultas     FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_consulta');
CREATE TRIGGER trg_aud_diagnosticos  AFTER INSERT OR UPDATE OR DELETE ON diagnosticos  FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_diagnostico');
CREATE TRIGGER trg_aud_facturas      AFTER INSERT OR UPDATE OR DELETE ON facturas      FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_factura');
CREATE TRIGGER trg_aud_usuarios      AFTER INSERT OR UPDATE OR DELETE ON usuarios      FOR EACH ROW EXECUTE FUNCTION fn_auditoria('id_usuario');

-- ===== Validación de citas: solapamiento, profesional activo, flujo de estados =====
CREATE OR REPLACE FUNCTION fn_validar_cita() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.estado <> OLD.estado THEN
    IF NOT ((OLD.estado = 'PROGRAMADA' AND NEW.estado IN ('CONFIRMADA','CANCELADA'))
         OR (OLD.estado = 'CONFIRMADA' AND NEW.estado IN ('ATENDIDA','CANCELADA'))) THEN
      RAISE EXCEPTION 'Cambio de estado no permitido: % → %', OLD.estado, NEW.estado;
    END IF;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.estado IN ('ATENDIDA','CANCELADA') AND NEW.estado = OLD.estado
     AND (NEW.fecha_hora, NEW.id_profesional, NEW.id_paciente) IS DISTINCT FROM (OLD.fecha_hora, OLD.id_profesional, OLD.id_paciente) THEN
    RAISE EXCEPTION 'Una cita % no puede modificarse', OLD.estado;
  END IF;

  -- Solo se valida agenda si la cita queda activa y cambió horario/médico/paciente (o es nueva)
  IF NEW.estado IN ('PROGRAMADA','CONFIRMADA') AND (TG_OP = 'INSERT'
     OR (NEW.fecha_hora, NEW.id_profesional, NEW.id_paciente) IS DISTINCT FROM (OLD.fecha_hora, OLD.id_profesional, OLD.id_paciente)) THEN
    IF NOT EXISTS (SELECT 1 FROM profesionales WHERE id_profesional = NEW.id_profesional AND estado) THEN
      RAISE EXCEPTION 'El profesional está inactivo y no puede recibir nuevas citas';
    END IF;
    IF NOT medico_disponible(NEW.id_profesional, NEW.fecha_hora, NEW.id_cita) THEN
      RAISE EXCEPTION 'Solapamiento: el médico ya tiene una cita en ese horario';
    END IF;
    IF EXISTS (SELECT 1 FROM citas
               WHERE id_paciente = NEW.id_paciente AND id_cita IS DISTINCT FROM NEW.id_cita
                 AND estado IN ('PROGRAMADA','CONFIRMADA')
                 AND fecha_hora < NEW.fecha_hora + interval '30 min'
                 AND fecha_hora + interval '30 min' > NEW.fecha_hora) THEN
      RAISE EXCEPTION 'Solapamiento: el paciente ya tiene otra cita activa en ese horario';
    END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER trg_validar_cita BEFORE INSERT OR UPDATE ON citas
FOR EACH ROW EXECUTE FUNCTION fn_validar_cita();

-- ===== Una factura pagada no se elimina (solo se anula) =====
CREATE OR REPLACE FUNCTION fn_proteger_factura() RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.estado_pago THEN
    RAISE EXCEPTION 'La factura % está pagada: no se elimina, se anula', OLD.id_factura;
  END IF;
  RETURN OLD;
END $$;

CREATE TRIGGER trg_proteger_factura BEFORE DELETE ON facturas
FOR EACH ROW EXECUTE FUNCTION fn_proteger_factura();

-- ===== Cada paciente nuevo abre su historia clínica (relación 1:1) =====
CREATE OR REPLACE FUNCTION fn_crear_historia() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO historias_clinicas (id_paciente) VALUES (NEW.id_paciente);
  RETURN NEW;
END $$;

CREATE TRIGGER trg_crear_historia AFTER INSERT ON pacientes
FOR EACH ROW EXECUTE FUNCTION fn_crear_historia();

-- ===== Vincula automáticamente usuarios de Supabase Auth con la tabla usuarios por email =====
CREATE OR REPLACE FUNCTION fn_vincular_auth() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.usuarios SET auth_uid = NEW.id WHERE lower(email) = lower(NEW.email) AND auth_uid IS NULL;
  RETURN NEW;
END $$;

CREATE TRIGGER trg_vincular_auth AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION fn_vincular_auth();
