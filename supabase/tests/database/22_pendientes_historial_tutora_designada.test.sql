BEGIN;
SELECT plan(30);

-- =============================================================================
-- Migración 26: pendientes de consentimiento para Gestión (RF-4 E1, TC-06),
-- historial del portal de la alumna (RF-14 A4/E2/E3, TC-17) y tutora designada
-- para la asistencia del equipo (RF-24, TC-10).
--
-- Sede A: un curso cerrado (hace ~10 meses) y uno vigente con clases hace 3, 2
-- y 1 semanas (la de hace 2 semanas, suspendida) y otra en una semana. Sede B:
-- un curso vigente con dos clases pasadas.
--   Ana    egresada del curso cerrado (P P A P, 30 ejercicios, un 1er lugar) y activa en el vigente
--   Berta  retirada del curso vigente, sin otros cursos
--   Carla  preinscrita hace 30 días sin autorización: 2 sesiones (la suspendida no cuenta)
--   Dora   preinscrita hace 16 días: 1 sesión, aún no es pendiente
--   Elena  preinscrita en la sede B con la autorización de datos no otorgada
-- =============================================================================
-- La Directiva opera con segundo factor (aal2, migración 10)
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

INSERT INTO public.sedes (id, nombre) VALUES
  ('f7a00000-0000-0000-0000-00000000000a', 'Sede Historial A'),
  ('f7b00000-0000-0000-0000-00000000000b', 'Sede Historial B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f7c00000-0000-0000-0000-000000000001', 'Curso Historial', 'HIS');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f7100000-0000-0000-0000-000000000001', 'f7c00000-0000-0000-0000-000000000001', 'f7a00000-0000-0000-0000-00000000000a', '2025-2', public.hoy_chile() - 320, public.hoy_chile() - 280),
  ('f7100000-0000-0000-0000-00000000000a', 'f7c00000-0000-0000-0000-000000000001', 'f7a00000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile() - 60, public.hoy_chile() + 30),
  ('f7100000-0000-0000-0000-00000000000b', 'f7c00000-0000-0000-0000-000000000001', 'f7b00000-0000-0000-0000-00000000000b', '2026-2', public.hoy_chile() - 60, public.hoy_chile() + 30);

-- Curso cerrado: 4 clases realizadas
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado)
SELECT ('f7200000-0000-0000-0000-00000000000' || n)::uuid, 'f7100000-0000-0000-0000-000000000001', n,
       public.hoy_chile() - 320 + 7 * n, 'realizada'
FROM generate_series(1, 4) AS n;
-- Curso vigente de la sede A: hace 3, 2 (suspendida) y 1 semana, y en una semana
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado, motivo_suspension) VALUES
  ('f7210000-0000-0000-0000-000000000001', 'f7100000-0000-0000-0000-00000000000a', 1, public.hoy_chile() - 21, 'programada', NULL),
  ('f7210000-0000-0000-0000-000000000002', 'f7100000-0000-0000-0000-00000000000a', 2, public.hoy_chile() - 14, 'suspendida', 'Paro'),
  ('f7210000-0000-0000-0000-000000000003', 'f7100000-0000-0000-0000-00000000000a', 3, public.hoy_chile() - 7, 'programada', NULL),
  ('f7210000-0000-0000-0000-000000000004', 'f7100000-0000-0000-0000-00000000000a', 4, public.hoy_chile() + 7, 'programada', NULL),
  ('f7220000-0000-0000-0000-000000000001', 'f7100000-0000-0000-0000-00000000000b', 1, public.hoy_chile() - 14, 'programada', NULL),
  ('f7220000-0000-0000-0000-000000000002', 'f7100000-0000-0000-0000-00000000000b', 2, public.hoy_chile() - 7, 'programada', NULL);

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('his.directiva@ninaspro.cl', 'directorio', NULL, '21.170.001-8', 'Directiva', 'Historial', NULL),
  ('his.gestion.a@ninaspro.cl', 'equipo_gestion', 'f7a00000-0000-0000-0000-00000000000a', '21.170.002-6', 'Gestión', 'A', NULL),
  ('his.gestion.b@ninaspro.cl', 'equipo_gestion', 'f7b00000-0000-0000-0000-00000000000b', '21.170.003-4', 'Gestión', 'B', NULL),
  ('his.tutora.a@ninaspro.cl', 'tutora', 'f7a00000-0000-0000-0000-00000000000a', '21.170.004-2', 'Tutora', 'A', NULL);
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000d', 'his.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000a', 'his.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000b', 'his.gestion.b@ninaspro.cl');
SELECT pg_temp.crear_usuario('77000000-0000-0000-0000-000000000001', 'his.tutora.a@ninaspro.cl');
INSERT INTO public.voluntarios_detalle (perfil_id, fecha_ingreso, declaracion_adhesion_firmada) VALUES
  ('97000000-0000-0000-0000-00000000000a', '2025-03-01', true),
  ('77000000-0000-0000-0000-000000000001', '2025-03-01', true);
