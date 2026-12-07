-- =============================================================================
-- Migration: 20261101000022_planificacion_editor.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Editor de planificación de clases (RF-13).
--
--   - Las tutoras y el Equipo de Gestión de la sede (y la Directiva) editan el
--     tema, la descripción y los recursos (enlaces https) de cada clase, y
--     deciden si se publica para las alumnas.
--   - guardar_planificacion_clase() guarda la planificación y sus recursos en
--     una sola transacción; eliminar_planificacion_clase() la quita.
--   - planificacion_curso() entrega todas las clases de un curso con su
--     planificación y sus recursos, para la vista del editor.
--   - No cambia columnas ni políticas: las tablas planificacion_clases y
--     recursos_clase ya existen (migraciones 01 y 05). Solo se agregan los
--     triggers de auditoría (RF-12).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. GUARDAR LA PLANIFICACIÓN DE UNA CLASE
-- -----------------------------------------------------------------------------
-- p_recursos: [{"titulo": "...", "tipo": "slides", "url": "https://..."}, ...]
-- El orden del arreglo es el orden en que se muestran.
CREATE OR REPLACE FUNCTION public.guardar_planificacion_clase(
  p_clase_id uuid,
  p_tema text,
  p_descripcion text DEFAULT NULL,
  p_publicado boolean DEFAULT false,
  p_recursos jsonb DEFAULT '[]'::jsonb
)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_clase public.clases;
  v_tema text := btrim(coalesce(p_tema, ''));
  v_descripcion text := nullif(btrim(coalesce(p_descripcion, '')), '');
  v_recursos jsonb := coalesce(p_recursos, '[]'::jsonb);
  v_recurso jsonb;
  v_titulo text;
  v_tipo text;
  v_url text;
BEGIN
  SELECT * INTO v_clase FROM public.clases WHERE id = p_clase_id;
  IF v_clase.id IS NULL OR NOT public.es_staff_sede(public.sede_instancia(v_clase.instancia_curso_id)) THEN
    RAISE EXCEPTION 'Solo las tutoras y el Equipo de Gestión de la sede editan la planificación.' USING ERRCODE = '42501';
  END IF;
  IF v_clase.estado = 'suspendida' THEN
    RAISE EXCEPTION 'La clase está suspendida: no lleva planificación.' USING ERRCODE = '22023';
  END IF;

  IF v_tema = '' THEN
    RAISE EXCEPTION 'Escribe el tema de la clase.' USING ERRCODE = '22023';
  END IF;
  IF char_length(v_tema) > 200 THEN
    RAISE EXCEPTION 'El tema admite hasta 200 caracteres.' USING ERRCODE = '22023';
  END IF;
  IF char_length(coalesce(v_descripcion, '')) > 2000 THEN
    RAISE EXCEPTION 'La descripción admite hasta 2000 caracteres.' USING ERRCODE = '22023';
  END IF;

  IF jsonb_typeof(v_recursos) <> 'array' THEN
    RAISE EXCEPTION 'Los recursos deben ser una lista.' USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(v_recursos) > 10 THEN
    RAISE EXCEPTION 'Una clase admite hasta 10 recursos.' USING ERRCODE = '22023';
  END IF;

  FOR v_recurso IN SELECT r FROM jsonb_array_elements(v_recursos) AS r LOOP
    v_titulo := btrim(coalesce(v_recurso ->> 'titulo', ''));
    v_tipo := btrim(coalesce(v_recurso ->> 'tipo', ''));
    v_url := btrim(coalesce(v_recurso ->> 'url', ''));
    IF v_titulo = '' OR char_length(v_titulo) > 120 THEN
      RAISE EXCEPTION 'Cada recurso lleva un título de hasta 120 caracteres.' USING ERRCODE = '22023';
    END IF;
    IF v_tipo NOT IN ('slides', 'guia', 'codigo', 'ejercicios', 'video', 'otro') THEN
      RAISE EXCEPTION 'Tipo de recurso desconocido: %.', v_tipo USING ERRCODE = '22023';
    END IF;
    IF v_url !~* '^https://[^[:space:]]+\.[^[:space:]]+$' THEN
      RAISE EXCEPTION 'El enlace «%» debe empezar con https:// (solo enlaces seguros).', v_titulo USING ERRCODE = '22023';
    END IF;
  END LOOP;

  INSERT INTO public.planificacion_clases (clase_id, tema_titulo, descripcion_contenidos, publicado_para_alumnas, creado_por)
  VALUES (p_clase_id, v_tema, v_descripcion, coalesce(p_publicado, false), auth.uid())
  ON CONFLICT (clase_id) DO UPDATE
    SET tema_titulo = EXCLUDED.tema_titulo,
        descripcion_contenidos = EXCLUDED.descripcion_contenidos,
        publicado_para_alumnas = EXCLUDED.publicado_para_alumnas,
        updated_at = timezone('utc'::text, now());

  -- Los recursos se reemplazan completos; los que no cambian no se tocan
  DELETE FROM public.recursos_clase r
  WHERE r.clase_id = p_clase_id
    AND NOT EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_recursos) WITH ORDINALITY AS n(rec, pos)
      WHERE btrim(n.rec ->> 'titulo') = r.titulo
        AND btrim(n.rec ->> 'tipo') = r.tipo
        AND btrim(n.rec ->> 'url') = r.url
        AND (n.pos - 1)::int = r.orden
    );

  INSERT INTO public.recursos_clase (clase_id, titulo, tipo, url, orden)
  SELECT p_clase_id, btrim(n.rec ->> 'titulo'), btrim(n.rec ->> 'tipo'), btrim(n.rec ->> 'url'), (n.pos - 1)::int
  FROM jsonb_array_elements(v_recursos) WITH ORDINALITY AS n(rec, pos)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.recursos_clase r
    WHERE r.clase_id = p_clase_id
      AND r.titulo = btrim(n.rec ->> 'titulo')
      AND r.tipo = btrim(n.rec ->> 'tipo')
      AND r.url = btrim(n.rec ->> 'url')
      AND r.orden = (n.pos - 1)::int
  );
