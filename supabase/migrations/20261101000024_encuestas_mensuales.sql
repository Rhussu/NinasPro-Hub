-- =============================================================================
-- Migration: 20261101000024_encuestas_mensuales.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Encuesta mensual de satisfacción de clases (RF-21, US-41, US-42).
--
--   - Plantilla fija: las mismas 10 preguntas cada mes, para comparar los
--     resultados en el tiempo. Las 8 primeras son de escala 1 a 5, cada una
--     con sus etiquetas y un comentario opcional; la 4 admite «no aplica».
--     Las 2 últimas son de texto libre y opcionales.
--   - Se abre sola el día 25 de cada mes para cada curso vigente y se cierra
--     sola 14 días después (cierra_el es el primer día cerrado). No usa cron:
--     la encuesta del mes se crea la primera vez que una alumna del curso
--     abre su portal dentro del rango (encuesta_vigente_alumna).
--   - Responder es voluntario y se hace una sola vez por mes
--     (UNIQUE(pregunta_id, inscripcion_id) de respuestas_encuesta).
--   - Los resultados los ve solo el Equipo de Gestión de la sede del curso:
--     promedios, distribución, participación y comentarios sin nombre ni RUT,
--     con un aviso si hay menos de 5 respuestas.
--
-- Cambios en tablas (acordados con el equipo):
--   - preguntas_encuesta: + etiquetas, + texto_ayuda, + permite_no_aplica.
--   - encuestas_satisfaccion: + abre_el, + cierra_el.
--   - respuestas_encuesta: sin cambios (sigue asociada a la inscripción).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. COLUMNAS NUEVAS
-- -----------------------------------------------------------------------------
ALTER TABLE public.preguntas_encuesta
  -- Etiquetas de la escala, de la 1 a la 5 («Muy mal» … «Muy bien»)
  ADD COLUMN etiquetas TEXT[],
  -- Texto guía del comentario opcional (se muestra dentro de la casilla)
  ADD COLUMN texto_ayuda TEXT,
  -- La pregunta admite «no aplica» (se guarda con valor_escala NULL)
  ADD COLUMN permite_no_aplica BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.encuestas_satisfaccion
  ADD COLUMN abre_el DATE,
  -- Primer día en que la encuesta ya está cerrada (abre_el + 14)
  ADD COLUMN cierra_el DATE;

-- -----------------------------------------------------------------------------
-- 2. PLANTILLA FIJA Y PERÍODO DE LA ENCUESTA
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mensaje_encuesta_mensual()
RETURNS text
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT 'Queremos conocer cómo ha sido tu experiencia en las clases de este mes. Tus respuestas nos ayudarán '
      || 'a mejorar y a hacer de Niñas Pro un espacio donde puedas aprender, disfrutar y sentirte cómoda. '
      || '¡No hay respuestas correctas o incorrectas!';
$$;