INSERT INTO public.tutores_instancia (instancia_curso_id, tutor_id, asignado_por) VALUES
  ('f7100000-0000-0000-0000-00000000000a', '97000000-0000-0000-0000-00000000000a', '97000000-0000-0000-0000-00000000000d'),
  ('f7100000-0000-0000-0000-00000000000a', '77000000-0000-0000-0000-000000000001', '97000000-0000-0000-0000-00000000000d');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f7d00000-0000-0000-0000-000000000001', 'Rosa', 'Apoderada', 'rosa.his@correo.cl', '+56 9 4444 1111', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a7000000-0000-0000-0000-000000000001', '27.170.001-7', 'Ana', 'Historial', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000002', '27.170.002-5', 'Berta', 'Historial', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000003', '27.170.003-3', 'Carla', 'Pendiente', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000004', '27.170.004-1', 'Dora', 'Reciente', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000005', '27.170.005-K', 'Elena', 'Otra Sede', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001');
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por) VALUES
  ('a7000000-0000-0000-0000-000000000001', 'f7d00000-0000-0000-0000-000000000001', 'otorgada', 'otorgada', '97000000-0000-0000-0000-00000000000d'),
  ('a7000000-0000-0000-0000-000000000002', 'f7d00000-0000-0000-0000-000000000001', 'otorgada', 'otorgada', '97000000-0000-0000-0000-00000000000d'),
  ('a7000000-0000-0000-0000-000000000005', 'f7d00000-0000-0000-0000-000000000001', 'no_otorgada', 'no_otorgada', '97000000-0000-0000-0000-00000000000d');
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion, fecha_retiro, motivo_retiro) VALUES
  ('f7300000-0000-0000-0000-000000000010', 'a7000000-0000-0000-0000-000000000001', 'f7100000-0000-0000-0000-000000000001', 'egresada', public.hoy_chile() - 320, NULL, NULL),
  ('f7300000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', 'f7100000-0000-0000-0000-00000000000a', 'activa', public.hoy_chile() - 60, NULL, NULL),
  ('f7300000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000002', 'f7100000-0000-0000-0000-00000000000a', 'retirada', public.hoy_chile() - 60, public.hoy_chile() - 10, 'Cambio de horario escolar'),
  ('f7300000-0000-0000-0000-000000000003', 'a7000000-0000-0000-0000-000000000003', 'f7100000-0000-0000-0000-00000000000a', 'preinscrita', public.hoy_chile() - 30, NULL, NULL),
  ('f7300000-0000-0000-0000-000000000004', 'a7000000-0000-0000-0000-000000000004', 'f7100000-0000-0000-0000-00000000000a', 'preinscrita', public.hoy_chile() - 16, NULL, NULL),
  ('f7300000-0000-0000-0000-000000000005', 'a7000000-0000-0000-0000-000000000005', 'f7100000-0000-0000-0000-00000000000b', 'preinscrita', public.hoy_chile() - 30, NULL, NULL);

