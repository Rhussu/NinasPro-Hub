-- =============================================================================
-- Migration: 20261101000026_pendientes_historial_tutora_designada.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Cierra tres desvíos entre el SRS y el MVP (iteración de diciembre).
--
--   - RF-4 E1: las alumnas con la autorización de datos pendiente tras dos
--     sesiones aparecen en la lista de pendientes del Equipo de Gestión de su
--     sede (consentimientos_pendientes()). Gestión solo la consulta para
--     contactar a la apoderada: las autorizaciones las sigue registrando la
--     Directiva (US-10, US-11).
--   - RF-14 A4, E2 y E3: el portal de la alumna trae su historial de cursos
--     anteriores en solo lectura, con su asistencia, su porcentaje final y su
--     participación. Sin cursos anteriores, el historial viene vacío.
--   - RF-24: la asistencia del equipo la pasa la tutora designada para la clase
--     (un rol del catálogo marcado con pasa_lista_tutoras) o el Equipo de
--     Gestión de la sede. Antes cualquier tutora de la sede podía guardarla.
--   - DEF-08: la nómina contaba las sesiones transcurridas con la fecha UTC
--     (current_date) y no con la de Chile (hoy_chile()).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. SESIONES TRANSCURRIDAS DESDE LA INSCRIPCIÓN (RF-4 E1, US-11 E3)
-- -----------------------------------------------------------------------------
-- Clases no suspendidas de la instancia entre la fecha de inscripción y hoy (Chile)
CREATE OR REPLACE FUNCTION public.sesiones_desde_inscripcion(p_instancia uuid, p_desde date)
RETURNS int
LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT count(*)::int
  FROM public.clases cl
  WHERE cl.instancia_curso_id = p_instancia
    AND cl.estado <> 'suspendida'
    AND cl.fecha >= p_desde
    AND cl.fecha <= public.hoy_chile();
$$;

-- La nómina de la Directiva usa la misma cuenta (corrige DEF-08)
CREATE OR REPLACE VIEW public.nomina_alumnas WITH (security_invoker = true) AS
SELECT
  i.id AS inscripcion_id,
  i.alumna_id,
  a.rut,
  a.nombres,
  a.apellidos,
  i.instancia_curso_id,
  ic.sede_id,
  s.nombre AS sede_nombre,
  c.codigo AS curso_codigo,
  c.nombre AS curso_nombre,
  ic.periodo_academico,
  ic.seccion,
  ic.fecha_inicio,
  i.estado,
  i.fecha_inscripcion,
  i.fecha_retiro,
  i.motivo_retiro,
  coalesce(au.autoriza_tratamiento_datos, 'pendiente') AS tratamiento_datos,
  coalesce(au.autoriza_tratamiento_datos = 'otorgada' AND au.autoriza_uso_imagen_general = 'otorgada', false)
    AS autoriza_fotos,
  asis.clases_computables,
  asis.clases_asistidas,
  ses.sesiones_transcurridas,
  (i.estado = 'preinscrita' AND ses.sesiones_transcurridas >= 2) AS regularizacion_urgente
FROM public.inscripciones i
JOIN public.alumnas a ON a.id = i.alumna_id
JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
JOIN public.sedes s ON s.id = ic.sede_id
JOIN public.cursos c ON c.id = ic.curso_id
LEFT JOIN public.autorizaciones_apoderado au ON au.alumna_id = i.alumna_id
LEFT JOIN LATERAL (
  SELECT
    count(*)::int AS clases_computables,
    count(*) FILTER (WHERE aa.estado = 'presente')::int AS clases_asistidas
  FROM public.clases cl
  LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = cl.id AND aa.inscripcion_id = i.id
  WHERE cl.instancia_curso_id = i.instancia_curso_id AND cl.estado = 'realizada'
) asis ON true
LEFT JOIN LATERAL (
  SELECT public.sesiones_desde_inscripcion(i.instancia_curso_id, i.fecha_inscripcion) AS sesiones_transcurridas
) ses ON true
WHERE public.is_directorio();

