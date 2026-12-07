BEGIN;
SELECT plan(31);

-- =============================================================================
-- Encuesta mensual de satisfacción (RF-21, migración 24)
-- Fechas fijas (2026) para que la prueba no dependa del día en que corre.
-- Datos: curso A (sede A) con Ana y Berta activas y Eva retirada; curso B
-- (sede B) con Dana. Gestión de cada sede, una tutora de la sede A y la Directiva.
-- =============================================================================
CREATE OR REPLACE FUNCTION pg_temp.actuar_como(p_user uuid, p_aal text DEFAULT 'aal1') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text,
    true
  );
  EXECUTE 'SET LOCAL role authenticated';
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.como_sistema() RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE 'RESET role';
  PERFORM set_config('request.jwt.claims', '', true);
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.crear_usuario(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo);
$$;

CREATE OR REPLACE FUNCTION pg_temp.eventos_denegados(p_usuario uuid, p_recurso text) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.auditoria_seguridad
  WHERE evento = 'acceso_denegado' AND usuario_id = p_usuario AND detalle ->> 'recurso' = p_recurso;
$$;

CREATE TEMP TABLE resultado (clave text PRIMARY KEY, valor jsonb);
GRANT ALL ON resultado TO authenticated;

-- Id de la encuesta guardada y de su pregunta N
CREATE OR REPLACE FUNCTION pg_temp.encuesta(p_clave text) RETURNS uuid
LANGUAGE sql AS $$ SELECT (valor ->> 'encuesta_id')::uuid FROM resultado WHERE clave = p_clave; $$;

CREATE OR REPLACE FUNCTION pg_temp.pregunta(p_clave text, p_orden int) RETURNS text
LANGUAGE sql AS $$
  SELECT p ->> 'id' FROM resultado, jsonb_array_elements(valor -> 'preguntas') p
  WHERE clave = p_clave AND (p ->> 'orden')::int = p_orden;
$$;

-- Respuestas de la encuesta p_clave: escalas de las preguntas 1 a 8 (null = no
-- aplica o sin responder) y textos por número de pregunta
CREATE OR REPLACE FUNCTION pg_temp.respuestas(p_clave text, p_escalas int[], p_textos jsonb DEFAULT '{}'::jsonb) RETURNS jsonb
LANGUAGE sql AS $$
  SELECT jsonb_agg(jsonb_build_object(
    'pregunta_id', pg_temp.pregunta(p_clave, n),
    'valor_escala', CASE WHEN n <= 8 THEN p_escalas[n] END,
    'valor_texto', p_textos ->> n::text
  ))
  FROM generate_series(1, 10) AS n
  WHERE n > 8 OR p_escalas[n] IS NOT NULL OR n = 4 OR p_textos ? n::text;
$$;

