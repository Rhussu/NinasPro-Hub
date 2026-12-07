-- =============================================================================
-- Migration: 20261201000001_reporte_patrocinadores.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Reporte para patrocinadores (RF-15), versión mínima.
--
--   - reporte_patrocinadores(curso, período): para un curso y un período
--     devuelve SOLO cifras agregadas: sesiones realizadas, asistencia (presentes
--     sobre registros) y fotos aptas (RB-9). No incluye nombres ni RUT (RB-5).
--   - Solo la Directiva lo puede generar; cualquier otro rol recibe 403.
--   - Cada vez que se genera, queda registrado en auditoria_accesos_descargas,
--     igual que exportar_reporte().
--   - Cuenta las clases con estado 'realizada' y excluye las instancias con
--     activo = false, el mismo criterio de resumen_sedes() y de
--     asistencia_por_curso().
--   - Fotos aptas: evidencias_fotograficas.apta_para_evidencia = true (RB-3).
--     No cambia tablas.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.reporte_patrocinadores(p_curso_id uuid, p_periodo text)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_curso public.cursos;
  v_sedes int;
  v_sesiones int;
  v_presentes int;
  v_registros int;
  v_fotos int;
  v_urls jsonb;
BEGIN
  -- Solo la Directiva (responde 42501 a cualquier otro rol)
  PERFORM public.exigir_directiva('genera el reporte para patrocinadores');

  IF p_curso_id IS NULL OR coalesce(btrim(p_periodo), '') = '' THEN
    RAISE EXCEPTION 'Elige el curso y el período.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_curso FROM public.cursos WHERE id = p_curso_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El curso no existe.' USING ERRCODE = '22023';
  END IF;

  -- Sedes que dictan el curso en ese período
  SELECT count(DISTINCT ic.sede_id)::int INTO v_sedes
  FROM public.instancias_curso ic
  WHERE ic.curso_id = p_curso_id AND ic.periodo_academico = p_periodo AND ic.activo;

  -- Sesiones realizadas
  SELECT count(*)::int INTO v_sesiones
  FROM public.clases c
  JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
  WHERE ic.curso_id = p_curso_id AND ic.periodo_academico = p_periodo AND ic.activo
    AND c.estado = 'realizada';

  -- Asistencia agregada: presentes sobre el total de registros
  SELECT (count(*) FILTER (WHERE aa.estado = 'presente'))::int, count(*)::int
    INTO v_presentes, v_registros
  FROM public.asistencia_alumnas aa
  JOIN public.clases c ON c.id = aa.clase_id
  JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
  WHERE ic.curso_id = p_curso_id AND ic.periodo_academico = p_periodo AND ic.activo
    AND c.estado = 'realizada';

  -- Fotos aptas (cantidad)
  SELECT count(*)::int INTO v_fotos
  FROM public.evidencias_fotograficas ef
  JOIN public.clases c ON c.id = ef.clase_id
  JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
  WHERE ic.curso_id = p_curso_id AND ic.periodo_academico = p_periodo AND ic.activo
    AND ef.apta_para_evidencia;

  -- Las 12 fotos aptas más recientes, para mostrarlas en el reporte
  SELECT coalesce(jsonb_agg(f.archivo_url), '[]'::jsonb) INTO v_urls
  FROM (
    SELECT ef.archivo_url
    FROM public.evidencias_fotograficas ef
    JOIN public.clases c ON c.id = ef.clase_id
    JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
    WHERE ic.curso_id = p_curso_id AND ic.periodo_academico = p_periodo AND ic.activo
      AND ef.apta_para_evidencia
    ORDER BY ef.subida_en DESC
    LIMIT 12
  ) f;

  -- Queda en la bitácora de descargas (igual que exportar_reporte)
  INSERT INTO public.auditoria_accesos_descargas
    (usuario_id, tipo_operacion, tipo_reporte, filtro_curso_id, periodo_filtrado,
     formato_archivo, cantidad_registros, disociado)
  VALUES
    (auth.uid(), 'reporte_patrocinadores', 'patrocinadores', p_curso_id, left(p_periodo, 20),
     'JSON', v_registros, true);

  RETURN jsonb_build_object(
    'curso', jsonb_build_object('codigo', v_curso.codigo, 'nombre', v_curso.nombre),
    'periodo', p_periodo,
    'sedes', v_sedes,
    'sesiones_realizadas', v_sesiones,
    'asistencia', jsonb_build_object(
      'presentes', v_presentes,
      'registros', v_registros,
      'porcentaje', round(v_presentes * 100.0 / nullif(v_registros, 0), 1)
    ),
    'fotos_aptas', v_fotos,
    'fotos', v_urls
  );
END;
$$;

REVOKE ALL ON FUNCTION public.reporte_patrocinadores(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reporte_patrocinadores(uuid, text) TO authenticated;