-- -----------------------------------------------------------------------------
-- 2. PENDIENTES DE CONSENTIMIENTO PARA GESTIÓN (RF-4 E1)
-- -----------------------------------------------------------------------------
-- Preinscritas de cursos vigentes que llevan 2 o más sesiones sin la
-- autorización de datos otorgada. Gestión ve las de su sede y la Directiva,
-- todas. Trae el contacto de la apoderada para regularizar, sin el RUT
-- (RB-8: Gestión no lo necesita para esta tarea).
CREATE OR REPLACE FUNCTION public.consentimientos_pendientes()
RETURNS TABLE (
  inscripcion_id uuid,
  alumna_id uuid,
  nombres text,
  apellidos text,
  instancia_id uuid,
  sede_id uuid,
  sede_nombre text,
  curso_codigo text,
  curso_nombre text,
  seccion int,
  fecha_inscripcion date,
  sesiones_transcurridas int,
  tratamiento_datos public.estado_autorizacion,
  apoderado_nombre text,
  apoderado_telefono text,
  apoderado_correo text
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
#variable_conflict use_column
BEGIN
  IF NOT (public.is_directorio() OR public.es_equipo_gestion()) THEN
    PERFORM public.denegar_acceso('consentimientos_pendientes', NULL);
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    i.id,
    a.id,
    a.nombres::text,
    a.apellidos::text,
    ic.id,
    ic.sede_id,
    s.nombre::text,
    cu.codigo::text,
    cu.nombre::text,
    ic.seccion::int,
    i.fecha_inscripcion,
    x.sesiones,
    coalesce(au.autoriza_tratamiento_datos, 'pendiente'::public.estado_autorizacion),
    nullif(btrim(concat_ws(' ', ap.nombres, ap.apellidos)), ''),
    ap.telefono::text,
    ap.correo::text
  FROM public.inscripciones i
  JOIN public.alumnas a ON a.id = i.alumna_id
  JOIN public.apoderados ap ON ap.id = a.apoderado_id
  JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
  JOIN public.sedes s ON s.id = ic.sede_id
  JOIN public.cursos cu ON cu.id = ic.curso_id
  LEFT JOIN public.autorizaciones_apoderado au ON au.alumna_id = a.id
  CROSS JOIN LATERAL (
    SELECT public.sesiones_desde_inscripcion(ic.id, i.fecha_inscripcion) AS sesiones
  ) x
  WHERE i.estado = 'preinscrita'
    AND ic.activo
    AND ic.fecha_termino >= public.hoy_chile()
    AND x.sesiones >= 2
    AND public.gestiona_sede(ic.sede_id)
  ORDER BY x.sesiones DESC, s.nombre, a.apellidos, a.nombres;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. PORTAL DE LA ALUMNA CON HISTORIAL (RF-14 A4, E2, E3)
-- -----------------------------------------------------------------------------
-- Datos de una inscripción para el portal: curso, sesiones, asistencia,
-- ejercicios y podios. La usa portal_alumna() para el curso vigente y para
-- cada curso del historial; no se expone a la app (no valida a quién pertenece).
CREATE OR REPLACE FUNCTION public.datos_portal_inscripcion(p_inscripcion_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_insc public.inscripciones;
  v_ic public.instancias_curso;
  v_hoy date := public.hoy_chile();
  v_realizadas int;
  v_presentes int;
  v_justificadas int;
  v_ejercicios int;
  v_aceptados int;
  v_total int;
  v_restantes int;
  v_minimo int;
  v_umbral int;
  v_hitos int;
  v_recuperadas int;
  v_asistidas int;
  v_curso jsonb;
  v_sesiones jsonb;
  v_podios jsonb;
BEGIN
  SELECT * INTO v_insc FROM public.inscripciones WHERE id = p_inscripcion_id;
  SELECT * INTO v_ic FROM public.instancias_curso WHERE id = v_insc.instancia_curso_id;
  v_minimo := v_ic.porcentaje_asistencia_minimo;

  SELECT jsonb_build_object(
    'instancia_id', ic.id,
    'codigo', cu.codigo,
    'nombre', cu.nombre,
    'periodo', ic.periodo_academico,
    'seccion', ic.seccion,
    'sede_nombre', s.nombre,
    'classroom_url', ic.classroom_url,
    'juez_virtual_url', ic.juez_virtual_url,
    'porcentaje_minimo', ic.porcentaje_asistencia_minimo,
    'fecha_inicio', ic.fecha_inicio,
    'fecha_termino', ic.fecha_termino
  )
  INTO v_curso
  FROM public.instancias_curso ic
  JOIN public.cursos cu ON cu.id = ic.curso_id
  JOIN public.sedes s ON s.id = ic.sede_id
  WHERE ic.id = v_ic.id;

  SELECT
    count(*) FILTER (WHERE c.estado = 'realizada'),
    count(*) FILTER (WHERE c.estado = 'realizada' AND aa.estado = 'presente'),
    count(*) FILTER (WHERE c.estado = 'realizada' AND aa.estado = 'justificada'),
    count(*) FILTER (WHERE c.estado <> 'suspendida'),
    count(*) FILTER (WHERE c.estado = 'programada' AND c.fecha >= v_hoy)
  INTO v_realizadas, v_presentes, v_justificadas, v_total, v_restantes
  FROM public.clases c
  LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = c.id AND aa.inscripcion_id = v_insc.id
  WHERE c.instancia_curso_id = v_ic.id;

  SELECT coalesce(sum(pc.ejercicios_completados), 0)::int INTO v_ejercicios
  FROM public.participacion_clase pc WHERE pc.inscripcion_id = v_insc.id;

  SELECT count(*)::int INTO v_aceptados
  FROM public.justificativos_inasistencia j
  WHERE j.inscripcion_id = v_insc.id AND j.estado = 'aceptado';

  -- Mismas reglas que la migración 21: la justificada cuenta como ausente y
  -- solo baja la meta al 70 % una vez; los ejercicios recuperan hasta 2.
  v_umbral := CASE WHEN v_aceptados > 0 THEN least(70, v_minimo) ELSE v_minimo END;
  v_hitos := least(v_ejercicios / 25, 2);
  v_recuperadas := least(v_hitos, v_justificadas);
  v_asistidas := v_presentes + v_recuperadas;

  SELECT jsonb_build_object(
    'primero', count(*) FILTER (WHERE pc.podio_kahoot = 1),
    'segundo', count(*) FILTER (WHERE pc.podio_kahoot = 2),
    'tercero', count(*) FILTER (WHERE pc.podio_kahoot = 3)
  ) INTO v_podios
  FROM public.participacion_clase pc WHERE pc.inscripcion_id = v_insc.id;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id', c.id,
    'numero_sesion', c.numero_sesion,
    'fecha', c.fecha,
    'hora_inicio', to_char(c.hora_inicio, 'HH24:MI'),
    'hora_fin', to_char(c.hora_fin, 'HH24:MI'),
    'estado', c.estado,
    'es_especial', c.es_especial,
    'motivo_suspension', c.motivo_suspension,
    'tema', pl.tema_titulo,
    'asistencia', aa.estado,
    'ejercicios', pc.ejercicios_completados,
    'participo_activa', pc.participo_activa,
    'podio_kahoot', pc.podio_kahoot,
    'recursos', coalesce((
      SELECT jsonb_agg(jsonb_build_object('id', r.id, 'titulo', r.titulo, 'tipo', r.tipo, 'url', r.url)
                       ORDER BY r.orden, r.titulo)
      FROM public.recursos_clase r WHERE r.clase_id = c.id
    ), '[]'::jsonb)
  ) ORDER BY c.fecha, c.numero_sesion), '[]'::jsonb)
  INTO v_sesiones
  FROM public.clases c
  LEFT JOIN public.planificacion_clases pl ON pl.clase_id = c.id AND pl.publicado_para_alumnas
  LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = c.id AND aa.inscripcion_id = v_insc.id
  LEFT JOIN public.participacion_clase pc ON pc.clase_id = c.id AND pc.inscripcion_id = v_insc.id
  WHERE c.instancia_curso_id = v_ic.id;

  RETURN jsonb_build_object(
    'inscripcion', jsonb_build_object(
      'id', v_insc.id,
      'estado', v_insc.estado,
      'fecha_retiro', v_insc.fecha_retiro,
      'periodo_cerrado', v_ic.fecha_termino < v_hoy,
      -- RF-14 A4/E2: un curso cerrado o una inscripción que no está activa se ve
      -- en solo lectura (sin justificar ni responder encuestas)
      'solo_lectura', v_insc.estado <> 'activa' OR v_ic.fecha_termino < v_hoy
    ),
    'curso', v_curso,
    'sesiones', v_sesiones,
    'asistencia', jsonb_build_object(
      'realizadas', v_realizadas,
      'presentes', v_presentes,
      'justificadas', v_justificadas,
      'recuperadas', v_recuperadas,
      'asistidas', v_asistidas,
      'porcentaje', CASE WHEN v_realizadas = 0 THEN NULL ELSE round(v_asistidas * 100.0 / v_realizadas, 1) END,
      'umbral', v_umbral,
      'umbral_reducido', v_umbral < v_minimo,
      'justificativos_aceptados', v_aceptados,
      'total_clases', v_total,
      'restantes', v_restantes,
      -- Clases que le faltan para alcanzar el umbral sobre el total del curso (US-25 E2)
      'clases_necesarias', greatest(0, ceil(v_umbral * v_total / 100.0)::int - v_asistidas)
    ),
    'ejercicios', jsonb_build_object('total', v_ejercicios, 'hitos', v_hitos),
    'podios', v_podios
  );