CREATE OR REPLACE FUNCTION public.plantilla_encuesta_mensual()
RETURNS TABLE (
  orden int,
  enunciado text,
  tipo public.tipo_pregunta_encuesta,
  es_obligatoria boolean,
  etiquetas text[],
  texto_ayuda text,
  permite_no_aplica boolean
)
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  VALUES
    (1, '¿Cómo te sentiste durante las clases de este mes?',
        'escala_1_a_5'::public.tipo_pregunta_encuesta, true,
        ARRAY['Muy mal', 'Mal', 'Regular', 'Bien', 'Muy bien'],
        '¿Hay algo que te haya hecho sentir especialmente bien o mal durante las clases?', false),
    (2, '¿Qué tan claro te quedó lo que aprendimos este mes?',
        'escala_1_a_5', true,
        ARRAY['Nada claro', 'Poco claro', 'Algo claro', 'Bastante claro', 'Muy claro'],
        '¿Hubo algún contenido que te costó entender o que te gustaría repasar?', false),
    (3, '¿Cómo sentiste el ritmo de las clases de este mes?',
        'escala_1_a_5', true,
        ARRAY['Muy lento', 'Algo lento', 'Adecuado', 'Algo rápido', 'Muy rápido'],
        '¿Hubo algún momento en el que necesitaste más tiempo para aprender o practicar?', false),
    (4, '¿Te sentiste acompañada por los tutores cuando necesitaste ayuda?',
        'escala_1_a_5', true,
        ARRAY['Nunca', 'Pocas veces', 'A veces', 'Casi siempre', 'Siempre'],
        '¿Hay alguna experiencia con los tutores que te gustaría compartirnos?', true),
    (5, '¿Qué tan cómoda te sentiste haciendo preguntas cuando no entendías algo?',
        'escala_1_a_5', true,
        ARRAY['Nada cómoda', 'Poco cómoda', 'Algo cómoda', 'Bastante cómoda', 'Muy cómoda'],
        '¿Hay algo que te facilite o dificulte hacer preguntas durante las clases?', false),
    (6, '¿Te sentiste parte del grupo durante las clases de este mes?',
        'escala_1_a_5', true,
        ARRAY['Nunca', 'Pocas veces', 'A veces', 'Casi siempre', 'Siempre'],
        '¿Cómo ha sido tu experiencia compartiendo con tus compañeras?', false),
    (7, '¿Qué tan motivada te sientes para seguir aprendiendo programación?',
        'escala_1_a_5', true,
        ARRAY['Nada motivada', 'Poco motivada', 'Algo motivada', 'Bastante motivada', 'Muy motivada'],
        '¿Qué cosas te dan más o menos ganas de seguir aprendiendo programación?', false),
    (8, '¿Qué tan capaz te sientes de resolver ejercicios de programación por tu cuenta?',
        'escala_1_a_5', true,
        ARRAY['Nada capaz', 'Poco capaz', 'Algo capaz', 'Bastante capaz', 'Muy capaz'],
        '¿Qué cosas ya puedes hacer por tu cuenta? ¿En cuáles todavía necesitas ayuda?', false),
    (9, '¿Qué fue lo que más te gustó de las clases de este mes?',
        'texto_libre', false, NULL::text[],
        'Cuéntanos sobre alguna actividad, experiencia o momento que hayas disfrutado...', false),
    (10, '¿Hay algo que te gustaría que hiciéramos diferente en las próximas clases?',
        'texto_libre', false, NULL::text[],
        '¡Nos encantaría conocer tus ideas y sugerencias!', false);
$$;

-- Encuesta abierta en una fecha: la del mes si ya pasó el 25, o la del mes
-- anterior si aún no se cumplen sus 14 días. Sin fila, no hay encuesta abierta.
CREATE OR REPLACE FUNCTION public.periodo_encuesta(p_fecha date)
RETURNS TABLE (periodo text, abre_el date, cierra_el date)
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT to_char(a.abre, 'YYYY-MM'), a.abre, a.abre + 14
  FROM (
    SELECT CASE WHEN extract(day FROM p_fecha) >= 25
             THEN date_trunc('month', p_fecha)::date + 24
             ELSE (date_trunc('month', p_fecha) - interval '1 month')::date + 24
           END AS abre
  ) a
  WHERE p_fecha >= a.abre AND p_fecha < a.abre + 14;
$$;

-- Crea la encuesta del período para el curso con las preguntas de la
-- plantilla (si ya existe, no hace nada) y devuelve su id
CREATE OR REPLACE FUNCTION public.crear_encuesta_mes(p_instancia_id uuid, p_periodo text, p_abre date, p_cierra date)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_id uuid;
BEGIN
  INSERT INTO public.encuestas_satisfaccion (instancia_curso_id, mes_periodo, titulo, descripcion, abierta, abre_el, cierra_el)
  VALUES (p_instancia_id, p_periodo, 'Encuesta mensual de satisfacción de clases',
          public.mensaje_encuesta_mensual(), true, p_abre, p_cierra)
  ON CONFLICT (instancia_curso_id, mes_periodo) DO NOTHING
  RETURNING id INTO v_id;

  IF v_id IS NOT NULL THEN
    INSERT INTO public.preguntas_encuesta (encuesta_id, enunciado, tipo, orden, es_obligatoria, etiquetas, texto_ayuda, permite_no_aplica)
    SELECT v_id, p.enunciado, p.tipo, p.orden, p.es_obligatoria, p.etiquetas, p.texto_ayuda, p.permite_no_aplica
    FROM public.plantilla_encuesta_mensual() p;
    RETURN v_id;
  END IF;

  SELECT e.id INTO v_id FROM public.encuestas_satisfaccion e
  WHERE e.instancia_curso_id = p_instancia_id AND e.mes_periodo = p_periodo;
  RETURN v_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. LA ALUMNA: ENCUESTA ABIERTA Y RESPUESTA (US-41)