-- Lo que Ana hizo en el curso cerrado: P P A P, 30 ejercicios y un primer lugar
INSERT INTO public.asistencia_alumnas (clase_id, inscripcion_id, estado, registrado_por)
SELECT ('f7200000-0000-0000-0000-00000000000' || n)::uuid, 'f7300000-0000-0000-0000-000000000010',
       CASE WHEN n = 3 THEN 'ausente' ELSE 'presente' END::public.estado_asistencia, '97000000-0000-0000-0000-00000000000d'
FROM generate_series(1, 4) AS n;
INSERT INTO public.participacion_clase (clase_id, inscripcion_id, ejercicios_completados, participo_activa, podio_kahoot, registrado_por) VALUES
  ('f7200000-0000-0000-0000-000000000001', 'f7300000-0000-0000-0000-000000000010', 30, true, 1, '97000000-0000-0000-0000-00000000000d');

INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('ana.his@correo.cl', 'alumna', 'f7a00000-0000-0000-0000-00000000000a', 'a7000000-0000-0000-0000-000000000001', NULL),
  ('berta.his@correo.cl', 'alumna', 'f7a00000-0000-0000-0000-00000000000a', 'a7000000-0000-0000-0000-000000000002', NULL);
SELECT pg_temp.crear_usuario('57000000-0000-0000-0000-000000000001', 'ana.his@correo.cl');
SELECT pg_temp.crear_usuario('57000000-0000-0000-0000-000000000002', 'berta.his@correo.cl');

-- Rol con el pase de lista de tutoras (lo administra la Directiva)
INSERT INTO public.rol_tarea_tutor (id, codigo, nombre, pasa_lista_tutoras) VALUES
  ('f7e00000-0000-0000-0000-000000000001', 'his_lista_equipo', 'Lista del equipo (historial)', true),
  ('f7e00000-0000-0000-0000-000000000002', 'his_recepcion', 'Recepción (historial)', false);

-- =============================================================================
-- 1. Pendientes de consentimiento para Gestión (RF-4 E1, TC-06)
-- =============================================================================
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT is(
  (SELECT string_agg(nombres, ',' ORDER BY nombres) FROM public.consentimientos_pendientes()),
  'Carla',
  'Gestión ve las preinscritas de su sede con 2 o más sesiones sin consentimiento'
);
SELECT is(
  (SELECT sesiones_transcurridas FROM public.consentimientos_pendientes()),
  2,
  'Las sesiones se cuentan desde la inscripción y la suspendida no cuenta'
);
SELECT is(
  (SELECT tratamiento_datos::text || ' · ' || apoderado_nombre || ' · ' || apoderado_telefono FROM public.consentimientos_pendientes()),
  'pendiente · Rosa Apoderada · +56 9 4444 1111',
  'Trae el estado de la autorización y el contacto de la apoderada para regularizar'
);
SELECT ok(
  NOT EXISTS (SELECT 1 FROM public.consentimientos_pendientes() WHERE nombres = 'Dora'),
  'Con una sola sesión transcurrida la alumna aún no es pendiente'
);

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000b');
SELECT is(
  (SELECT string_agg(nombres || ':' || tratamiento_datos, ',') FROM public.consentimientos_pendientes()),
  'Elena:no_otorgada',
  'Gestión de otra sede ve solo las suyas, también con la autorización no otorgada'
);

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  (SELECT count(*)::int FROM public.consentimientos_pendientes()
   WHERE sede_id IN ('f7a00000-0000-0000-0000-00000000000a', 'f7b00000-0000-0000-0000-00000000000b')),
  2,
  'La Directiva ve las pendientes de todas las sedes (aquí, las dos de la prueba; el seed suma otras)'
);
SELECT is(
  (SELECT regularizacion_urgente FROM public.nomina_alumnas WHERE inscripcion_id = 'f7300000-0000-0000-0000-000000000003'),
  true,
  'La nómina de la Directiva destaca a la misma alumna (US-11 E3)'
);