-- Las funciones con fecha son internas; la prueba las abre para fijar el día
GRANT EXECUTE ON FUNCTION public.encuesta_alumna_en(date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.responder_encuesta_en(uuid, jsonb, date) TO authenticated;

INSERT INTO public.sedes (id, nombre) VALUES
  ('f21a0000-0000-0000-0000-00000000000a', 'Sede Encuestas A'),
  ('f21b0000-0000-0000-0000-00000000000b', 'Sede Encuestas B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f21c0000-0000-0000-0000-000000000001', 'Curso Encuestas', 'ENC');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f2110000-0000-0000-0000-00000000000a', 'f21c0000-0000-0000-0000-000000000001', 'f21a0000-0000-0000-0000-00000000000a', '2026-1', '2026-03-01', '2026-12-31'),
  ('f2110000-0000-0000-0000-00000000000b', 'f21c0000-0000-0000-0000-000000000001', 'f21b0000-0000-0000-0000-00000000000b', '2026-1', '2026-03-01', '2026-12-31');

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('enc.directiva@ninaspro.cl', 'directorio', NULL, '21.210.001-3', 'Directiva', 'Encuestas', NULL),
  ('enc.gestion.a@ninaspro.cl', 'equipo_gestion', 'f21a0000-0000-0000-0000-00000000000a', '21.210.002-1', 'Gestión', 'A', NULL),
  ('enc.gestion.b@ninaspro.cl', 'equipo_gestion', 'f21b0000-0000-0000-0000-00000000000b', '21.210.003-K', 'Gestión', 'B', NULL),
  ('enc.tutora.a@ninaspro.cl', 'tutora', 'f21a0000-0000-0000-0000-00000000000a', '21.210.004-8', 'Tutora', 'A', NULL);
SELECT pg_temp.crear_usuario('92100000-0000-0000-0000-00000000000d', 'enc.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('92100000-0000-0000-0000-00000000000a', 'enc.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('92100000-0000-0000-0000-00000000000b', 'enc.gestion.b@ninaspro.cl');
SELECT pg_temp.crear_usuario('72100000-0000-0000-0000-000000000001', 'enc.tutora.a@ninaspro.cl');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f21d0000-0000-0000-0000-000000000001', 'Paula', 'Encuestas', 'paula.enc@correo.cl', '+56 9 3333 2121', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a2100000-0000-0000-0000-000000000001', '27.210.001-2', 'Ana', 'Encuestas', '2011-01-01', 'f21d0000-0000-0000-0000-000000000001'),
  ('a2100000-0000-0000-0000-000000000002', '27.210.002-0', 'Berta', 'Encuestas', '2011-01-01', 'f21d0000-0000-0000-0000-000000000001'),
  ('a2100000-0000-0000-0000-000000000004', '27.210.004-7', 'Dana', 'Otra Sede', '2011-01-01', 'f21d0000-0000-0000-0000-000000000001'),
  ('a2100000-0000-0000-0000-000000000005', '27.210.005-5', 'Eva', 'Retirada', '2011-01-01', 'f21d0000-0000-0000-0000-000000000001');
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por)
SELECT id, 'f21d0000-0000-0000-0000-000000000001', 'otorgada', 'otorgada', '92100000-0000-0000-0000-00000000000d'
FROM public.alumnas WHERE id::text LIKE 'a2100000-%';
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion, fecha_retiro, motivo_retiro) VALUES
  ('f2130000-0000-0000-0000-000000000001', 'a2100000-0000-0000-0000-000000000001', 'f2110000-0000-0000-0000-00000000000a', 'activa', '2026-03-01', NULL, NULL),
  ('f2130000-0000-0000-0000-000000000002', 'a2100000-0000-0000-0000-000000000002', 'f2110000-0000-0000-0000-00000000000a', 'activa', '2026-03-01', NULL, NULL),
  ('f2130000-0000-0000-0000-000000000004', 'a2100000-0000-0000-0000-000000000004', 'f2110000-0000-0000-0000-00000000000b', 'activa', '2026-03-01', NULL, NULL),
  ('f2130000-0000-0000-0000-000000000005', 'a2100000-0000-0000-0000-000000000005', 'f2110000-0000-0000-0000-00000000000a', 'retirada', '2026-03-01', '2026-04-01', 'Cambio de colegio');
INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('ana.enc@correo.cl', 'alumna', 'f21a0000-0000-0000-0000-00000000000a', 'a2100000-0000-0000-0000-000000000001', NULL),
  ('berta.enc@correo.cl', 'alumna', 'f21a0000-0000-0000-0000-00000000000a', 'a2100000-0000-0000-0000-000000000002', NULL),
  ('dana.enc@correo.cl', 'alumna', 'f21b0000-0000-0000-0000-00000000000b', 'a2100000-0000-0000-0000-000000000004', NULL),
  ('eva.enc@correo.cl', 'alumna', 'f21a0000-0000-0000-0000-00000000000a', 'a2100000-0000-0000-0000-000000000005', NULL);
SELECT pg_temp.crear_usuario('52100000-0000-0000-0000-000000000001', 'ana.enc@correo.cl');
SELECT pg_temp.crear_usuario('52100000-0000-0000-0000-000000000002', 'berta.enc@correo.cl');
SELECT pg_temp.crear_usuario('52100000-0000-0000-0000-000000000004', 'dana.enc@correo.cl');
SELECT pg_temp.crear_usuario('52100000-0000-0000-0000-000000000005', 'eva.enc@correo.cl');

-- =============================================================================
-- 1. Período: se abre el 25 y se cierra 14 días después
-- =============================================================================
SELECT is_empty($$ SELECT 1 FROM public.periodo_encuesta('2026-05-24') $$, 'El 24 aún no hay encuesta abierta');
SELECT is(
  (SELECT row(periodo, abre_el, cierra_el)::text FROM public.periodo_encuesta('2026-05-25')),
  row('2026-05', '2026-05-25'::date, '2026-06-08'::date)::text,
  'El 25 se abre la encuesta del mes; cierra_el es 14 días después'
);
SELECT is(
  (SELECT periodo FROM public.periodo_encuesta('2026-06-07')),
  '2026-05',
  'El día 13 después de abrir sigue abierta la encuesta del mes anterior'
);
SELECT is_empty($$ SELECT 1 FROM public.periodo_encuesta('2026-06-08') $$, 'A los 14 días se cierra sola');
SELECT is(
  (SELECT periodo FROM public.periodo_encuesta('2027-01-03')),
  '2026-12',
  'La encuesta de diciembre sigue abierta a comienzos de enero'
);