-- -----------------------------------------------------------------------------
-- La encuesta abierta de la alumna autenticada en una fecha (las pruebas fijan
-- la fecha; la app usa encuesta_vigente_alumna, con la de hoy en Chile).
-- NULL si no hay encuesta abierta para ella.
CREATE OR REPLACE FUNCTION public.encuesta_alumna_en(p_fecha date)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_alumna uuid := public.alumna_actual_id();
  v_periodo record;
  v_insc public.inscripciones;
  v_encuesta public.encuestas_satisfaccion;
  v_id uuid;
BEGIN
  IF v_alumna IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_periodo FROM public.periodo_encuesta(p_fecha);
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  -- Su inscripción activa en un curso vigente al abrir la encuesta
  SELECT i.* INTO v_insc
  FROM public.inscripciones i
  JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
  WHERE i.alumna_id = v_alumna
    AND i.estado = 'activa'
    AND ic.activo
    AND ic.fecha_inicio <= p_fecha
    AND ic.fecha_termino >= v_periodo.abre_el
  ORDER BY ic.fecha_inicio DESC
  LIMIT 1;
  IF v_insc.id IS NULL THEN
    RETURN NULL;
  END IF;

  v_id := public.crear_encuesta_mes(v_insc.instancia_curso_id, v_periodo.periodo, v_periodo.abre_el, v_periodo.cierra_el);
  SELECT * INTO v_encuesta FROM public.encuestas_satisfaccion WHERE id = v_id;
  -- Cierre manual (abierta = false): deja de verse aunque siga en el rango
  IF NOT v_encuesta.abierta THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'encuesta_id', v_encuesta.id,
    'periodo', v_encuesta.mes_periodo,
    'titulo', v_encuesta.titulo,
    'descripcion', v_encuesta.descripcion,
    'abre_el', v_encuesta.abre_el,
    'cierra_el', v_encuesta.cierra_el,
    'respondida', EXISTS (
      SELECT 1 FROM public.respuestas_encuesta r
      JOIN public.preguntas_encuesta p ON p.id = r.pregunta_id
      WHERE p.encuesta_id = v_encuesta.id AND r.inscripcion_id = v_insc.id
    ),
    'preguntas', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'id', p.id,
        'orden', p.orden,
        'enunciado', p.enunciado,
        'tipo', p.tipo,
        'es_obligatoria', p.es_obligatoria,
        'etiquetas', to_jsonb(p.etiquetas),
        'texto_ayuda', p.texto_ayuda,
        'permite_no_aplica', p.permite_no_aplica
      ) ORDER BY p.orden)
      FROM public.preguntas_encuesta p WHERE p.encuesta_id = v_encuesta.id
    ), '[]'::jsonb)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.encuesta_vigente_alumna()
RETURNS jsonb
LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.encuesta_alumna_en(public.hoy_chile());
$$;

-- p_respuestas: [{"pregunta_id": "...", "valor_escala": 1..5 | null, "valor_texto": "..." | null}]
-- En una pregunta que permite «no aplica», valor_escala null es «no aplica».
CREATE OR REPLACE FUNCTION public.responder_encuesta_en(p_encuesta_id uuid, p_respuestas jsonb, p_fecha date)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_encuesta public.encuestas_satisfaccion;
  v_insc uuid;
  v_pregunta public.preguntas_encuesta;
  v_respuesta jsonb;
  v_escala int;
  v_texto text;
  v_respuestas jsonb := coalesce(p_respuestas, '[]'::jsonb);
