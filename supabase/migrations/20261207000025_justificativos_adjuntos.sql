-- RF-8: respaldos opcionales de justificativos, con permisos por inscripción y sede.
-- Se conserva el vínculo clase/inscripción (incluidas clases futuras), no se
-- guarda una URL firmada ni el nombre original del archivo.
-- Directiva conserva sus funciones previas sobre justificativos de texto;
-- el archivo queda reservado a la alumna titular y Gestión de la sede.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('justificativos', 'justificativos', false, 5242880,
        ARRAY['application/pdf', 'image/jpeg', 'image/png'])
ON CONFLICT (id) DO UPDATE SET
  public = false, file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

COMMENT ON COLUMN public.justificativos_inasistencia.archivo_adjunto_url IS
  'Ruta privada en Storage; nunca una URL firmada. Opcional. No incluye nombre original.';
COMMENT ON TABLE public.justificativos_inasistencia IS
  'Justificativos por clase e inscripción. Sin diagnóstico; explicación breve y respaldo opcional privado.';

CREATE UNIQUE INDEX justificativos_adjunto_unico
  ON public.justificativos_inasistencia (archivo_adjunto_url)
  WHERE archivo_adjunto_url IS NOT NULL;

-- Forma exacta: <clase uuid>/<inscripcion uuid>/<32 hex>.<pdf|jpg|jpeg|png>.
-- Una ruta arbitraria, de otra alumna o de otra clase no se puede vincular.
CREATE OR REPLACE FUNCTION public.ruta_adjunto_justificativo_valida(p_ruta text)
RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT coalesce(p_ruta ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{32}[.](pdf|jpg|jpeg|png)$', false);
$$;

CREATE OR REPLACE FUNCTION public.puede_subir_adjunto_justificativo(p_ruta text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.ruta_adjunto_justificativo_valida(p_ruta) AND EXISTS (
    SELECT 1 FROM public.clases c
    JOIN public.inscripciones i ON i.instancia_curso_id = c.instancia_curso_id
    WHERE c.id = public.uuid_de_ruta(p_ruta, 1)
      AND i.id = public.uuid_de_ruta(p_ruta, 2)
      AND i.estado = 'activa' AND c.estado <> 'suspendida'
      AND (public.inscripcion_propia(i.id)
        OR (public.es_equipo_gestion() AND public.gestiona_sede(public.sede_clase(c.id))))
      AND NOT EXISTS (
        SELECT 1 FROM public.justificativos_inasistencia j
        WHERE j.clase_id = c.id AND j.inscripcion_id = i.id AND j.estado IN ('pendiente', 'aceptado')
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.asistencia_alumnas aa
        WHERE aa.clase_id = c.id AND aa.inscripcion_id = i.id AND aa.estado IN ('presente', 'justificada')
      )
  );
$$;

CREATE OR REPLACE FUNCTION public.puede_leer_adjunto_justificativo(p_ruta text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.ruta_adjunto_justificativo_valida(p_ruta) AND EXISTS (
    SELECT 1 FROM public.justificativos_inasistencia j
    WHERE j.archivo_adjunto_url = p_ruta
      AND j.clase_id = public.uuid_de_ruta(p_ruta, 1)
      AND j.inscripcion_id = public.uuid_de_ruta(p_ruta, 2)
      AND (public.inscripcion_propia(j.inscripcion_id)
        OR (public.es_equipo_gestion() AND public.gestiona_sede(public.sede_clase(j.clase_id))))
  );
$$;

CREATE OR REPLACE FUNCTION public.adjunto_justificativo_sin_vinculo(p_ruta text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM public.justificativos_inasistencia j WHERE j.archivo_adjunto_url = p_ruta
  );
$$;

REVOKE ALL ON FUNCTION public.ruta_adjunto_justificativo_valida(text),
  public.puede_subir_adjunto_justificativo(text), public.puede_leer_adjunto_justificativo(text),
  public.adjunto_justificativo_sin_vinculo(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ruta_adjunto_justificativo_valida(text),
  public.puede_subir_adjunto_justificativo(text), public.puede_leer_adjunto_justificativo(text),
  public.adjunto_justificativo_sin_vinculo(text) TO authenticated;

CREATE POLICY justificativos_archivo_insert ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'justificativos' AND owner_id = auth.uid()::text
    AND public.puede_subir_adjunto_justificativo(name));
CREATE POLICY justificativos_archivo_select ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'justificativos' AND public.puede_leer_adjunto_justificativo(name));
-- Solo limpieza de objetos no vinculados por su autor. Nunca se reemplaza ni
-- borra un respaldo vinculado desde el cliente. Storage puede exigir SELECT
-- para eliminar: los huérfanos restantes deberá retirarlos un administrador.
CREATE POLICY justificativos_archivo_delete ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'justificativos' AND owner_id = auth.uid()::text
    AND public.adjunto_justificativo_sin_vinculo(name));

-- Validación en servidor, no confiar en la extensión ni en el peso declarado
-- por Flutter. Storage también aplica el límite y tipos MIME del bucket.
CREATE OR REPLACE FUNCTION public.validar_adjunto_justificativo(
  p_clase uuid, p_inscripcion uuid, p_ruta text
)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_metadata jsonb;
  v_mime text;
BEGIN
  IF p_ruta IS NULL THEN RETURN NULL; END IF;
  IF NOT public.puede_subir_adjunto_justificativo(p_ruta)
     OR public.uuid_de_ruta(p_ruta, 1) IS DISTINCT FROM p_clase
     OR public.uuid_de_ruta(p_ruta, 2) IS DISTINCT FROM p_inscripcion THEN
    RAISE EXCEPTION 'El respaldo no corresponde a esta clase e inscripción o no tienes permiso.' USING ERRCODE = '42501';
  END IF;
  SELECT o.metadata INTO v_metadata FROM storage.objects o
  WHERE o.bucket_id = 'justificativos' AND o.name = p_ruta AND o.owner_id = auth.uid()::text
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El respaldo no está disponible o no lo subiste tú.' USING ERRCODE = '22023';
  END IF;
  v_mime := CASE split_part(p_ruta, '.', 2)
    WHEN 'pdf' THEN 'application/pdf' WHEN 'png' THEN 'image/png' ELSE 'image/jpeg' END;
  IF coalesce(v_metadata ->> 'size', '') !~ '^[0-9]{1,10}$' THEN
    RAISE EXCEPTION 'No se pudo validar el tamaño del respaldo.' USING ERRCODE = '22023';
  END IF;
  IF (v_metadata ->> 'size')::bigint NOT BETWEEN 1 AND 5242880
     OR (v_metadata ->> 'mimetype') IS DISTINCT FROM v_mime THEN
    RAISE EXCEPTION 'El respaldo debe ser PDF, JPG o PNG de hasta 5 MB.' USING ERRCODE = '22023';
  END IF;
  IF NOT public.adjunto_justificativo_sin_vinculo(p_ruta) THEN
    RAISE EXCEPTION 'El respaldo ya está vinculado a otro justificativo.' USING ERRCODE = '23505';
  END IF;
  RETURN p_ruta;
END;
$$;
REVOKE ALL ON FUNCTION public.validar_adjunto_justificativo(uuid, uuid, text) FROM PUBLIC, anon, authenticated;

-- Cambiamos la firma sin dejar sobrecargas ambiguas. El argumento opcional
-- conserva las llamadas anteriores (texto solamente).
DROP FUNCTION public.enviar_justificativo(uuid, public.motivo_justificativo, text);
DROP FUNCTION public.registrar_justificativo(uuid, uuid, public.motivo_justificativo, text);

CREATE OR REPLACE FUNCTION public.enviar_justificativo(
  p_clase_id uuid,
  p_motivo public.motivo_justificativo,
  p_explicacion text,
  p_archivo_adjunto text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_alumna uuid := public.alumna_actual_id();
  v_clase public.clases;
  v_inscripcion uuid;
  v_fila public.justificativos_inasistencia;
BEGIN
  IF v_alumna IS NULL THEN
    RAISE EXCEPTION 'Solo la alumna envía su justificativo desde su portal.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_clase FROM public.clases WHERE id = p_clase_id;
  SELECT id INTO v_inscripcion FROM public.inscripciones
  WHERE alumna_id = v_alumna AND instancia_curso_id = v_clase.instancia_curso_id AND estado = 'activa';
  IF v_clase.id IS NULL OR v_inscripcion IS NULL THEN
    RAISE EXCEPTION 'Esa clase no es de un curso en el que estés inscrita.' USING ERRCODE = '42501';
  END IF;
  IF p_motivo IS NULL THEN
    RAISE EXCEPTION 'Elige el motivo de la inasistencia.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('justificativo:' || p_clase_id::text || ':' || v_inscripcion::text));
  PERFORM public.validar_justificable(v_clase, v_inscripcion);

  INSERT INTO public.justificativos_inasistencia (clase_id, inscripcion_id, motivo, explicacion, subido_por, archivo_adjunto_url)
  VALUES (p_clase_id, v_inscripcion, p_motivo, public.validar_explicacion_justificativo(p_explicacion), auth.uid(),
    public.validar_adjunto_justificativo(p_clase_id, v_inscripcion, p_archivo_adjunto))
  RETURNING * INTO v_fila;
  RETURN to_jsonb(v_fila);
END;
$$;

CREATE OR REPLACE FUNCTION public.registrar_justificativo(
  p_clase_id uuid,
  p_inscripcion_id uuid,
  p_motivo public.motivo_justificativo,
  p_explicacion text,
  p_archivo_adjunto text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_clase public.clases;
  v_fila public.justificativos_inasistencia;
BEGIN
  SELECT * INTO v_clase FROM public.clases WHERE id = p_clase_id;
  IF v_clase.id IS NULL OR NOT public.gestiona_sede(public.sede_instancia(v_clase.instancia_curso_id)) THEN
    RAISE EXCEPTION 'Solo el Equipo de Gestión de la sede registra justificativos.' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.inscripciones
    WHERE id = p_inscripcion_id AND instancia_curso_id = v_clase.instancia_curso_id AND estado = 'activa'
  ) THEN
    RAISE EXCEPTION 'La alumna no tiene matrícula activa en el curso de esta clase.' USING ERRCODE = '22023';
  END IF;
  IF p_motivo IS NULL THEN
    RAISE EXCEPTION 'Elige el motivo de la inasistencia.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('justificativo:' || p_clase_id::text || ':' || p_inscripcion_id::text));
  PERFORM public.validar_justificable(v_clase, p_inscripcion_id);

  INSERT INTO public.justificativos_inasistencia (
    clase_id, inscripcion_id, motivo, explicacion, estado, subido_por, resuelto_por, fecha_resolucion, archivo_adjunto_url
  )
  VALUES (
    p_clase_id, p_inscripcion_id, p_motivo, public.validar_explicacion_justificativo(p_explicacion),
    'aceptado', auth.uid(), auth.uid(), timezone('utc'::text, now()),
    public.validar_adjunto_justificativo(p_clase_id, p_inscripcion_id, p_archivo_adjunto)
  )
  RETURNING * INTO v_fila;
  RETURN to_jsonb(v_fila);
END;
$$;
REVOKE ALL ON FUNCTION public.enviar_justificativo(uuid, public.motivo_justificativo, text, text),
  public.registrar_justificativo(uuid, uuid, public.motivo_justificativo, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.enviar_justificativo(uuid, public.motivo_justificativo, text, text),
  public.registrar_justificativo(uuid, uuid, public.motivo_justificativo, text, text) TO authenticated;

-- Directiva puede seguir resolviendo y eliminando registros históricos de
-- texto, pero no los que llevan un respaldo que no tiene derecho a revisar.
CREATE OR REPLACE FUNCTION public.resolver_justificativo(p_id uuid, p_aprobar boolean, p_observacion text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_fila public.justificativos_inasistencia;
  v_observacion text := nullif(btrim(p_observacion), '');
BEGIN
  SELECT * INTO v_fila FROM public.justificativos_inasistencia WHERE id = p_id FOR UPDATE;
  IF v_fila.id IS NULL OR NOT public.gestiona_sede(public.sede_clase(v_fila.clase_id))
     OR (v_fila.archivo_adjunto_url IS NOT NULL AND NOT public.es_equipo_gestion()) THEN
    RAISE EXCEPTION 'Solo el Equipo de Gestión de la sede resuelve justificativos.' USING ERRCODE = '42501';
  END IF;
  IF v_fila.estado <> 'pendiente' THEN
    RAISE EXCEPTION 'El justificativo ya fue resuelto.' USING ERRCODE = '22023';
  END IF;
  IF p_aprobar IS NULL THEN
    RAISE EXCEPTION 'Indica si apruebas o rechazas el justificativo.' USING ERRCODE = '22023';
  END IF;
  IF NOT p_aprobar AND v_observacion IS NULL THEN
    RAISE EXCEPTION 'Indica el motivo del rechazo para que la alumna lo sepa.' USING ERRCODE = '22023';
  END IF;
  IF p_aprobar AND EXISTS (
    SELECT 1 FROM public.asistencia_alumnas
    WHERE clase_id = v_fila.clase_id AND inscripcion_id = v_fila.inscripcion_id AND estado = 'presente'
  ) THEN
    RAISE EXCEPTION 'La alumna figura presente en esa clase: rechaza el justificativo o corrige la asistencia.'
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.justificativos_inasistencia
  SET estado = CASE WHEN p_aprobar THEN 'aceptado' ELSE 'rechazado' END::public.estado_justificativo,
      observacion_resolucion = v_observacion,
      resuelto_por = auth.uid(),
      fecha_resolucion = timezone('utc'::text, now())
  WHERE id = p_id
  RETURNING * INTO v_fila;
  RETURN to_jsonb(v_fila);
END;
$$;

CREATE OR REPLACE FUNCTION public.eliminar_justificativo(p_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_fila public.justificativos_inasistencia;
BEGIN
  SELECT * INTO v_fila FROM public.justificativos_inasistencia WHERE id = p_id FOR UPDATE;
  IF v_fila.id IS NULL OR NOT public.gestiona_sede(public.sede_clase(v_fila.clase_id))
     OR (v_fila.archivo_adjunto_url IS NOT NULL AND NOT public.es_equipo_gestion()) THEN
    RAISE EXCEPTION 'Solo el Equipo de Gestión de la sede elimina justificativos.' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.justificativos_inasistencia WHERE id = p_id;
END;
$$;

CREATE OR REPLACE VIEW public.justificativos_detalle WITH (security_invoker = true) AS
SELECT
  j.id,
  j.clase_id,
  j.inscripcion_id,
  i.alumna_id,
  a.nombres AS alumna_nombres,
  a.apellidos AS alumna_apellidos,
  a.rut AS alumna_rut,
  c.numero_sesion,
  c.fecha AS clase_fecha,
  pl.tema_titulo AS clase_tema,
  ic.id AS instancia_curso_id,
  ic.sede_id,
  s.nombre AS sede_nombre,
  cu.nombre AS curso_nombre,
  j.motivo,
  j.explicacion,
  j.estado,
  j.observacion_resolucion,
  j.fecha_resolucion,
  nullif(btrim(concat_ws(' ', r.nombres, r.apellidos)), '') AS resuelto_por_nombre,
  j.subido_por IS NOT DISTINCT FROM a.perfil_usuario_id AS enviado_por_alumna,
  j.created_at,
  CASE WHEN public.puede_leer_adjunto_justificativo(j.archivo_adjunto_url)
       THEN j.archivo_adjunto_url END AS archivo_adjunto_url,
  j.archivo_adjunto_url IS NOT NULL AS tiene_adjunto
FROM public.justificativos_inasistencia j
JOIN public.clases c ON c.id = j.clase_id
JOIN public.inscripciones i ON i.id = j.inscripcion_id
JOIN public.alumnas a ON a.id = i.alumna_id
JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
JOIN public.sedes s ON s.id = ic.sede_id
JOIN public.cursos cu ON cu.id = ic.curso_id
LEFT JOIN public.planificacion_clases pl ON pl.clase_id = c.id
LEFT JOIN public.perfiles r ON r.id = j.resuelto_por;

-- RF-12: misma RPC antes de firmar, mismos permisos que Storage.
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
  ELSIF v_ruta_valida AND p_bucket = 'justificativos' THEN
    SELECT j.id, i.alumna_id, j.clase_id, ic.id, ic.curso_id, ic.sede_id, ic.periodo_academico
    INTO v_registro, v_alumna, v_clase, v_instancia, v_curso, v_sede, v_periodo
    FROM public.justificativos_inasistencia j
    JOIN public.inscripciones i ON i.id = j.inscripcion_id
    JOIN public.clases c ON c.id = j.clase_id
    JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
    WHERE j.archivo_adjunto_url = p_ruta;
    v_permitido := v_registro IS NOT NULL AND public.puede_leer_adjunto_justificativo(p_ruta);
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
        'bucket', CASE WHEN p_bucket IN ('autorizaciones', 'evidencias', 'justificativos') THEN p_bucket ELSE 'no_admitido' END,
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

-- Misma firma paginada de RF-12, identificando los nuevos accesos por alumna.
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
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN 'descarga_archivo' ELSE 'exportacion' END::text AS tipo, d.usuario_id AS usuaria_id, NULL::text AS correo,
      d.filtro_sede_id AS sede,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        CASE d.archivo_bucket WHEN 'autorizaciones' THEN 'Solicitó acceso al respaldo de autorización'
             WHEN 'evidencias' THEN 'Solicitó acceso a una foto de evidencia'
             WHEN 'justificativos' THEN 'Solicitó acceso a un respaldo de justificativo'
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
      CASE WHEN d.tipo_operacion = 'descarga_archivo' AND d.archivo_bucket IN ('autorizaciones', 'justificativos')
           THEN d.alumnas_incluidas[1] ELSE v_alumna END AS alumna,
      CASE WHEN d.tipo_operacion = 'descarga_archivo' THEN
        jsonb_build_object('bucket', d.archivo_bucket, 'archivo_id', d.archivo_registro_id,
          'clase_id', d.archivo_clase_id, 'instancia_id', d.filtro_instancia_id,
          'formato', d.formato_archivo,
          'ruta', CASE WHEN d.archivo_bucket <> 'justificativos' AND (v_directiva OR d.archivo_bucket = 'evidencias') THEN d.archivo_ruta END)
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
  ORDER BY e.fecha_hora DESC, e.id DESC, e.tipo DESC
  LIMIT greatest(1, least(coalesce(p_limite, 500), 2000))
  OFFSET greatest(0, coalesce(p_offset, 0));
END;
$$;
