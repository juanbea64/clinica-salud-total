-- 04_functions.sql — Funciones de negocio y de seguridad.
-- Duración fija de cada cita: 30 minutos.

-- ===== Seguridad: identidad del usuario autenticado (Supabase auth.uid()) =====
CREATE OR REPLACE FUNCTION get_current_user_id() RETURNS INTEGER
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT id_usuario FROM usuarios WHERE auth_uid = auth.uid() AND estado;
$$;

CREATE OR REPLACE FUNCTION get_current_role() RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.nombre FROM usuarios u JOIN roles r ON r.id_rol = u.id_rol
  WHERE u.auth_uid = auth.uid() AND u.estado;
$$;

CREATE OR REPLACE FUNCTION mi_profesional() RETURNS INTEGER
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT id_profesional FROM usuarios WHERE auth_uid = auth.uid() AND estado;
$$;

CREATE OR REPLACE FUNCTION mi_paciente() RETURNS INTEGER
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT id_paciente FROM usuarios WHERE auth_uid = auth.uid() AND estado;
$$;

-- ¿El médico autenticado atiende (o atendió) a este paciente?
CREATE OR REPLACE FUNCTION medico_atiende(p_id_paciente INTEGER) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM citas WHERE id_paciente = p_id_paciente AND id_profesional = mi_profesional());
$$;

-- Perfil para el frontend (rol + vínculos) en una sola llamada
CREATE OR REPLACE FUNCTION mi_perfil() RETURNS TABLE (id_usuario INT, username TEXT, rol TEXT, id_profesional INT, id_paciente INT)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT u.id_usuario, u.username::text, r.nombre::text, u.id_profesional, u.id_paciente
  FROM usuarios u JOIN roles r ON r.id_rol = u.id_rol
  WHERE u.auth_uid = auth.uid() AND u.estado;
$$;

-- ===== Funciones de negocio =====
CREATE OR REPLACE FUNCTION calcular_edad(p_fecha_nac DATE) RETURNS INTEGER
LANGUAGE sql IMMUTABLE AS $$
  SELECT date_part('year', age(CURRENT_DATE, p_fecha_nac))::int;
$$;

-- TRUE si el profesional está activo y no tiene otra cita (no cancelada) que se cruce
CREATE OR REPLACE FUNCTION medico_disponible(p_id_profesional INTEGER, p_fecha_hora TIMESTAMPTZ, p_excluir_cita INTEGER DEFAULT NULL)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM profesionales WHERE id_profesional = p_id_profesional AND estado)
     AND NOT EXISTS (
       SELECT 1 FROM citas
       WHERE id_profesional = p_id_profesional
         AND estado <> 'CANCELADA'
         AND id_cita IS DISTINCT FROM p_excluir_cita
         AND fecha_hora < p_fecha_hora + interval '30 min'
         AND fecha_hora + interval '30 min' > p_fecha_hora);
$$;

CREATE OR REPLACE FUNCTION total_factura(p_id_factura INTEGER) RETURNS NUMERIC
LANGUAGE sql STABLE AS $$
  SELECT COALESCE(SUM(subtotal), 0) FROM factura_detalle WHERE id_factura = p_id_factura;
$$;