SELECT pg_temp.actuar_como('77000000-0000-0000-0000-000000000001');
SELECT is((SELECT count(*)::int FROM public.consentimientos_pendientes()), 0, 'La tutora no ve la lista de pendientes');
SELECT pg_temp.como_sistema();
SELECT is(
  pg_temp.eventos_denegados('77000000-0000-0000-0000-000000000001', 'consentimientos_pendientes'),
  1::bigint,
  'El intento de la tutora queda en la auditoría de seguridad'
);

SELECT pg_temp.actuar_como('57000000-0000-0000-0000-000000000001');
SELECT is((SELECT count(*)::int FROM public.consentimientos_pendientes()), 0, 'La alumna no ve la lista de pendientes');

-- La Directiva registra el consentimiento: la matrícula se activa y sale de la lista
SELECT pg_temp.como_sistema();
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por)
VALUES ('a7000000-0000-0000-0000-000000000003', 'f7d00000-0000-0000-0000-000000000001', 'otorgada', 'no_otorgada', '97000000-0000-0000-0000-00000000000d');
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT is(
  (SELECT count(*)::int FROM public.consentimientos_pendientes()),
  0,
  'Al otorgar el consentimiento la matrícula pasa a activa y sale de la lista'
);

-- =============================================================================
-- 2. Historial del portal de la alumna (RF-14 A4, E2, E3, TC-17)
-- =============================================================================
SELECT pg_temp.actuar_como('57000000-0000-0000-0000-000000000001');
INSERT INTO resultado VALUES ('ana', public.portal_alumna());
SELECT pg_temp.actuar_como('57000000-0000-0000-0000-000000000002');
INSERT INTO resultado VALUES ('berta', public.portal_alumna());
SELECT pg_temp.como_sistema();

