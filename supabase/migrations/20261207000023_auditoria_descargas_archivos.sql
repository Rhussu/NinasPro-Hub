-- RF-12: registra solicitudes de acceso a archivos antes de pedir una URL
-- firmada a Storage. No genera URLs ni modifica las políticas de Storage.
-- Las columnas de archivo son opcionales para conservar los reportes RF-11.
ALTER TABLE public.auditoria_accesos_descargas
  ADD COLUMN archivo_bucket text,
  ADD COLUMN archivo_ruta text,
  ADD COLUMN archivo_registro_id uuid,
  ADD COLUMN archivo_clase_id uuid;

-- Una llamada por archivo. La identidad y los datos del registro se obtienen
-- en el servidor; el cliente solo indica el bucket y la ruta exacta.
CREATE OR REPLACE FUNCTION public.registrar_descarga_archivo(
  p_bucket text,
  p_ruta text
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_registro uuid;
  v_alumna uuid;
  v_clase uuid;
  v_instancia uuid;
  v_curso uuid;
  v_sede uuid;
  v_sedes uuid[];
  v_periodo text;
  v_permitido boolean := false;
  v_evento uuid;
  v_ruta_valida boolean := coalesce(
    length(p_ruta) BETWEEN 1 AND 1024
    AND public.uuid_de_ruta(p_ruta, 1) IS NOT NULL
    AND strpos(p_ruta, '/') > 0
    AND p_ruta !~ '[?#]',
    false
  );
BEGIN
  IF v_ruta_valida AND p_bucket = 'autorizaciones' THEN
    -- Igual que Storage: Directiva con MFA. Además se exige el respaldo
    -- actualmente vinculado a una autorización, no un objeto huérfano.
    SELECT au.id, au.alumna_id INTO v_registro, v_alumna
    FROM public.autorizaciones_apoderado au
    WHERE au.documento_respaldo_url = p_ruta
      AND au.alumna_id = public.alumna_de_ruta(p_ruta);

    IF v_registro IS NOT NULL THEN
      SELECT array_agg(DISTINCT ic.sede_id) INTO v_sedes
      FROM public.inscripciones i
      JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
      WHERE i.alumna_id = v_alumna;
      -- Un respaldo pertenece a una alumna, no a una inscripción. Si no hay
      -- sede inequívoca, el evento se conserva como nacional (solo Directiva).
      IF cardinality(v_sedes) = 1 THEN
        v_sede := v_sedes[1];
      END IF;
      v_permitido := public.is_directorio();
    END IF;
  ELSIF v_ruta_valida AND p_bucket = 'evidencias' THEN
    SELECT e.id, e.clase_id, ic.id, ic.curso_id, ic.sede_id, ic.periodo_academico
    INTO v_registro, v_clase, v_instancia, v_curso, v_sede, v_periodo
    FROM public.evidencias_fotograficas e
    JOIN public.clases c ON c.id = e.clase_id
    JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
    WHERE e.archivo_url = p_ruta AND e.clase_id = public.uuid_de_ruta(p_ruta, 1);

    -- Reutiliza exactamente la autorización de lectura de Storage.
    v_permitido := v_registro IS NOT NULL AND public.accede_foto_evidencia(p_ruta);
  END IF;

  IF NOT coalesce(v_permitido, false) OR auth.uid() IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM storage.objects o WHERE o.bucket_id = p_bucket AND o.name = p_ruta
     ) THEN
    -- No lanzar una excepción tras insertar: se revertiría el evento.
    -- denegar_acceso fija HTTP 403 y deja persistir el intento.
    PERFORM public.denegar_acceso(
      'registrar_descarga_archivo', v_registro,
      jsonb_build_object(
        'bucket', CASE WHEN p_bucket IN ('autorizaciones', 'evidencias') THEN p_bucket ELSE 'no_admitido' END,
        'ruta', CASE WHEN v_ruta_valida AND p_bucket IN ('autorizaciones', 'evidencias') THEN p_ruta END,
        'sede_id', v_sede, 'clase_id', v_clase, 'alumna_id', v_alumna
      )
    );
    RETURN jsonb_build_object('ok', false, 'code', '42501',
      'message', 'No tienes permiso para abrir este archivo o el archivo no está disponible.');
  END IF;

  INSERT INTO public.auditoria_accesos_descargas (
    usuario_id, tipo_operacion, filtro_sede_id, filtro_curso_id, filtro_instancia_id,
    periodo_filtrado, formato_archivo, cantidad_registros, disociado, alumnas_incluidas,
    archivo_bucket, archivo_ruta, archivo_registro_id, archivo_clase_id
  ) VALUES (
    auth.uid(), 'descarga_archivo', v_sede, v_curso, v_instancia,
    left(v_periodo, 20),
    CASE lower(substring(p_ruta from '\.([a-zA-Z0-9]+)$'))
      WHEN 'pdf' THEN 'PDF' WHEN 'jpg' THEN 'JPG' WHEN 'jpeg' THEN 'JPEG'
      WHEN 'png' THEN 'PNG' ELSE NULL END,
    1, false,
    -- Una foto pertenece a una clase: no se presume quién aparece en ella.
    CASE WHEN v_alumna IS NOT NULL THEN ARRAY[v_alumna] ELSE ARRAY[]::uuid[] END,
    p_bucket, p_ruta, v_registro, v_clase
  ) RETURNING id INTO v_evento;

  RETURN jsonb_build_object('ok', true, 'evento_id', v_evento);
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_descarga_archivo(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_descarga_archivo(text, text) TO authenticated;

-- Se conserva la firma, permisos y filtros de la consulta ya existente.
-- El tipo descarga_archivo distingue archivos de exportaciones y permite
-- consultar el respaldo por RUT sin guardar tokens ni URLs firmadas.
CREATE OR REPLACE FUNCTION public.consultar_auditoria(
  p_desde date DEFAULT NULL,
  p_hasta date DEFAULT NULL,
  p_usuaria text DEFAULT NULL,
  p_tipo text DEFAULT NULL,
  p_rut text DEFAULT NULL,
  p_limite int DEFAULT 500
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
  IF p_tipo IS NOT NULL AND p_tipo NOT IN ('modificacion', 'exportacion', 'descarga_archivo', 'acceso_denegado', 'seguridad') THEN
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
                         'anterior', c.valor_anterior, 'nuevo', c.valor_nuevo, 'ip', c.ip_address) AS detalle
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
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN 'descarga_archivo' ELSE 'exportacion' END::text AS tipo, d.usuario_id AS usuaria_id, NULL::text AS correo,
      d.filtro_sede_id AS sede,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        CASE d.archivo_bucket WHEN 'autorizaciones' THEN 'Solicitó acceso al respaldo de autorización'
             WHEN 'evidencias' THEN 'Solicitó acceso a una foto de evidencia'
             ELSE 'Solicitó acceso a un archivo' END
        || coalesce(' · ' || d.formato_archivo, '')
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
      CASE WHEN d.tipo_operacion = 'descarga_archivo' AND d.archivo_bucket = 'autorizaciones'
           THEN d.alumnas_incluidas[1] ELSE v_alumna END AS alumna,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        jsonb_build_object('bucket', d.archivo_bucket, 'archivo_id', d.archivo_registro_id,
          'clase_id', d.archivo_clase_id, 'instancia_id', d.filtro_instancia_id,
          'formato', d.formato_archivo,
          'ruta', CASE WHEN v_directiva OR d.archivo_bucket = 'evidencias' THEN d.archivo_ruta END)
      ELSE jsonb_build_object('tipo_reporte', d.tipo_reporte, 'formato', d.formato_archivo, 'filas', d.cantidad_registros,
                         'disociado', d.disociado, 'instancia_id', d.filtro_instancia_id) END AS detalle
    FROM public.auditoria_accesos_descargas d
    LEFT JOIN public.cursos cu ON cu.id = d.filtro_curso_id
    WHERE (p_tipo IS NULL
           OR (p_tipo = 'exportacion' AND d.tipo_operacion <> 'descarga_archivo')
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
          ELSE coalesce(s.detalle ->> 'recurso', 'recurso protegido') END
      END AS descripcion,
      CASE WHEN s.detalle ->> 'recurso' = 'portal_alumna' THEN (s.detalle ->> 'id')::uuid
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
  ORDER BY e.fecha_hora DESC
  LIMIT greatest(1, least(coalesce(p_limite, 500), 2000));
END;
$$;