BEGIN
  SELECT * INTO v_encuesta FROM public.encuestas_satisfaccion WHERE id = p_encuesta_id;

  SELECT i.id INTO v_insc
  FROM public.inscripciones i
  WHERE i.instancia_curso_id = v_encuesta.instancia_curso_id
    AND i.alumna_id = public.alumna_actual_id()
    AND i.estado = 'activa';
  IF v_encuesta.id IS NULL OR v_insc IS NULL THEN
    RAISE EXCEPTION 'Solo las alumnas del curso responden su encuesta.' USING ERRCODE = '42501';
  END IF;

  IF NOT coalesce(v_encuesta.abierta AND p_fecha >= v_encuesta.abre_el AND p_fecha < v_encuesta.cierra_el, false) THEN
    RAISE EXCEPTION 'La encuesta de este mes ya está cerrada.' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.respuestas_encuesta r
    JOIN public.preguntas_encuesta p ON p.id = r.pregunta_id
    WHERE p.encuesta_id = p_encuesta_id AND r.inscripcion_id = v_insc
  ) THEN
    RAISE EXCEPTION 'Ya respondiste la encuesta de este mes. ¡Gracias!' USING ERRCODE = '23505';
  END IF;

  IF jsonb_typeof(v_respuestas) <> 'array' THEN
    RAISE EXCEPTION 'Las respuestas deben ser una lista.' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_respuestas) r
    WHERE NOT EXISTS (
      SELECT 1 FROM public.preguntas_encuesta p
      WHERE p.encuesta_id = p_encuesta_id AND p.id::text = r ->> 'pregunta_id'
    )
  ) THEN
    RAISE EXCEPTION 'Hay respuestas que no son de esta encuesta.' USING ERRCODE = '22023';
  END IF;

  FOR v_pregunta IN
    SELECT * FROM public.preguntas_encuesta WHERE encuesta_id = p_encuesta_id ORDER BY orden
  LOOP
    SELECT r INTO v_respuesta FROM jsonb_array_elements(v_respuestas) r
    WHERE r ->> 'pregunta_id' = v_pregunta.id::text
    LIMIT 1;

    v_texto := nullif(btrim(coalesce(v_respuesta ->> 'valor_texto', '')), '');
    IF char_length(coalesce(v_texto, '')) > 500 THEN
      RAISE EXCEPTION 'Los comentarios admiten hasta 500 caracteres (pregunta %).', v_pregunta.orden USING ERRCODE = '22023';
    END IF;

    IF v_pregunta.tipo = 'escala_1_a_5' THEN
      v_escala := (v_respuesta ->> 'valor_escala')::int;
      IF v_escala IS NULL AND NOT v_pregunta.permite_no_aplica AND v_pregunta.es_obligatoria THEN
        RAISE EXCEPTION 'Responde la pregunta %.', v_pregunta.orden USING ERRCODE = '22023';
      END IF;
      IF v_escala IS NOT NULL AND v_escala NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'La pregunta % se responde de 1 a 5.', v_pregunta.orden USING ERRCODE = '22023';
      END IF;
      INSERT INTO public.respuestas_encuesta (pregunta_id, inscripcion_id, valor_escala, valor_texto)
      VALUES (v_pregunta.id, v_insc, v_escala, v_texto);
    ELSIF v_texto IS NOT NULL THEN
      INSERT INTO public.respuestas_encuesta (pregunta_id, inscripcion_id, valor_escala, valor_texto)
      VALUES (v_pregunta.id, v_insc, NULL, v_texto);
    END IF;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.responder_encuesta(p_encuesta_id uuid, p_respuestas jsonb)
RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.responder_encuesta_en(p_encuesta_id, p_respuestas, public.hoy_chile());
$$;