-- =============================================================================
-- 2. La alumna recibe la encuesta de su curso (US-41 E1)
-- =============================================================================
SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000001');
SELECT is(public.encuesta_alumna_en('2026-05-20'), NULL::jsonb, 'Fuera del rango no hay encuesta en el portal');

INSERT INTO resultado VALUES ('ana', public.encuesta_alumna_en('2026-05-25'));
SELECT is(
  (SELECT row(valor ->> 'periodo', jsonb_array_length(valor -> 'preguntas'), (valor ->> 'respondida')::boolean)::text
   FROM resultado WHERE clave = 'ana'),
  row('2026-05', 10, false)::text,
  'El 25 la alumna ve la encuesta del mes con sus 10 preguntas, sin responder'
);
SELECT is(
  (SELECT row(p ->> 'permite_no_aplica', p #>> '{etiquetas,0}', p #>> '{etiquetas,4}')::text
   FROM resultado, jsonb_array_elements(valor -> 'preguntas') p WHERE clave = 'ana' AND (p ->> 'orden')::int = 4),
  row('true', 'Nunca', 'Siempre')::text,
  'La pregunta 4 trae sus etiquetas y admite «no aplica»'
);
SELECT is(
  (SELECT row(p ->> 'tipo', p ->> 'es_obligatoria', p ->> 'texto_ayuda')::text
   FROM resultado, jsonb_array_elements(valor -> 'preguntas') p WHERE clave = 'ana' AND (p ->> 'orden')::int = 10),
  row('texto_libre', 'false', '¡Nos encantaría conocer tus ideas y sugerencias!')::text,
  'La pregunta 10 es abierta, opcional y trae su texto de ayuda'
);

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000002');
INSERT INTO resultado VALUES ('berta', public.encuesta_alumna_en('2026-05-26'));
SELECT is(pg_temp.encuesta('berta'), pg_temp.encuesta('ana'), 'Las alumnas del mismo curso comparten la encuesta del mes');

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000004');
INSERT INTO resultado VALUES ('dana', public.encuesta_alumna_en('2026-05-26'));
SELECT isnt(pg_temp.encuesta('dana'), pg_temp.encuesta('ana'), 'Cada curso tiene su propia encuesta');

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000005');
SELECT is(public.encuesta_alumna_en('2026-05-26'), NULL::jsonb, 'Una alumna retirada no recibe la encuesta');

SELECT pg_temp.como_sistema();
SELECT is(
  (SELECT count(*) FROM public.encuestas_satisfaccion WHERE instancia_curso_id = 'f2110000-0000-0000-0000-00000000000a'),
  1::bigint,
  'Abrir el portal varias veces no duplica la encuesta del mes'
);

-- =============================================================================
-- 3. Respuesta única y validada (US-41 E2 y E3)
-- =============================================================================
SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000001');
SELECT throws_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('ana'),
       pg_temp.respuestas('ana', ARRAY[NULL, 4, 3, NULL, 4, 4, 5, 3]), '2026-05-26') $$,
  '22023', 'Responde la pregunta 1.',
  'Las preguntas de escala son obligatorias'
);
SELECT throws_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('ana'),
       pg_temp.respuestas('ana', ARRAY[6, 4, 3, NULL, 4, 4, 5, 3]), '2026-05-26') $$,
  '22023', 'La pregunta 1 se responde de 1 a 5.',
  'La escala va de 1 a 5'
);
SELECT lives_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('ana'),
       pg_temp.respuestas('ana', ARRAY[5, 4, 3, NULL, 4, 4, 5, 3],
                          '{"1": "Me encantó trabajar en parejas", "9": "El torneo de Kahoot"}'::jsonb),
       '2026-05-26') $$,
  'La alumna responde, con «no aplica» en la pregunta 4 y comentarios opcionales'
);
SELECT throws_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('ana'),
       pg_temp.respuestas('ana', ARRAY[1, 1, 1, 1, 1, 1, 1, 1]), '2026-05-27') $$,
  '23505', 'Ya respondiste la encuesta de este mes. ¡Gracias!',
  'Solo se responde una vez por mes'
);
SELECT is(
  (public.encuesta_alumna_en('2026-05-27') ->> 'respondida')::boolean,
  true,
  'Respondida, el portal la marca completada (el banner se oculta)'
);

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000002');
SELECT throws_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('berta'),
       pg_temp.respuestas('berta', ARRAY[3, 3, 3, 3, 3, 3, 3, 3]), '2026-06-08') $$,
  '22023', 'La encuesta de este mes ya está cerrada.',
  'A los 14 días ya no se puede responder'
);
SELECT lives_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('berta'),
       pg_temp.respuestas('berta', ARRAY[3, 2, 5, 4, 3, 2, 4, 2], '{"10": "Más tiempo para practicar"}'::jsonb),
       '2026-06-01') $$,
  'Otra alumna del curso responde dentro del plazo'
);

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000004');
SELECT throws_ok(
  $$ SELECT public.responder_encuesta_en(pg_temp.encuesta('ana'),
       pg_temp.respuestas('ana', ARRAY[3, 3, 3, 3, 3, 3, 3, 3]), '2026-05-26') $$,
  '42501', 'Solo las alumnas del curso responden su encuesta.',
  'Una alumna de otro curso no responde la encuesta ajena'
);