END;
$$;

-- El portal conserva la forma de la migración 20 (la app no cambia para el
-- curso vigente) y suma 'historial': los otros cursos de la alumna, del más
-- reciente al más antiguo. Las preinscripciones no van al historial: sin
-- consentimiento no participó (RB-1).
CREATE OR REPLACE FUNCTION public.portal_alumna(p_alumna_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_alumna_id uuid := public.alumna_actual_id();
  v_alumna public.alumnas;
  v_apoderado public.apoderados;
  v_insc public.inscripciones;
  v_base jsonb;
  v_datos jsonb;
  v_historial jsonb;
BEGIN
  IF v_alumna_id IS NULL OR (p_alumna_id IS NOT NULL AND p_alumna_id <> v_alumna_id) THEN
    PERFORM public.denegar_acceso('portal_alumna', p_alumna_id);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'Solo puedes ver tu propio portal. El intento quedó registrado.'
    );
  END IF;

  SELECT * INTO v_alumna FROM public.alumnas WHERE id = v_alumna_id;
  SELECT * INTO v_apoderado FROM public.apoderados WHERE id = v_alumna.apoderado_id;

  -- Curso vigente: el activo; si no hay, el más reciente (E2: la retirada
  -- conserva la lectura de su curso)
  SELECT i.* INTO v_insc
  FROM public.inscripciones i
  JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
  WHERE i.alumna_id = v_alumna_id
  ORDER BY i.estado = 'activa' DESC, ic.fecha_inicio DESC
  LIMIT 1;

  v_base := jsonb_build_object(
    'alumna', jsonb_build_object(
      'id', v_alumna.id, 'nombres', v_alumna.nombres, 'apellidos', v_alumna.apellidos,
      'rut', public.formatear_rut(v_alumna.rut)
    ),
    'apoderado', jsonb_build_object(
      'nombre', btrim(concat_ws(' ', v_apoderado.nombres, v_apoderado.apellidos)),
      'telefono', v_apoderado.telefono
    ),
    'hoy', public.hoy_chile()
  );

  IF v_insc.id IS NULL THEN
    RETURN v_base || jsonb_build_object('inscripcion', NULL, 'historial', '[]'::jsonb);
  END IF;

  v_datos := public.datos_portal_inscripcion(v_insc.id);

  -- E3: sin cursos anteriores el historial viene vacío y la app no lo muestra
  SELECT coalesce(jsonb_agg(public.datos_portal_inscripcion(i.id) ORDER BY ic.fecha_inicio DESC), '[]'::jsonb)
  INTO v_historial
  FROM public.inscripciones i
  JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
  WHERE i.alumna_id = v_alumna_id
    AND i.id <> v_insc.id
    AND i.estado <> 'preinscrita';

  RETURN v_base || v_datos || jsonb_build_object('historial', v_historial);
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. TUTORA DESIGNADA PARA LA ASISTENCIA DEL EQUIPO (RF-24, US-33)
-- -----------------------------------------------------------------------------
-- Un rol del catálogo puede llevar el pase de lista de tutoras. Gestión lo
-- asigna en cada clase con los roles de siempre (US-43) y la Directiva decide
-- qué roles lo llevan en Ajustes → Roles de tutoras.
ALTER TABLE public.rol_tarea_tutor
  ADD COLUMN pasa_lista_tutoras BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN public.rol_tarea_tutor.pasa_lista_tutoras IS
  'Quien tiene este rol en una clase es la tutora designada para pasar la lista del equipo (RF-24).';

