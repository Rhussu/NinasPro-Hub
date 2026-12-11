-- RF-11 (US-21/US-22): Gestión exporta asistencia, participación y nómina
-- de una sede asignada, con ambos modos y trazabilidad existente.
-- CREATE OR REPLACE conserva la firma y los permisos de la RPC.
-- La vista administrativa public.nomina_alumnas no cambia.

CREATE OR REPLACE FUNCTION public.exportar_reporte(
  p_tipo text,
  p_sede_id uuid DEFAULT NULL,
  p_instancia_id uuid DEFAULT NULL,
  p_desde date DEFAULT NULL,
  p_hasta date DEFAULT NULL,
  p_disociado boolean DEFAULT false,
  p_formato text DEFAULT 'CSV',
  p_vista_previa boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_sede uuid := p_sede_id;
  v_formato text := upper(coalesce(p_formato, 'CSV'));
  v_disociado boolean := coalesce(p_disociado, false);
  v_vista_previa boolean := coalesce(p_vista_previa, false);
  v_sedes uuid[];
  v_encabezados jsonb;
  v_filas jsonb;
  v_total int;
  v_alumnas uuid[];
  -- Posición de la columna RUT (le siguen nombres y apellidos)
  v_pos_rut int := CASE WHEN p_tipo = 'nomina' THEN 4 ELSE 6 END;
BEGIN
  IF NOT public.es_administracion() THEN
    PERFORM public.denegar_acceso('exportar_reporte', p_sede_id, jsonb_build_object('tipo', p_tipo));
    RETURN jsonb_build_object('code', '42501', 'message', 'No tienes permiso para exportar. El intento quedó registrado.');
  END IF;
  IF p_tipo IS NULL OR p_tipo NOT IN ('asistencia', 'nomina', 'participacion') THEN
    RAISE EXCEPTION 'Elige el tipo de reporte.' USING ERRCODE = '22023';
  END IF;
  IF v_formato NOT IN ('CSV', 'XLSX') THEN
    RAISE EXCEPTION 'El formato debe ser CSV o XLSX.' USING ERRCODE = '22023';
  END IF;
  IF p_desde IS NOT NULL AND p_hasta IS NOT NULL AND p_hasta < p_desde THEN
    RAISE EXCEPTION 'La fecha de término no puede ser anterior a la de inicio.' USING ERRCODE = '22023';
  END IF;

  -- Rechazar una sede ajena incluso si se envía un curso inconsistente.
  IF p_sede_id IS NOT NULL AND NOT public.gestiona_sede(p_sede_id) THEN
    PERFORM public.denegar_acceso('exportar_reporte', p_sede_id, jsonb_build_object('tipo', p_tipo));
    RETURN jsonb_build_object('code', '42501', 'message', 'Solo puedes exportar datos de tu sede. El intento quedó registrado.');
  END IF;

  IF p_instancia_id IS NOT NULL THEN
    SELECT ic.sede_id INTO v_sede FROM public.instancias_curso ic WHERE ic.id = p_instancia_id;
    IF v_sede IS NULL THEN
      RAISE EXCEPTION 'El curso no existe.' USING ERRCODE = '22023';
    END IF;
    IF NOT public.gestiona_sede(v_sede) THEN
      PERFORM public.denegar_acceso('exportar_reporte', v_sede, jsonb_build_object('tipo', p_tipo, 'instancia_id', p_instancia_id));
      RETURN jsonb_build_object('code', '42501', 'message', 'Solo puedes exportar datos de tu sede. El intento quedó registrado.');
    END IF;
    IF p_sede_id IS NOT NULL AND p_sede_id <> v_sede THEN
      RAISE EXCEPTION 'El curso no pertenece a la sede elegida.' USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Gestión exporta una sede concreta por solicitud, para aislar y auditar sus datos.
  -- Si tiene una sola, se infiere; con varias, debe elegir una.
  IF v_sede IS NULL AND NOT public.is_directorio() THEN
    SELECT coalesce(array_agg(x), ARRAY[]::uuid[]) INTO v_sedes FROM public.sedes_usuario() AS x;
    IF cardinality(v_sedes) = 0 THEN
      PERFORM public.denegar_acceso('exportar_reporte', NULL, jsonb_build_object('tipo', p_tipo));
      RETURN jsonb_build_object('code', '42501', 'message', 'No tienes una sede asignada.');
    ELSIF cardinality(v_sedes) = 1 THEN
      v_sede := v_sedes[1];
    ELSE
      RAISE EXCEPTION 'Elige una de tus sedes para exportar.' USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Fuera de su sede: se registra el intento (US-21 E3)
  IF v_sede IS NOT NULL AND NOT public.gestiona_sede(v_sede) THEN
    PERFORM public.denegar_acceso('exportar_reporte', v_sede, jsonb_build_object('tipo', p_tipo));
    RETURN jsonb_build_object('code', '42501', 'message', 'Solo puedes exportar datos de tu sede. El intento quedó registrado.');
  END IF;

  IF to_regclass('pg_temp._reporte') IS NULL THEN
    CREATE TEMP TABLE _reporte (orden bigint, alumna_id uuid, fila jsonb) ON COMMIT DROP;
  ELSE
    TRUNCATE _reporte;
  END IF;

  IF p_tipo = 'asistencia' THEN
    v_encabezados := CASE WHEN v_disociado
      THEN '["Sede", "Curso", "Período", "Clase", "Fecha", "Alumna", "Estado"]'::jsonb
      ELSE '["Sede", "Curso", "Período", "Clase", "Fecha", "RUT", "Nombres", "Apellidos", "Estado"]'::jsonb END;
    INSERT INTO _reporte
    SELECT
      row_number() OVER (ORDER BY s.nombre, cu.codigo, ic.periodo_academico, c.fecha, c.numero_sesion, a.apellidos, a.nombres),
      a.id,
      jsonb_build_array(s.nombre, cu.codigo, concat_ws(' · ', ic.periodo_academico, CASE WHEN ic.seccion > 1 THEN 'Sección ' || ic.seccion END), c.numero_sesion::text,
                        public.fecha_texto(c.fecha), public.formatear_rut(a.rut), a.nombres, a.apellidos,
                        CASE aa.estado WHEN 'presente' THEN 'Presente' WHEN 'ausente' THEN 'Ausente'
                                       WHEN 'justificada' THEN 'Justificada' ELSE 'Sin registro' END)
    FROM public.clases c
    JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
    JOIN public.cursos cu ON cu.id = ic.curso_id
    JOIN public.sedes s ON s.id = ic.sede_id
    JOIN public.inscripciones i ON i.instancia_curso_id = ic.id
    JOIN public.alumnas a ON a.id = i.alumna_id
    LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = c.id AND aa.inscripcion_id = i.id
    WHERE c.estado = 'realizada'
      AND public.gestiona_sede(ic.sede_id)
      AND (v_sede IS NULL OR ic.sede_id = v_sede)
      AND (p_instancia_id IS NULL OR ic.id = p_instancia_id)
      AND (p_desde IS NULL OR c.fecha >= p_desde)
      AND (p_hasta IS NULL OR c.fecha <= p_hasta)
      AND (aa.id IS NOT NULL OR (i.estado = 'activa' AND i.fecha_inscripcion <= c.fecha));

  ELSIF p_tipo = 'nomina' THEN
    v_encabezados := CASE WHEN v_disociado
      THEN '["Sede", "Curso", "Período", "Alumna", "Estado", "Fecha de inscripción", "Fecha de retiro", "Tratamiento de datos", "Autoriza fotos", "Clases asistidas", "Clases realizadas"]'::jsonb
      ELSE '["Sede", "Curso", "Período", "RUT", "Nombres", "Apellidos", "Estado", "Fecha de inscripción", "Fecha de retiro", "Tratamiento de datos", "Autoriza fotos", "Clases asistidas", "Clases realizadas"]'::jsonb END;
    INSERT INTO _reporte
    SELECT
      row_number() OVER (ORDER BY n.sede_nombre, n.curso_codigo, n.periodo_academico, n.apellidos, n.nombres),
      n.alumna_id,
      jsonb_build_array(n.sede_nombre, n.curso_codigo, concat_ws(' · ', n.periodo_academico, CASE WHEN n.seccion > 1 THEN 'Sección ' || n.seccion END),
                        public.formatear_rut(n.rut), n.nombres, n.apellidos, initcap(n.estado::text),
                        public.fecha_texto(n.fecha_inscripcion), coalesce(public.fecha_texto(n.fecha_retiro), ''),
                        initcap(replace(n.tratamiento_datos::text, '_', ' ')),
                        CASE WHEN n.autoriza_fotos THEN 'Sí' ELSE 'No' END,
                        n.clases_asistidas::text, n.clases_computables::text)
    -- Proyección exclusiva de esta RPC. No se amplía la vista administrativa
    -- nomina_alumnas ni los permisos de gestión sobre fichas/autorizaciones.
    FROM (
      SELECT
        i.alumna_id, a.rut, a.nombres, a.apellidos, i.instancia_curso_id,
        ic.sede_id, sd.nombre AS sede_nombre, cu.codigo AS curso_codigo,
        ic.periodo_academico, ic.seccion, i.estado, i.fecha_inscripcion, i.fecha_retiro,
        coalesce(au.autoriza_tratamiento_datos, 'pendiente') AS tratamiento_datos,
        coalesce(au.autoriza_tratamiento_datos = 'otorgada'
                 AND au.autoriza_uso_imagen_general = 'otorgada', false) AS autoriza_fotos,
        asis.clases_asistidas, asis.clases_computables
      FROM public.inscripciones i
      JOIN public.alumnas a ON a.id = i.alumna_id
      JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
      JOIN public.sedes sd ON sd.id = ic.sede_id
      JOIN public.cursos cu ON cu.id = ic.curso_id
      LEFT JOIN public.autorizaciones_apoderado au ON au.alumna_id = i.alumna_id
      LEFT JOIN LATERAL (
        -- Misma regla que nomina_alumnas (migración 21): solo presentes.
        SELECT count(*)::int AS clases_computables,
               count(*) FILTER (WHERE aa.estado = 'presente')::int AS clases_asistidas
        FROM public.clases cl
        LEFT JOIN public.asistencia_alumnas aa ON aa.clase_id = cl.id AND aa.inscripcion_id = i.id
        WHERE cl.instancia_curso_id = i.instancia_curso_id AND cl.estado = 'realizada'
      ) asis ON true
      WHERE public.gestiona_sede(ic.sede_id)
        AND (v_sede IS NULL OR ic.sede_id = v_sede)
        AND (p_instancia_id IS NULL OR ic.id = p_instancia_id)
        AND (p_desde IS NULL OR ic.fecha_termino >= p_desde)
        AND (p_hasta IS NULL OR ic.fecha_inicio <= p_hasta)
    ) n;

  ELSE
    v_encabezados := CASE WHEN v_disociado
      THEN '["Sede", "Curso", "Período", "Clase", "Fecha", "Alumna", "Ejercicios", "Participó activamente", "Podio Kahoot"]'::jsonb
      ELSE '["Sede", "Curso", "Período", "Clase", "Fecha", "RUT", "Nombres", "Apellidos", "Ejercicios", "Participó activamente", "Podio Kahoot"]'::jsonb END;
    INSERT INTO _reporte
    SELECT
      row_number() OVER (ORDER BY s.nombre, cu.codigo, ic.periodo_academico, c.fecha, c.numero_sesion, a.apellidos, a.nombres),
      a.id,
      jsonb_build_array(s.nombre, cu.codigo, concat_ws(' · ', ic.periodo_academico, CASE WHEN ic.seccion > 1 THEN 'Sección ' || ic.seccion END), c.numero_sesion::text,
                        public.fecha_texto(c.fecha), public.formatear_rut(a.rut), a.nombres, a.apellidos,
                        pc.ejercicios_completados::text,
                        CASE WHEN pc.participo_activa THEN 'Sí' ELSE 'No' END,
                        coalesce(pc.podio_kahoot::text || '°', ''))
    FROM public.participacion_clase pc
    JOIN public.clases c ON c.id = pc.clase_id
    JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
    JOIN public.cursos cu ON cu.id = ic.curso_id
    JOIN public.sedes s ON s.id = ic.sede_id
    JOIN public.inscripciones i ON i.id = pc.inscripcion_id
    JOIN public.alumnas a ON a.id = i.alumna_id
    WHERE public.gestiona_sede(ic.sede_id)
      AND (v_sede IS NULL OR ic.sede_id = v_sede)
      AND (p_instancia_id IS NULL OR ic.id = p_instancia_id)
      AND (p_desde IS NULL OR c.fecha >= p_desde)
      AND (p_hasta IS NULL OR c.fecha <= p_hasta);
  END IF;

  -- Disociado: las columnas RUT, nombres y apellidos pasan a un código por
  -- alumna, el mismo en todo el archivo
  IF v_disociado THEN
    UPDATE _reporte r
    SET fila = (
      SELECT jsonb_agg(x.valor ORDER BY x.pos)
      FROM (
        SELECT e.valor, e.pos FROM jsonb_array_elements(r.fila) WITH ORDINALITY AS e(valor, pos)
        WHERE e.pos NOT BETWEEN v_pos_rut AND v_pos_rut + 2
        UNION ALL
        SELECT to_jsonb('ALUMNA-' || lpad(d.codigo::text, greatest(3, length(d.codigo::text)), '0')), v_pos_rut
      ) x
    )
    FROM (SELECT alumna_id, dense_rank() OVER (ORDER BY min(orden)) AS codigo FROM _reporte GROUP BY alumna_id) d
    WHERE d.alumna_id = r.alumna_id;
  END IF;

  SELECT count(*)::int,
         coalesce(jsonb_agg(fila ORDER BY orden) FILTER (WHERE NOT v_vista_previa OR orden <= 10), '[]'::jsonb),
         coalesce(array_agg(DISTINCT alumna_id) FILTER (WHERE NOT v_disociado), '{}')
  INTO v_total, v_filas, v_alumnas
  FROM _reporte;

  IF NOT v_vista_previa THEN
    INSERT INTO public.auditoria_accesos_descargas (
      usuario_id, tipo_operacion, tipo_reporte, filtro_sede_id, filtro_curso_id, filtro_instancia_id,
      periodo_filtrado, fecha_desde, fecha_hasta, formato_archivo, cantidad_registros, disociado, alumnas_incluidas
    )
    SELECT auth.uid(), 'exportacion', p_tipo, v_sede, ic.curso_id, p_instancia_id,
           left(ic.periodo_academico, 20), p_desde, p_hasta, v_formato, v_total, v_disociado, v_alumnas
    FROM (SELECT 1) uno
    LEFT JOIN public.instancias_curso ic ON ic.id = p_instancia_id;
  END IF;

  RETURN jsonb_build_object('encabezados', v_encabezados, 'filas', v_filas, 'total', v_total);
END;
$$;