-- =============================================================================
-- 4. Resultados agregados y sin identidad, solo para Gestión de la sede (US-42)
-- =============================================================================
SELECT pg_temp.actuar_como('92100000-0000-0000-0000-00000000000a');
SELECT is(
  (SELECT row(periodo, respuestas, inscritas)::text FROM public.periodos_encuesta('f2110000-0000-0000-0000-00000000000a')),
  row('2026-05', 2, 2)::text,
  'Gestión ve la encuesta del mes con 2 respuestas de 2 alumnas activas'
);
INSERT INTO resultado VALUES ('resultados', public.resultados_encuesta(pg_temp.encuesta('ana')));
SELECT is(
  (SELECT row((valor ->> 'participacion')::numeric, (valor ->> 'muestra_reducida')::boolean)::text
   FROM resultado WHERE clave = 'resultados'),
  row(100.0, true)::text,
  'Participación del 100 % y aviso de muestra reducida con menos de 5 respuestas (E3)'
);
SELECT is(
  (SELECT row((p ->> 'promedio')::numeric, p -> 'distribucion')::text
   FROM resultado, jsonb_array_elements(valor -> 'preguntas') p WHERE clave = 'resultados' AND (p ->> 'orden')::int = 1),
  row(4.00, '[0, 0, 1, 0, 1]'::jsonb)::text,
  'Promedio y distribución de 1 a 5 por pregunta (E1)'
);
SELECT is(
  (SELECT row((p ->> 'no_aplica')::int, (p ->> 'promedio')::numeric)::text
   FROM resultado, jsonb_array_elements(valor -> 'preguntas') p WHERE clave = 'resultados' AND (p ->> 'orden')::int = 4),
  row(1, 4.00)::text,
  '«No aplica» se cuenta aparte y no entra en el promedio'
);
SELECT is(
  (SELECT p -> 'comentarios'
   FROM resultado, jsonb_array_elements(valor -> 'preguntas') p WHERE clave = 'resultados' AND (p ->> 'orden')::int = 9),
  '["El torneo de Kahoot"]'::jsonb,
  'Los comentarios llegan solo como texto, sin nombre, RUT ni inscripción (E2)'
);

SELECT pg_temp.actuar_como('92100000-0000-0000-0000-00000000000b');
SELECT is(
  public.resultados_encuesta(pg_temp.encuesta('ana')) ->> 'code',
  '42501',
  'Gestión de otra sede no ve los resultados'
);
SELECT is(
  pg_temp.eventos_denegados('92100000-0000-0000-0000-00000000000b', 'resultados_encuesta'),
  1::bigint,
  'El intento queda registrado'
);

SELECT pg_temp.actuar_como('92100000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  public.resultados_encuesta(pg_temp.encuesta('ana')) ->> 'code',
  '42501',
  'La Directiva no ve los resultados: son solo del Equipo de Gestión'
);

SELECT pg_temp.actuar_como('72100000-0000-0000-0000-000000000001');
SELECT is_empty(
  $$ SELECT 1 FROM public.periodos_encuesta('f2110000-0000-0000-0000-00000000000a') $$,
  'La tutora no ve las encuestas'
);

SELECT pg_temp.actuar_como('52100000-0000-0000-0000-000000000001');
SELECT is(
  public.resultados_encuesta(pg_temp.encuesta('ana')) ->> 'code',
  '42501',
  'La alumna no ve los resultados del curso'
);

SELECT * FROM finish();
ROLLBACK;