-- Los roles que ya describen el pase de lista (el del enum original y el que usa la sede)
UPDATE public.rol_tarea_tutor SET pasa_lista_tutoras = true
WHERE codigo IN ('registro_asistencia', 'foto_asistencia');

-- La usuaria tiene en la clase un rol con pase de lista de tutoras
CREATE OR REPLACE FUNCTION public.es_tutora_designada(p_clase_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tareas_semanales_tutores t
    JOIN public.rol_tarea_tutor r ON r.id = t.rol_tarea_tutor_id
    WHERE t.clase_id = p_clase_id AND t.tutor_id = auth.uid() AND r.pasa_lista_tutoras
  );
$$;

-- Gestión de la sede (y la Directiva), o la tutora designada de la sede
CREATE OR REPLACE FUNCTION public.puede_pasar_lista_tutoras(p_clase_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.gestiona_sede(public.sede_clase(p_clase_id))
    OR (public.es_staff_sede(public.sede_clase(p_clase_id)) AND public.es_tutora_designada(p_clase_id));
$$;

-- Mismas reglas de la migración 15 (idempotente y gana el último guardado),
-- ahora solo para quien puede pasar esta lista
CREATE OR REPLACE FUNCTION public.guardar_asistencia_tutores(
  p_clase_id uuid,
  p_registros jsonb,
  p_guardado_en timestamptz DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_clase public.clases;
  v_momento timestamptz := public.momento_guardado(p_guardado_en);
  v_fila record;
  v_actual public.asistencia_tutores;
  v_guardados int := 0;
  v_sin_cambios int := 0;
  v_posteriores int := 0;
BEGIN
  v_clase := public.clase_operable(p_clase_id);

  IF NOT public.puede_pasar_lista_tutoras(p_clase_id) THEN
    RAISE EXCEPTION 'Solo la tutora designada para esta clase o el Equipo de Gestión pasan la lista de tutoras.'
      USING ERRCODE = '42501';
  END IF;

  IF jsonb_typeof(p_registros) IS DISTINCT FROM 'array' OR jsonb_array_length(p_registros) = 0 THEN
    RAISE EXCEPTION 'La lista de tutoras está vacía.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('asistencia_tutores:' || p_clase_id::text));

  FOR v_fila IN
    SELECT (e->>'tutor_id')::uuid AS tutor_id, (e->>'estado')::public.estado_asistencia AS estado
    FROM jsonb_array_elements(p_registros) AS e
  LOOP
    IF v_fila.tutor_id IS NULL OR v_fila.estado IS NULL THEN
      RAISE EXCEPTION 'Cada registro necesita la tutora y el estado.' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_actual FROM public.asistencia_tutores
    WHERE clase_id = p_clase_id AND tutor_id = v_fila.tutor_id
    FOR UPDATE;

    IF v_actual.id IS NULL THEN
      INSERT INTO public.asistencia_tutores (clase_id, tutor_id, estado, registrado_por, registrado_en, updated_at)
      VALUES (p_clase_id, v_fila.tutor_id, v_fila.estado, auth.uid(), now(), now());
      v_guardados := v_guardados + 1;
    ELSIF v_actual.estado = v_fila.estado THEN
      v_sin_cambios := v_sin_cambios + 1;
    ELSIF v_actual.updated_at > v_momento THEN
      v_posteriores := v_posteriores + 1;
    ELSE
      UPDATE public.asistencia_tutores SET estado = v_fila.estado WHERE id = v_actual.id;
      v_guardados := v_guardados + 1;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'guardados', v_guardados,
    'sin_cambios', v_sin_cambios,
    'conservados_por_edicion_posterior', v_posteriores
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. PERMISOS
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.sesiones_desde_inscripcion(uuid, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.consentimientos_pendientes() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.datos_portal_inscripcion(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.portal_alumna(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.es_tutora_designada(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.puede_pasar_lista_tutoras(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.guardar_asistencia_tutores(uuid, jsonb, timestamptz) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sesiones_desde_inscripcion(uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.consentimientos_pendientes() TO authenticated;
GRANT EXECUTE ON FUNCTION public.portal_alumna(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.es_tutora_designada(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.puede_pasar_lista_tutoras(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.guardar_asistencia_tutores(uuid, jsonb, timestamptz) TO authenticated;
