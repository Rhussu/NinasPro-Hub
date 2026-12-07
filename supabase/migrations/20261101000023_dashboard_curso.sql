-- =============================================================================
-- Migration: 20261101000023_dashboard_curso.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Dashboard por curso de la Directiva (RF-10).
--
--   - resumen_cursos(): una fila por instancia activa con sus indicadores, para
--     la tabla «Indicadores por curso» del dashboard nacional.
--   - dashboard_curso(): el detalle de un curso: alumnas, sesiones, asistencia
--     clase a clase, alumnas bajo la meta y fotos pendientes.
--   - progreso_inscripcion(): la asistencia de una inscripción con las mismas
--     reglas del portal de la alumna (migraciones 20 y 21): asistidas =
--     presentes + justificadas recuperadas con ejercicios (25 = 1 clase, hasta
--     2); la meta es el mínimo del curso, o 70 % con un justificativo aceptado.
--   - Solo lectura y solo para la Directiva: a cualquier otra cuenta le
--     responde 403 y registra el intento. No cambia tablas.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. ASISTENCIA DE UNA INSCRIPCIÓN CON LAS REGLAS DEL PORTAL
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.progreso_inscripcion(p_inscripcion_id uuid)
RETURNS TABLE (
  realizadas int,
  presentes int,
  justificadas int,
  recuperadas int,
  asistidas int,
  porcentaje numeric,
  umbral int
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  WITH base AS (
    SELECT
      count(*) FILTER (WHERE c.estado = 'realizada')::int AS realizadas,
      count(*) FILTER (WHERE c.estado = 'realizada' AND aa.estado = 'presente')::int AS presentes,
      count(*) FILTER (WHERE c.estado = 'realizada' AND aa.estado = 'justificada')::int AS justificadas
    FROM public.inscripciones i
    JOIN public.clases c ON c.instancia_curso_id = i.instancia_curso_id
    LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = c.id AND aa.inscripcion_id = i.id
    WHERE i.id = p_inscripcion_id
  ),
  extra AS (
    SELECT
      least(coalesce((SELECT sum(pc.ejercicios_completados) FROM public.participacion_clase pc
                      WHERE pc.inscripcion_id = p_inscripcion_id), 0)::int / 25, 2) AS hitos,
      EXISTS (SELECT 1 FROM public.justificativos_inasistencia j
              WHERE j.inscripcion_id = p_inscripcion_id AND j.estado = 'aceptado') AS con_justificativo,
      (SELECT ic.porcentaje_asistencia_minimo FROM public.inscripciones i
         JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
        WHERE i.id = p_inscripcion_id) AS minimo
  )
  SELECT
    b.realizadas,
    b.presentes,
    b.justificadas,
    least(e.hitos, b.justificadas),
    b.presentes + least(e.hitos, b.justificadas),
    CASE WHEN b.realizadas = 0 THEN NULL
      ELSE round((b.presentes + least(e.hitos, b.justificadas)) * 100.0 / b.realizadas, 1) END,
    CASE WHEN e.con_justificativo THEN least(70, e.minimo) ELSE e.minimo END
  FROM base b CROSS JOIN extra e;
$$;

-- -----------------------------------------------------------------------------
-- 2. INDICADORES POR CURSO (tabla del dashboard nacional)
-- -----------------------------------------------------------------------------
-- Asistencia promedio: presentes sobre los registros de las clases realizadas,
-- el mismo criterio de resumen_sedes().
CREATE OR REPLACE FUNCTION public.resumen_cursos(p_sede_id uuid DEFAULT NULL)
RETURNS TABLE (
  instancia_id uuid,
  sede_id uuid,
  sede_nombre text,
  curso_codigo text,
  curso_nombre text,
  periodo text,
  seccion int,
  fecha_inicio date,
  fecha_termino date,
  vigente boolean,
  alumnas_activas int,
  asistencia_promedio numeric,
  sesiones_realizadas int,
  sesiones_totales int,
  alumnas_bajo_meta int,
  fotos_pendientes int
)
-- No es STABLE: un acceso denegado se registra (denegar_acceso)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_hoy date := public.hoy_chile();
BEGIN
  IF NOT public.is_directorio() THEN
    PERFORM public.denegar_acceso('resumen_cursos', p_sede_id);
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    ic.id,
    s.id,
    s.nombre::text,
    cu.codigo::text,
    cu.nombre::text,
    ic.periodo_academico::text,
    ic.seccion::int,
    ic.fecha_inicio,
    ic.fecha_termino,
    (ic.fecha_inicio <= v_hoy AND ic.fecha_termino >= v_hoy),
    (SELECT count(*) FROM public.inscripciones i
      WHERE i.instancia_curso_id = ic.id AND i.estado = 'activa')::int,
    (SELECT round(count(*) FILTER (WHERE aa.estado = 'presente') * 100.0 / nullif(count(*), 0), 1)
       FROM public.asistencia_alumnas aa
       JOIN public.clases c ON c.id = aa.clase_id
      WHERE c.instancia_curso_id = ic.id AND c.estado = 'realizada'),
    (SELECT count(*) FROM public.clases c WHERE c.instancia_curso_id = ic.id AND c.estado = 'realizada')::int,
    (SELECT count(*) FROM public.clases c WHERE c.instancia_curso_id = ic.id AND c.estado <> 'suspendida')::int,
    (SELECT count(*) FROM public.inscripciones i
       CROSS JOIN LATERAL public.progreso_inscripcion(i.id) pr
      WHERE i.instancia_curso_id = ic.id AND i.estado = 'activa'
        AND pr.porcentaje IS NOT NULL AND pr.porcentaje < pr.umbral)::int,
    (SELECT count(*) FROM public.evidencias_pendientes ep WHERE ep.instancia_curso_id = ic.id)::int
  FROM public.instancias_curso ic
  JOIN public.sedes s ON s.id = ic.sede_id
  JOIN public.cursos cu ON cu.id = ic.curso_id
  WHERE ic.activo AND (p_sede_id IS NULL OR ic.sede_id = p_sede_id)
  ORDER BY (ic.fecha_inicio <= v_hoy AND ic.fecha_termino >= v_hoy) DESC, s.nombre, cu.nombre, ic.seccion;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. DETALLE DE UN CURSO
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.dashboard_curso(p_instancia_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_hoy date := public.hoy_chile();
  v_curso jsonb;
BEGIN
  IF NOT public.is_directorio() THEN
    PERFORM public.denegar_acceso('dashboard_curso', p_instancia_id);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'Solo la Directiva ve el dashboard por curso. El intento quedó registrado.'
    );
  END IF;

  SELECT jsonb_build_object(
    'instancia_id', ic.id,
    'codigo', cu.codigo,
    'nombre', cu.nombre,
    'sede_id', s.id,
    'sede_nombre', s.nombre,
    'periodo', ic.periodo_academico,
    'seccion', ic.seccion,
    'fecha_inicio', ic.fecha_inicio,
    'fecha_termino', ic.fecha_termino,
    'dia_semana', ic.dia_semana,
    'hora_inicio', to_char(ic.hora_inicio, 'HH24:MI'),
    'hora_fin', to_char(ic.hora_fin, 'HH24:MI'),
    'porcentaje_minimo', ic.porcentaje_asistencia_minimo,
    'tutoras', coalesce((
      SELECT jsonb_agg(nullif(btrim(concat_ws(' ', p.nombres, p.apellidos)), '') ORDER BY p.nombres, p.apellidos)
      FROM public.tutores_instancia ti JOIN public.perfiles p ON p.id = ti.tutor_id
      WHERE ti.instancia_curso_id = ic.id
    ), '[]'::jsonb)
  )
  INTO v_curso
  FROM public.instancias_curso ic
  JOIN public.sedes s ON s.id = ic.sede_id
  JOIN public.cursos cu ON cu.id = ic.curso_id
  WHERE ic.id = p_instancia_id;

  IF v_curso IS NULL THEN
    RAISE EXCEPTION 'El curso no existe.' USING ERRCODE = '22023';
  END IF;

  RETURN jsonb_build_object(
    'curso', v_curso,
    'hoy', v_hoy,
    'alumnas', (
      SELECT jsonb_build_object(
        'activas', count(*) FILTER (WHERE i.estado = 'activa'),
        'preinscritas', count(*) FILTER (WHERE i.estado = 'preinscrita'),
        'retiradas', count(*) FILTER (WHERE i.estado = 'retirada'),
        'egresadas', count(*) FILTER (WHERE i.estado = 'egresada')
      )
      FROM public.inscripciones i WHERE i.instancia_curso_id = p_instancia_id
    ),
    'sesiones', (
      SELECT jsonb_build_object(
        'total', count(*) FILTER (WHERE c.estado <> 'suspendida'),
        'realizadas', count(*) FILTER (WHERE c.estado = 'realizada'),
        'programadas', count(*) FILTER (WHERE c.estado = 'programada'),
        'suspendidas', count(*) FILTER (WHERE c.estado = 'suspendida'),
        -- Ya pasó su fecha y no tiene pase de lista
        'sin_registro', count(*) FILTER (WHERE c.estado = 'programada' AND c.fecha < v_hoy)
      )
      FROM public.clases c WHERE c.instancia_curso_id = p_instancia_id
    ),
    'asistencia_promedio', (
      SELECT round(count(*) FILTER (WHERE aa.estado = 'presente') * 100.0 / nullif(count(*), 0), 1)
      FROM public.asistencia_alumnas aa
      JOIN public.clases c ON c.id = aa.clase_id
      WHERE c.instancia_curso_id = p_instancia_id AND c.estado = 'realizada'
    ),
    'clases', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'clase_id', c.id,
        'numero_sesion', c.numero_sesion,
        'fecha', c.fecha,
        'estado', c.estado,
        'tema', pl.tema_titulo,
        'presentes', (SELECT count(*) FROM public.asistencia_alumnas aa WHERE aa.clase_id = c.id AND aa.estado = 'presente'),
        'ausentes', (SELECT count(*) FROM public.asistencia_alumnas aa WHERE aa.clase_id = c.id AND aa.estado = 'ausente'),
        'justificadas', (SELECT count(*) FROM public.asistencia_alumnas aa WHERE aa.clase_id = c.id AND aa.estado = 'justificada'),
        'total', (SELECT count(*) FROM public.asistencia_alumnas aa WHERE aa.clase_id = c.id)
      ) ORDER BY c.fecha, c.numero_sesion)
      FROM public.clases c
      LEFT JOIN public.planificacion_clases pl ON pl.clase_id = c.id
      WHERE c.instancia_curso_id = p_instancia_id
    ), '[]'::jsonb),
    'bajo_meta', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'inscripcion_id', i.id,
        'nombre', btrim(concat_ws(' ', a.nombres, a.apellidos)),
        'porcentaje', pr.porcentaje,
        'asistidas', pr.asistidas,
        'realizadas', pr.realizadas,
        'umbral', pr.umbral,
        'alerta_activa', EXISTS (
          SELECT 1 FROM public.alertas_desercion al WHERE al.inscripcion_id = i.id AND NOT al.atendida
        )
      ) ORDER BY pr.porcentaje, a.apellidos, a.nombres)
      FROM public.inscripciones i
      JOIN public.alumnas a ON a.id = i.alumna_id
      CROSS JOIN LATERAL public.progreso_inscripcion(i.id) pr
      WHERE i.instancia_curso_id = p_instancia_id AND i.estado = 'activa'
        AND pr.porcentaje IS NOT NULL AND pr.porcentaje < pr.umbral
    ), '[]'::jsonb),
    'fotos_pendientes', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'clase_id', ep.clase_id,
        'numero_sesion', ep.numero_sesion,
        'fecha', ep.fecha,
        'tema', ep.clase_tema,
        'horas_sin_foto', ep.horas_sin_foto,
        'tutoras', ep.tutoras
      ) ORDER BY ep.fecha)
      FROM public.evidencias_pendientes ep
      WHERE ep.instancia_curso_id = p_instancia_id
    ), '[]'::jsonb)
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. PERMISOS DE LAS FUNCIONES
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.progreso_inscripcion(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.resumen_cursos(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.dashboard_curso(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resumen_cursos(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dashboard_curso(uuid) TO authenticated;
