-- 07_security.sql — GRANT/REVOKE + Row Level Security por rol (Tabla 37)
-- Supabase: "anon" = sin sesión, "authenticated" = con sesión JWT. El rol de negocio
-- se lee de la tabla usuarios con get_current_role().

-- ===== 1. Nadie sin sesión toca datos =====
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM anon;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM anon, public;
GRANT  EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;

-- auditoria_log: solo lectura vía RLS (solo ADMINISTRADOR); escriben únicamente los triggers
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON auditoria_log FROM authenticated;
-- facturas: nunca DELETE desde la app (se anulan)
REVOKE DELETE, TRUNCATE ON facturas FROM authenticated;

-- ===== 2. Activar RLS en todas las tablas =====
DO $$
DECLARE t TEXT;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    -- ADMINISTRADOR: acceso completo a todo
    EXECUTE format('CREATE POLICY admin_all ON %I FOR ALL TO authenticated USING (get_current_role() = ''ADMINISTRADOR'') WITH CHECK (get_current_role() = ''ADMINISTRADOR'')', t);
  END LOOP;
END $$;

-- ===== 3. Catálogos: lectura para cualquier usuario autenticado =====
CREATE POLICY cat_select ON especialidades    FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON profesionales     FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON prof_especialidad FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON servicios         FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON roles             FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON permisos          FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
CREATE POLICY cat_select ON rol_permiso       FOR SELECT TO authenticated USING (get_current_role() IS NOT NULL);
-- FACTURADOR administra servicios
CREATE POLICY fact_servicios ON servicios FOR ALL TO authenticated
  USING (get_current_role() = 'FACTURADOR') WITH CHECK (get_current_role() = 'FACTURADOR');

-- Cada usuario ve su propia fila
CREATE POLICY usuario_propio ON usuarios FOR SELECT TO authenticated USING (auth_uid = auth.uid());

-- ===== 4. Pacientes =====
CREATE POLICY recep_pacientes ON pacientes FOR ALL TO authenticated
  USING (get_current_role() = 'RECEPCIONISTA') WITH CHECK (get_current_role() = 'RECEPCIONISTA');
CREATE POLICY lectura_pacientes ON pacientes FOR SELECT TO authenticated
  USING (get_current_role() IN ('FACTURADOR','ENFERMERO'));
CREATE POLICY medico_pacientes ON pacientes FOR SELECT TO authenticated
  USING (get_current_role() = 'MEDICO' AND medico_atiende(id_paciente));
CREATE POLICY paciente_propio ON pacientes FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());

CREATE POLICY hc_select ON historias_clinicas FOR SELECT TO authenticated USING (
  get_current_role() = 'RECEPCIONISTA'
  OR (get_current_role() = 'MEDICO' AND medico_atiende(id_paciente))
  OR (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente()));

-- ===== 5. Citas =====
CREATE POLICY recep_citas ON citas FOR ALL TO authenticated
  USING (get_current_role() = 'RECEPCIONISTA') WITH CHECK (get_current_role() = 'RECEPCIONISTA');
CREATE POLICY medico_citas ON citas FOR SELECT TO authenticated
  USING (get_current_role() = 'MEDICO' AND id_profesional = mi_profesional());
CREATE POLICY medico_citas_upd ON citas FOR UPDATE TO authenticated
  USING (get_current_role() = 'MEDICO' AND id_profesional = mi_profesional())
  WITH CHECK (id_profesional = mi_profesional());
CREATE POLICY paciente_citas ON citas FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());
CREATE POLICY enfermero_citas ON citas FOR SELECT TO authenticated
  USING (get_current_role() = 'ENFERMERO'
         AND (fecha_hora AT TIME ZONE 'America/Bogota')::date = (NOW() AT TIME ZONE 'America/Bogota')::date);

-- ===== 6. Consulta médica e hijos =====
CREATE POLICY medico_consultas ON consultas FOR ALL TO authenticated
  USING (get_current_role() = 'MEDICO' AND (id_profesional = mi_profesional() OR medico_atiende(id_paciente)))
  WITH CHECK (get_current_role() = 'MEDICO' AND id_profesional = mi_profesional());
CREATE POLICY paciente_consultas ON consultas FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());
CREATE POLICY enfermero_consultas ON consultas FOR SELECT TO authenticated
  USING (get_current_role() = 'ENFERMERO'
         AND (fecha_hora AT TIME ZONE 'America/Bogota')::date = (NOW() AT TIME ZONE 'America/Bogota')::date);
CREATE POLICY facturador_consultas ON consultas FOR SELECT TO authenticated
  USING (get_current_role() = 'FACTURADOR');

-- Hijos de consulta: visibles si la consulta padre es visible para MEDICO o PACIENTE
DO $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['diagnosticos','tratamientos','medicamentos_rec','procedimientos'] LOOP
    EXECUTE format($p$
      CREATE POLICY clinico_select ON %I FOR SELECT TO authenticated USING (
        EXISTS (SELECT 1 FROM consultas c WHERE c.id_consulta = %I.id_consulta
                AND ((get_current_role() = 'MEDICO' AND (c.id_profesional = mi_profesional() OR medico_atiende(c.id_paciente)))
                  OR (get_current_role() = 'PACIENTE' AND c.id_paciente = mi_paciente()))))$p$, t, t);
  END LOOP;
END $$;
-- FACTURADOR ve diagnósticos (solo DX, Tabla 37)
CREATE POLICY facturador_dx ON diagnosticos FOR SELECT TO authenticated USING (get_current_role() = 'FACTURADOR');

-- ===== 7. Facturación =====
CREATE POLICY fact_facturas ON facturas FOR ALL TO authenticated
  USING (get_current_role() = 'FACTURADOR') WITH CHECK (get_current_role() = 'FACTURADOR');
CREATE POLICY paciente_facturas ON facturas FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE' AND id_paciente = mi_paciente());
CREATE POLICY fact_detalle ON factura_detalle FOR ALL TO authenticated
  USING (get_current_role() = 'FACTURADOR') WITH CHECK (get_current_role() = 'FACTURADOR');
CREATE POLICY paciente_detalle ON factura_detalle FOR SELECT TO authenticated
  USING (get_current_role() = 'PACIENTE'
         AND EXISTS (SELECT 1 FROM facturas f WHERE f.id_factura = factura_detalle.id_factura AND f.id_paciente = mi_paciente()));

-- auditoria_log: solo la política admin_all (paso 2) → los demás roles ven 0 filas