SELECT is(
  (SELECT valor #>> '{curso,instancia_id}' FROM resultado WHERE clave = 'ana'),
  'f7100000-0000-0000-0000-00000000000a',
  'El portal abre en el curso vigente'
);
SELECT is(
  (SELECT (valor #>> '{inscripcion,solo_lectura}') FROM resultado WHERE clave = 'ana'),
  'false',
  'El curso vigente con matrícula activa no es de solo lectura'
);
SELECT is(
  (SELECT jsonb_array_length(valor -> 'historial') FROM resultado WHERE clave = 'ana'),
  1,
  'El historial trae el curso anterior'
);
SELECT is(
  (SELECT h #>> '{curso,instancia_id}' FROM resultado, jsonb_array_elements(valor -> 'historial') h WHERE clave = 'ana'),
  'f7100000-0000-0000-0000-000000000001',
  'El curso del historial es el cerrado'
);
SELECT is(
  (SELECT concat_ws(' ', h #>> '{inscripcion,estado}', h #>> '{inscripcion,periodo_cerrado}', h #>> '{inscripcion,solo_lectura}')
   FROM resultado, jsonb_array_elements(valor -> 'historial') h WHERE clave = 'ana'),
  'egresada true true',
  'Un curso de un período anterior se ve en solo lectura (A4)'
);
SELECT is(
  (SELECT concat_ws(' ', h #>> '{asistencia,presentes}', h #>> '{asistencia,realizadas}', h #>> '{asistencia,porcentaje}', h #>> '{asistencia,umbral}')
   FROM resultado, jsonb_array_elements(valor -> 'historial') h WHERE clave = 'ana'),
  '3 4 75.0 80',
  'Muestra su porcentaje final y la meta de ese curso'
);
SELECT is(
  (SELECT (SELECT string_agg(s ->> 'asistencia', ',' ORDER BY (s ->> 'numero_sesion')::int) FROM jsonb_array_elements(h -> 'sesiones') s)
   FROM resultado, jsonb_array_elements(valor -> 'historial') h WHERE clave = 'ana'),
  'presente,presente,ausente,presente',
  'Muestra la asistencia de cada clase de ese período'
);
SELECT is(
  (SELECT concat_ws(' ', h #>> '{ejercicios,total}', h #>> '{podios,primero}')
   FROM resultado, jsonb_array_elements(valor -> 'historial') h WHERE clave = 'ana'),
  '30 1',
  'Y la participación que tuvo: ejercicios y podios'
);
SELECT is(
  (SELECT valor #>> '{asistencia,realizadas}' FROM resultado WHERE clave = 'ana'),
  '0',
  'Lo del curso anterior no se mezcla con el vigente'
);
SELECT is(
  (SELECT concat_ws(' ', valor #>> '{inscripcion,estado}', valor #>> '{inscripcion,solo_lectura}') FROM resultado WHERE clave = 'berta'),
  'retirada true',
  'La alumna retirada conserva la lectura de su curso (E2)'
);
SELECT is(
  (SELECT valor -> 'historial' FROM resultado WHERE clave = 'berta'),
  '[]'::jsonb,
  'Sin cursos anteriores el historial viene vacío (E3)'
);
SELECT pg_temp.actuar_como('57000000-0000-0000-0000-000000000001');
SELECT is(
  public.portal_alumna('a7000000-0000-0000-0000-000000000002') ->> 'code',
  '42501',
  'Con el id de otra alumna el portal sigue respondiendo 403 (E1)'
);

-- =============================================================================
-- 3. Tutora designada para la asistencia del equipo (RF-24, TC-10)
-- =============================================================================
SELECT pg_temp.como_sistema();
SELECT is(
  (SELECT pasa_lista_tutoras FROM public.rol_tarea_tutor WHERE codigo = 'registro_asistencia'),
  true,
  'El rol "Registro de asistencia" del catálogo lleva el pase de lista de tutoras'
);

SELECT pg_temp.actuar_como('77000000-0000-0000-0000-000000000001');
SELECT throws_ok(
  $$ SELECT public.guardar_asistencia_tutores('f7210000-0000-0000-0000-000000000003', jsonb_build_array(
       jsonb_build_object('tutor_id', '77000000-0000-0000-0000-000000000001', 'estado', 'presente'))) $$,
  '42501', 'Solo la tutora designada para esta clase o el Equipo de Gestión pasan la lista de tutoras.',
  'Sin el rol designado, la tutora no pasa la lista del equipo'
);

-- Gestión le asigna un rol sin pase de lista y luego el designado
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT public.guardar_roles_tutora('f7210000-0000-0000-0000-000000000003', '77000000-0000-0000-0000-000000000001',
                                   ARRAY['f7e00000-0000-0000-0000-000000000002']::uuid[]);
SELECT pg_temp.actuar_como('77000000-0000-0000-0000-000000000001');
SELECT ok(NOT public.puede_pasar_lista_tutoras('f7210000-0000-0000-0000-000000000003'),
  'Un rol sin pase de lista no la designa');

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT public.guardar_roles_tutora('f7210000-0000-0000-0000-000000000003', '77000000-0000-0000-0000-000000000001',
                                   ARRAY['f7e00000-0000-0000-0000-000000000001', 'f7e00000-0000-0000-0000-000000000002']::uuid[]);
SELECT pg_temp.actuar_como('77000000-0000-0000-0000-000000000001');
SELECT is(
  (public.guardar_asistencia_tutores('f7210000-0000-0000-0000-000000000003', jsonb_build_array(
     jsonb_build_object('tutor_id', '77000000-0000-0000-0000-000000000001', 'estado', 'presente'),
     jsonb_build_object('tutor_id', '97000000-0000-0000-0000-00000000000a', 'estado', 'ausente'))) ->> 'guardados')::int,
  2,
  'La tutora designada pasa la lista del equipo de su clase'
);
SELECT ok(NOT public.puede_pasar_lista_tutoras('f7210000-0000-0000-0000-000000000001'),
  'La designación vale solo para la clase en que tiene el rol');

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT ok(public.puede_pasar_lista_tutoras('f7210000-0000-0000-0000-000000000001'),
  'Gestión de la sede pasa o corrige cualquier lista de tutoras (US-33 E3)');
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000b');
SELECT ok(NOT public.puede_pasar_lista_tutoras('f7210000-0000-0000-0000-000000000003'),
  'Gestión de otra sede no pasa la lista');

SELECT * FROM finish();
ROLLBACK;
