-- Migration: 20261208000026_auditoria_consulta_fichas.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Auditoría de las consultas de fichas de alumnas (RF-12).
--
-- Hasta ahora la bitácora registraba las modificaciones, las exportaciones y
-- los accesos denegados, pero no quién abría la ficha de una alumna. Cada
-- apertura queda ahora en auditoria_accesos_descargas (inmutable desde la
-- migración 20) con tipo_operacion 'access_view' y la alumna en
-- alumnas_incluidas, así que la búsqueda por RUT de la bitácora (ARCO) la
-- encuentra.
--
--   - registrar_consulta_ficha: la app la llama al abrir la ficha. Si quien
--     consulta no puede ver a la alumna, responde 403 y registra el intento.
--     No repite el registro si la misma usuaria abrió la misma ficha en los
--     últimos 5 minutos (recargas del diálogo).
--   - consultar_auditoria: nuevo tipo 'consulta', sobre la última versión
--     (20261207000025_justificativos_adjuntos.sql, misma firma).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. REGISTRO DE LA CONSULTA
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registrar_consulta_ficha(p_alumna_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_usuaria uuid := auth.uid();
  v_sede uuid;
BEGIN
  -- La alumna que mira sus propios datos no es un acceso de terceros
  IF p_alumna_id IS NOT NULL AND p_alumna_id = public.alumna_actual_id() THEN
    RETURN jsonb_build_object('registrada', false);
  END IF;

  -- alumna_visible da NULL (no false) a quien no es alumna: en RLS cuenta como
  -- false, pero aquí hay que forzarlo
  IF v_usuaria IS NULL OR p_alumna_id IS NULL OR NOT coalesce(public.alumna_visible(p_alumna_id), false) THEN
    PERFORM public.denegar_acceso('ficha_alumna', p_alumna_id);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'No tienes permiso para ver la ficha de esta alumna. El intento quedó registrado.'
    );
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.auditoria_accesos_descargas d
    WHERE d.usuario_id = v_usuaria
      AND d.tipo_operacion = 'access_view'
      AND d.alumnas_incluidas = ARRAY[p_alumna_id]
      AND d.fecha_hora > timezone('utc'::text, now()) - interval '5 minutes'
  ) THEN
    RETURN jsonb_build_object('registrada', false);
  END IF;

  -- Sede de la inscripción más reciente, la misma que usa la bitácora para las modificaciones
  SELECT ic.sede_id INTO v_sede
  FROM public.inscripciones i
  JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
  WHERE i.alumna_id = p_alumna_id
  ORDER BY i.created_at DESC
  LIMIT 1;

  INSERT INTO public.auditoria_accesos_descargas
    (usuario_id, tipo_operacion, filtro_sede_id, cantidad_registros, alumnas_incluidas)
  VALUES (v_usuaria, 'access_view', v_sede, 1, ARRAY[p_alumna_id]);

  RETURN jsonb_build_object('registrada', true);
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. BITÁCORA: TIPO 'consulta'
-- -----------------------------------------------------------------------------
-- Igual que en 20261207000025 (paginada, con el acceso a archivos y a los adjuntos de justificativos), más:
--   - p_tipo 'consulta': aperturas de fichas (access_view) con su alumna.
--   - Acceso denegado a 'ficha_alumna' con su etiqueta y su alumna.
CREATE OR REPLACE FUNCTION public.consultar_auditoria(
  p_desde date DEFAULT NULL,
  p_hasta date DEFAULT NULL,
  p_usuaria text DEFAULT NULL,
  p_tipo text DEFAULT NULL,
  p_rut text DEFAULT NULL,
  p_limite int DEFAULT 500,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  id uuid,
  fecha_hora timestamptz,
  tipo text,
  usuaria_nombre text,
  usuaria_correo text,
  sede_id uuid,
  sede_nombre text,
  descripcion text,
  alumna_rut text,
  alumna_nombre text,
  detalle jsonb
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_directiva boolean := public.is_directorio();
  v_alumna uuid;
  v_usuaria text := nullif(btrim(coalesce(p_usuaria, '')), '');
BEGIN
  IF NOT public.es_administracion() THEN
    PERFORM public.denegar_acceso('consultar_auditoria', NULL);
    RETURN;
  END IF;
  IF p_tipo IS NOT NULL AND p_tipo NOT IN ('modificacion', 'exportacion', 'descarga_archivo', 'consulta', 'acceso_denegado', 'seguridad') THEN
    RAISE EXCEPTION 'Tipo de acción desconocido.' USING ERRCODE = '22023';
  END IF;

  IF nullif(btrim(coalesce(p_rut, '')), '') IS NOT NULL THEN
    SELECT a.id INTO v_alumna FROM public.alumnas a
    WHERE public.normalizar_rut(a.rut) = public.normalizar_rut(p_rut);
    -- RUT sin ficha: no hay eventos de esa alumna
    IF v_alumna IS NULL THEN
      RETURN;
    END IF;
  END IF;

  RETURN QUERY
  WITH cambios AS (
    SELECT
      c.id, c.fecha_hora, 'modificacion'::text AS tipo, c.ejecutado_por AS usuaria_id, NULL::text AS correo,
      coalesce(
        public.sede_clase((coalesce(c.valor_nuevo, c.valor_anterior) ->> 'clase_id')::uuid),
        public.sede_inscripcion((coalesce(c.valor_nuevo, c.valor_anterior) ->> 'inscripcion_id')::uuid),
        public.sede_instancia((coalesce(c.valor_nuevo, c.valor_anterior) ->> 'instancia_curso_id')::uuid),
        (coalesce(c.valor_nuevo, c.valor_anterior) ->> 'sede_id')::uuid,
        (SELECT ic.sede_id FROM public.inscripciones i JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
          WHERE i.alumna_id = al.alumna ORDER BY i.created_at DESC LIMIT 1)
      ) AS sede,
      public.etiqueta_tabla_auditada(c.tabla_afectada) || ': '
        || CASE c.accion WHEN 'insert' THEN 'registro creado' WHEN 'delete' THEN 'registro eliminado'
           ELSE coalesce(public.campos_cambiados(c.valor_anterior, c.valor_nuevo), 'registro modificado') END
        AS descripcion,
      al.alumna,
      jsonb_build_object('tabla', c.tabla_afectada, 'accion', c.accion, 'registro_id', c.registro_id,
                         'anterior', CASE WHEN c.tabla_afectada = 'justificativos_inasistencia'
                           THEN c.valor_anterior - 'archivo_adjunto_url' ELSE c.valor_anterior END,
                         'nuevo', CASE WHEN c.tabla_afectada = 'justificativos_inasistencia'
                           THEN c.valor_nuevo - 'archivo_adjunto_url' ELSE c.valor_nuevo END,
                         'ip', c.ip_address) AS detalle
    FROM public.auditoria_cambios_datos c
    LEFT JOIN LATERAL (
      SELECT coalesce(
        (SELECT i.alumna_id FROM public.inscripciones i
          WHERE i.id = (coalesce(c.valor_nuevo, c.valor_anterior) ->> 'inscripcion_id')::uuid),
        (coalesce(c.valor_nuevo, c.valor_anterior) ->> 'alumna_id')::uuid,
        CASE WHEN c.tabla_afectada = 'alumnas' THEN c.registro_id END,
        CASE WHEN c.tabla_afectada = 'apoderados' THEN
          (SELECT a.id FROM public.alumnas a WHERE a.apoderado_id = c.registro_id ORDER BY a.created_at LIMIT 1) END,
        CASE WHEN c.tabla_afectada = 'autorizaciones_imagen_canales' THEN
          (SELECT au.alumna_id FROM public.autorizaciones_apoderado au
            WHERE au.id = (coalesce(c.valor_nuevo, c.valor_anterior) ->> 'autorizacion_id')::uuid) END
      ) AS alumna
    ) al ON true
    WHERE (p_tipo IS NULL OR p_tipo = 'modificacion')
      AND (v_alumna IS NULL OR al.alumna = v_alumna)
      AND (p_desde IS NULL OR (c.fecha_hora AT TIME ZONE 'America/Santiago')::date >= p_desde)
      AND (p_hasta IS NULL OR (c.fecha_hora AT TIME ZONE 'America/Santiago')::date <= p_hasta)
  ),
  descargas AS (
    SELECT
      d.id, d.fecha_hora,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN 'descarga_archivo'
           WHEN d.tipo_operacion = 'access_view' THEN 'consulta' ELSE 'exportacion' END::text AS tipo, d.usuario_id AS usuaria_id, NULL::text AS correo,
      d.filtro_sede_id AS sede,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        CASE d.archivo_bucket WHEN 'autorizaciones' THEN 'Solicitó acceso al respaldo de autorización'
             WHEN 'evidencias' THEN 'Solicitó acceso a una foto de evidencia'
             WHEN 'justificativos' THEN 'Solicitó acceso a un respaldo de justificativo'
             ELSE 'Solicitó acceso a un archivo' END
        || coalesce(' · ' || d.formato_archivo, '')
      WHEN d.tipo_operacion = 'access_view' THEN 'Abrió la ficha de la alumna'
      ELSE format('Exportó %s en %s: %s filas%s%s%s',
        CASE d.tipo_reporte WHEN 'asistencia' THEN 'asistencia' WHEN 'nomina' THEN 'la nómina de alumnas'
             WHEN 'participacion' THEN 'participación y ejercicios' ELSE coalesce(d.tipo_reporte, d.tipo_operacion) END,
        coalesce(d.formato_archivo, '—'),
        d.cantidad_registros,
        CASE WHEN d.disociado THEN ', disociado' ELSE '' END,
        CASE WHEN cu.codigo IS NOT NULL THEN ' · curso ' || cu.codigo ELSE '' END,
        CASE WHEN d.fecha_desde IS NOT NULL OR d.fecha_hasta IS NOT NULL
             THEN ' · ' || coalesce(public.fecha_texto(d.fecha_desde), '…') || ' a ' || coalesce(public.fecha_texto(d.fecha_hasta), '…')
             ELSE '' END) END AS descripcion,
      CASE WHEN (d.tipo_operacion = 'descarga_archivo' AND d.archivo_bucket IN ('autorizaciones', 'justificativos'))
                OR d.tipo_operacion = 'access_view'
           THEN d.alumnas_incluidas[1] ELSE v_alumna END AS alumna,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        jsonb_build_object('bucket', d.archivo_bucket, 'archivo_id', d.archivo_registro_id,
          'clase_id', d.archivo_clase_id, 'instancia_id', d.filtro_instancia_id,
          'formato', d.formato_archivo,
          'ruta', CASE WHEN d.archivo_bucket <> 'justificativos' AND (v_directiva OR d.archivo_bucket = 'evidencias') THEN d.archivo_ruta END)
      WHEN d.tipo_operacion = 'access_view' THEN '{}'::jsonb
      ELSE jsonb_build_object('tipo_reporte', d.tipo_reporte, 'formato', d.formato_archivo, 'filas', d.cantidad_registros,
                         'disociado', d.disociado, 'instancia_id', d.filtro_instancia_id) END AS detalle
    FROM public.auditoria_accesos_descargas d
    LEFT JOIN public.cursos cu ON cu.id = d.filtro_curso_id
    WHERE (p_tipo IS NULL
           OR (p_tipo = 'exportacion' AND d.tipo_operacion NOT IN ('descarga_archivo', 'access_view'))
           OR (p_tipo = 'consulta' AND d.tipo_operacion = 'access_view')
           OR (p_tipo = 'descarga_archivo' AND d.tipo_operacion = 'descarga_archivo'))
      AND (v_alumna IS NULL OR v_alumna = ANY (d.alumnas_incluidas))
      AND (p_desde IS NULL OR (d.fecha_hora AT TIME ZONE 'America/Santiago')::date >= p_desde)
      AND (p_hasta IS NULL OR (d.fecha_hora AT TIME ZONE 'America/Santiago')::date <= p_hasta)
  ),
  seguridad AS (
    SELECT
      s.id, s.fecha_hora,
      CASE WHEN s.evento = 'acceso_denegado' THEN 'acceso_denegado' ELSE 'seguridad' END AS tipo,
      s.usuario_id AS usuaria_id, s.correo::text AS correo,
      CASE WHEN s.detalle ->> 'recurso' IN ('lista_asistencia_clase', 'lista_asistencia_tutores', 'roles_clase')
           THEN public.sede_clase((s.detalle ->> 'id')::uuid)
           WHEN s.detalle ->> 'recurso' = 'exportar_reporte' THEN (s.detalle ->> 'id')::uuid
           ELSE (s.detalle ->> 'sede_id')::uuid END AS sede,
      CASE s.evento
        WHEN 'registro_rechazado' THEN 'Registro rechazado: el correo no estaba autorizado'
        WHEN 'cuenta_bloqueada' THEN 'Cuenta bloqueada tras 3 intentos fallidos'
        WHEN 'autorizacion_denegada' THEN 'Intento de autorizar un acceso sin permiso'
        ELSE 'Acceso denegado: ' || CASE s.detalle ->> 'recurso'
          WHEN 'portal_alumna' THEN 'portal de otra alumna'
          WHEN 'lista_asistencia_clase' THEN 'pase de lista de otra sede'
          WHEN 'lista_asistencia_tutores' THEN 'asistencia de tutoras de otra sede'
          WHEN 'roles_clase' THEN 'roles de una clase de otra sede'
          WHEN 'exportar_reporte' THEN 'exportación fuera de su alcance'
          WHEN 'consultar_auditoria' THEN 'bitácora de auditoría'
          WHEN 'registrar_descarga_archivo' THEN 'archivo protegido'
          WHEN 'ficha_alumna' THEN 'ficha de una alumna fuera de su alcance'
          ELSE coalesce(s.detalle ->> 'recurso', 'recurso protegido') END
      END AS descripcion,
      CASE WHEN s.detalle ->> 'recurso' IN ('portal_alumna', 'ficha_alumna') THEN (s.detalle ->> 'id')::uuid
           WHEN s.detalle ->> 'recurso' = 'registrar_descarga_archivo'
             THEN public.uuid_de_ruta(s.detalle ->> 'alumna_id', 1) END AS alumna,
      CASE WHEN NOT v_directiva AND s.detalle ->> 'recurso' = 'registrar_descarga_archivo'
             AND s.detalle ->> 'bucket' = 'autorizaciones' THEN s.detalle - 'ruta'
           ELSE s.detalle END AS detalle
    FROM public.auditoria_seguridad s
    WHERE (p_tipo IS NULL OR p_tipo IN ('seguridad', 'acceso_denegado'))
      AND (p_tipo IS NULL OR (p_tipo = 'acceso_denegado') = (s.evento = 'acceso_denegado'))
      AND (p_desde IS NULL OR (s.fecha_hora AT TIME ZONE 'America/Santiago')::date >= p_desde)
      AND (p_hasta IS NULL OR (s.fecha_hora AT TIME ZONE 'America/Santiago')::date <= p_hasta)
  ),
  eventos AS (
    SELECT * FROM cambios
    UNION ALL
    SELECT * FROM descargas
    UNION ALL
    SELECT * FROM seguridad WHERE v_alumna IS NULL OR seguridad.alumna = v_alumna
  )
  SELECT
    e.id,
    e.fecha_hora,
    e.tipo,
    coalesce(nullif(btrim(concat_ws(' ', p.nombres, p.apellidos)), ''),
             CASE WHEN e.usuaria_id IS NULL AND e.correo IS NULL THEN 'Sistema' END, e.correo),
    coalesce(p.correo::text, e.correo),
    e.sede,
    sd.nombre::text,
    e.descripcion,
    public.formatear_rut(a.rut),
    nullif(btrim(concat_ws(' ', a.nombres, a.apellidos)), ''),
    e.detalle
  FROM eventos e
  LEFT JOIN public.perfiles p ON p.id = e.usuaria_id
  LEFT JOIN public.sedes sd ON sd.id = e.sede
  LEFT JOIN public.alumnas a ON a.id = e.alumna
  WHERE (v_directiva OR (e.sede IS NOT NULL AND public.gestiona_sede(e.sede)))
    AND (v_usuaria IS NULL
         OR concat_ws(' ', p.nombres, p.apellidos) ILIKE '%' || v_usuaria || '%'
         OR coalesce(p.correo::text, e.correo) ILIKE '%' || v_usuaria || '%')
  ORDER BY e.fecha_hora DESC, e.id DESC, e.tipo DESC
  LIMIT greatest(1, least(coalesce(p_limite, 500), 2000))
  OFFSET greatest(0, coalesce(p_offset, 0));
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. PERMISOS
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.registrar_consulta_ficha(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_consulta_ficha(uuid) TO authenticated;
