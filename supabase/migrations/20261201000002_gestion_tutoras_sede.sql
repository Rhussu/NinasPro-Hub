-- =============================================================================
-- Migration: 20261201000002_gestion_tutoras_sede.sql
-- Descripción: Permite que el Equipo de Gestión asigne y desasigne tutoras a
--              los cursos de su propia sede (RF-1 / US-31).
-- =============================================================================

-- 1. Gestión también ve fichas de voluntariado de su sede aunque aún no tengan cuenta
DROP POLICY voluntarios_select ON public.voluntarios_detalle;
CREATE POLICY voluntarios_select ON public.voluntarios_detalle FOR SELECT TO authenticated
  USING (
    public.is_directorio()
    OR (perfil_id = auth.uid() AND public.current_user_role() IS NOT NULL)
    OR (perfil_id IS NOT NULL AND public.perfil_en_mis_sedes(perfil_id))
    OR (public.es_equipo_gestion() AND sede_id IS NOT NULL AND public.gestiona_sede(sede_id))
  );

-- 2. Asignar voluntaria a curso: Directiva (cualquier sede) o Gestión (su sede)
CREATE OR REPLACE FUNCTION public.asignar_voluntaria_curso(p_id uuid, p_instancia_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_ficha public.voluntarios_detalle;
  v_instancia public.instancias_curso;
BEGIN
  SELECT * INTO v_instancia FROM public.instancias_curso WHERE id = p_instancia_id;
  IF v_instancia.id IS NULL THEN
    RAISE EXCEPTION 'El curso no existe.' USING ERRCODE = '22023';
  END IF;

  IF NOT public.gestiona_sede(v_instancia.sede_id) THEN
    PERFORM public.exigir_directiva('asigna tutoras a los cursos');
  END IF;

  v_ficha := public.ficha_voluntaria(p_id);

  IF NOT public.is_directorio()
     AND v_ficha.sede_id IS DISTINCT FROM v_instancia.sede_id
     AND NOT EXISTS (
       SELECT 1 FROM public.usuarios_sedes us
       WHERE us.perfil_id = v_ficha.perfil_id AND us.sede_id = v_instancia.sede_id
     ) THEN
    RAISE EXCEPTION 'Solo puedes asignar tutoras pertenecientes a tu sede.' USING ERRCODE = '42501';
  END IF;

  IF v_ficha.fecha_salida IS NOT NULL THEN
    RAISE EXCEPTION 'La voluntaria ya no participa del voluntariado: no se asigna a cursos.' USING ERRCODE = '22023';
  END IF;
  IF NOT v_ficha.declaracion_adhesion_firmada THEN
    RAISE EXCEPTION 'Para asignarla a un curso, la voluntaria debe tener firmada la declaración de adhesión.'
      USING ERRCODE = '22023';
  END IF;
  IF v_ficha.perfil_id IS NULL THEN
    RAISE EXCEPTION 'Aún no crea su cuenta con %: podrás asignarla cuando entre por primera vez.', v_ficha.correo
      USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.tutores_instancia WHERE instancia_curso_id = p_instancia_id AND tutor_id = v_ficha.perfil_id
  ) THEN
    RAISE EXCEPTION 'Ya está asignada a este curso.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.tutores_instancia (instancia_curso_id, tutor_id, asignado_por)
  VALUES (p_instancia_id, v_ficha.perfil_id, auth.uid());
  INSERT INTO public.usuarios_sedes (perfil_id, sede_id) VALUES (v_ficha.perfil_id, v_instancia.sede_id)
  ON CONFLICT (perfil_id, sede_id) DO NOTHING;
END;
$$;

-- 3. Quitar voluntaria de curso: Directiva o Gestión de esa sede (si aún no registra clases)
CREATE OR REPLACE FUNCTION public.quitar_voluntaria_curso(p_id uuid, p_instancia_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_ficha public.voluntarios_detalle;
  v_instancia public.instancias_curso;
BEGIN
  SELECT * INTO v_instancia FROM public.instancias_curso WHERE id = p_instancia_id;
  IF v_instancia.id IS NULL THEN
    RAISE EXCEPTION 'El curso no existe.' USING ERRCODE = '22023';
  END IF;

  IF NOT public.gestiona_sede(v_instancia.sede_id) THEN
    PERFORM public.exigir_directiva('asigna tutoras a los cursos');
  END IF;

  v_ficha := public.ficha_voluntaria(p_id);
  IF v_ficha.perfil_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.tutores_instancia WHERE instancia_curso_id = p_instancia_id AND tutor_id = v_ficha.perfil_id
  ) THEN
    RAISE EXCEPTION 'No está asignada a este curso.' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.asistencia_tutores at JOIN public.clases c ON c.id = at.clase_id
    WHERE c.instancia_curso_id = p_instancia_id AND at.tutor_id = v_ficha.perfil_id
  ) OR EXISTS (
    SELECT 1 FROM public.tareas_semanales_tutores t JOIN public.clases c ON c.id = t.clase_id
    WHERE c.instancia_curso_id = p_instancia_id AND t.tutor_id = v_ficha.perfil_id
  ) THEN
    RAISE EXCEPTION 'Ya tiene clases o roles registrados en este curso: queda en su trayectoria.' USING ERRCODE = '22023';
  END IF;

  DELETE FROM public.tutores_instancia WHERE instancia_curso_id = p_instancia_id AND tutor_id = v_ficha.perfil_id;
END;
$$;