END;
$$;

-- Quita la planificación y los recursos de una clase
CREATE OR REPLACE FUNCTION public.eliminar_planificacion_clase(p_clase_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NOT coalesce(public.es_staff_sede(public.sede_clase(p_clase_id)), false) THEN
    RAISE EXCEPTION 'Solo las tutoras y el Equipo de Gestión de la sede editan la planificación.' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.recursos_clase WHERE clase_id = p_clase_id;
  DELETE FROM public.planificacion_clases WHERE clase_id = p_clase_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. LECTURA DEL EDITOR: TODAS LAS CLASES DEL CURSO CON SU PLANIFICACIÓN
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.planificacion_curso(p_instancia_id uuid)
RETURNS TABLE (
  clase_id uuid,
  numero_sesion int,
  fecha date,
  estado public.estado_clase,
  es_especial boolean,
  tema text,
  descripcion text,
  publicado boolean,
  actualizado_en timestamptz,
  recursos jsonb
)
-- No es STABLE: un acceso denegado se registra (denegar_acceso)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
#variable_conflict use_column
BEGIN
  IF NOT coalesce(public.es_staff_sede(public.sede_instancia(p_instancia_id)), false) THEN
    PERFORM public.denegar_acceso('planificacion_curso', p_instancia_id);
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    c.id,
    c.numero_sesion,
    c.fecha,
    c.estado,
    c.es_especial,
    pl.tema_titulo::text,
    pl.descripcion_contenidos,
    coalesce(pl.publicado_para_alumnas, false),
    coalesce(pl.updated_at, pl.created_at),
    coalesce((
      SELECT jsonb_agg(jsonb_build_object('id', r.id, 'titulo', r.titulo, 'tipo', r.tipo, 'url', r.url)
                       ORDER BY r.orden, r.titulo)
      FROM public.recursos_clase r WHERE r.clase_id = c.id
    ), '[]'::jsonb)
  FROM public.clases c
  LEFT JOIN public.planificacion_clases pl ON pl.clase_id = c.id
  WHERE c.instancia_curso_id = p_instancia_id
  ORDER BY c.fecha, c.numero_sesion;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. AUDITORÍA (RF-12)
-- -----------------------------------------------------------------------------
CREATE TRIGGER planificacion_clases_auditar
  AFTER INSERT OR UPDATE OR DELETE ON public.planificacion_clases
  FOR EACH ROW EXECUTE FUNCTION public.auditar();
CREATE TRIGGER recursos_clase_auditar
  AFTER INSERT OR UPDATE OR DELETE ON public.recursos_clase
  FOR EACH ROW EXECUTE FUNCTION public.auditar();

-- Etiquetas legibles de la bitácora: las de la migración 20 más las nuevas
CREATE OR REPLACE FUNCTION public.etiqueta_tabla_auditada(p_tabla text)
RETURNS text
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT CASE p_tabla
    WHEN 'asistencia_alumnas' THEN 'Asistencia de alumna'
    WHEN 'participacion_clase' THEN 'Participación en clase'
    WHEN 'justificativos_inasistencia' THEN 'Justificativo'
    WHEN 'alertas_desercion' THEN 'Alerta de deserción'
    WHEN 'alumnas' THEN 'Ficha de alumna'
    WHEN 'apoderados' THEN 'Apoderado/a'
    WHEN 'inscripciones' THEN 'Inscripción'
    WHEN 'autorizaciones_apoderado' THEN 'Autorizaciones del apoderado'
    WHEN 'autorizaciones_imagen_canales' THEN 'Autorización de imagen por canal'
    WHEN 'asistencia_tutores' THEN 'Asistencia de tutora'
    WHEN 'evidencias_fotograficas' THEN 'Foto de evidencia'
    WHEN 'voluntarios_detalle' THEN 'Ficha de voluntariado'
    WHEN 'tutores_instancia' THEN 'Asignación de tutora a curso'
    WHEN 'rol_tarea_tutor' THEN 'Catálogo de roles de tutoras'
    WHEN 'tareas_semanales_tutores' THEN 'Rol de tutora en una clase'
    WHEN 'planificacion_clases' THEN 'Planificación de clase'
    WHEN 'recursos_clase' THEN 'Recurso de clase'
    ELSE p_tabla
  END;
$$;

-- -----------------------------------------------------------------------------
-- 4. PERMISOS DE LAS FUNCIONES
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.etiqueta_tabla_auditada(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guardar_planificacion_clase(uuid, text, text, boolean, jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.eliminar_planificacion_clase(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.planificacion_curso(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.guardar_planificacion_clase(uuid, text, text, boolean, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.eliminar_planificacion_clase(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.planificacion_curso(uuid) TO authenticated;