-- -----------------------------------------------------------------------------
-- 4. GESTIÓN DE LA SEDE: RESULTADOS AGREGADOS (US-42)
-- -----------------------------------------------------------------------------
-- Solo el Equipo de Gestión de la sede del curso (la Directiva no los ve)
CREATE OR REPLACE FUNCTION public.gestion_ve_encuestas(p_instancia_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT public.es_equipo_gestion()
    AND coalesce(public.sede_instancia(p_instancia_id) IN (SELECT public.sedes_usuario()), false);
$$;

-- Encuestas del curso, de la más reciente a la más antigua
CREATE OR REPLACE FUNCTION public.periodos_encuesta(p_instancia_id uuid)
RETURNS TABLE (
  encuesta_id uuid,
  periodo text,
  abre_el date,
  cierra_el date,
  abierta_ahora boolean,
  respuestas int,
  inscritas int
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_hoy date := public.hoy_chile();
BEGIN
  IF NOT public.gestion_ve_encuestas(p_instancia_id) THEN
    PERFORM public.denegar_acceso('periodos_encuesta', p_instancia_id);
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    e.mes_periodo::text,
    e.abre_el,
    e.cierra_el,
    coalesce(e.abierta AND v_hoy >= e.abre_el AND v_hoy < e.cierra_el, false),
    (SELECT count(DISTINCT r.inscripcion_id) FROM public.respuestas_encuesta r
       JOIN public.preguntas_encuesta p ON p.id = r.pregunta_id
      WHERE p.encuesta_id = e.id)::int,
    (SELECT count(*) FROM public.inscripciones i
      WHERE i.instancia_curso_id = e.instancia_curso_id AND i.estado = 'activa')::int
  FROM public.encuestas_satisfaccion e
  WHERE e.instancia_curso_id = p_instancia_id
  ORDER BY e.mes_periodo DESC;
END;
$$;

-- Resultados de una encuesta: promedio y distribución por pregunta,
-- participación y comentarios sin datos que identifiquen a la alumna
CREATE OR REPLACE FUNCTION public.resultados_encuesta(p_encuesta_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_hoy date := public.hoy_chile();
  v_encuesta public.encuestas_satisfaccion;
  v_respuestas int;
  v_inscritas int;
BEGIN
  SELECT * INTO v_encuesta FROM public.encuestas_satisfaccion WHERE id = p_encuesta_id;
  IF v_encuesta.id IS NULL OR NOT public.gestion_ve_encuestas(v_encuesta.instancia_curso_id) THEN
    PERFORM public.denegar_acceso('resultados_encuesta', p_encuesta_id);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'Solo el Equipo de Gestión de la sede ve los resultados de la encuesta. El intento quedó registrado.'
    );
  END IF;

  SELECT count(DISTINCT r.inscripcion_id) INTO v_respuestas
  FROM public.respuestas_encuesta r
  JOIN public.preguntas_encuesta p ON p.id = r.pregunta_id
  WHERE p.encuesta_id = p_encuesta_id;

  SELECT count(*) INTO v_inscritas
  FROM public.inscripciones i
  WHERE i.instancia_curso_id = v_encuesta.instancia_curso_id AND i.estado = 'activa';

  RETURN jsonb_build_object(
    'encuesta_id', v_encuesta.id,
    'periodo', v_encuesta.mes_periodo,
    'titulo', v_encuesta.titulo,
    'abre_el', v_encuesta.abre_el,
    'cierra_el', v_encuesta.cierra_el,
    'abierta_ahora', coalesce(v_encuesta.abierta AND v_hoy >= v_encuesta.abre_el AND v_hoy < v_encuesta.cierra_el, false),
    'respuestas', v_respuestas,
    'inscritas', v_inscritas,
    'participacion', CASE WHEN v_inscritas = 0 THEN NULL ELSE round(v_respuestas * 100.0 / v_inscritas, 1) END,
    -- Con menos de 5 respuestas los resultados se leen con cautela (US-42 E3)
    'muestra_reducida', v_respuestas < 5,
    'preguntas', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'id', p.id,
        'orden', p.orden,
        'enunciado', p.enunciado,
        'tipo', p.tipo,
        'etiquetas', to_jsonb(p.etiquetas),
        'permite_no_aplica', p.permite_no_aplica,
        'promedio', (SELECT round(avg(r.valor_escala), 2) FROM public.respuestas_encuesta r
                      WHERE r.pregunta_id = p.id AND r.valor_escala IS NOT NULL),
        'distribucion', (SELECT jsonb_agg(
                            (SELECT count(*) FROM public.respuestas_encuesta r
                              WHERE r.pregunta_id = p.id AND r.valor_escala = n) ORDER BY n)
                          FROM generate_series(1, 5) AS n),
        'no_aplica', (SELECT count(*) FROM public.respuestas_encuesta r
                       WHERE r.pregunta_id = p.id AND p.tipo = 'escala_1_a_5' AND r.valor_escala IS NULL),
        -- Solo el texto: sin inscripción, nombre, RUT ni hora; en un orden que
        -- no sigue el de las respuestas
        'comentarios', coalesce((
          SELECT jsonb_agg(r.valor_texto ORDER BY md5(r.id::text))
          FROM public.respuestas_encuesta r
          WHERE r.pregunta_id = p.id AND nullif(btrim(r.valor_texto), '') IS NOT NULL
        ), '[]'::jsonb)
      ) ORDER BY p.orden)
      FROM public.preguntas_encuesta p WHERE p.encuesta_id = p_encuesta_id
    ), '[]'::jsonb)
  );
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. PERMISOS DE LAS FUNCIONES
-- -----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.mensaje_encuesta_mensual() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.plantilla_encuesta_mensual() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.periodo_encuesta(date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.crear_encuesta_mes(uuid, text, date, date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.encuesta_alumna_en(date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.responder_encuesta_en(uuid, jsonb, date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gestion_ve_encuestas(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.encuesta_vigente_alumna() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.responder_encuesta(uuid, jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.periodos_encuesta(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.resultados_encuesta(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.encuesta_vigente_alumna() TO authenticated;
GRANT EXECUTE ON FUNCTION public.responder_encuesta(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.periodos_encuesta(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resultados_encuesta(uuid) TO authenticated;
