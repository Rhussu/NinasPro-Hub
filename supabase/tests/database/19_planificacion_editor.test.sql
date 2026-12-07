BEGIN;
SELECT plan(20);

-- =============================================================================
-- Editor de planificación (RF-13, migración 22)
-- Datos: un curso en la sede A con una clase pasada, una futura y una
-- suspendida, y un curso en la sede B. Gestión y una tutora de la sede A, una
-- tutora de la sede B y una alumna con cuenta inscrita en la sede A.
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

CREATE OR REPLACE FUNCTION pg_temp.clase(p_n int) RETURNS uuid
LANGUAGE sql AS $$ SELECT ('f1900000-0000-0000-0000-' || lpad(p_n::text, 12, '0'))::uuid; $$;

CREATE OR REPLACE FUNCTION pg_temp.recursos(p_n int) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.recursos_clase WHERE clase_id = pg_temp.clase(p_n);
$$;

CREATE OR REPLACE FUNCTION pg_temp.eventos_denegados(p_usuario uuid, p_recurso text) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.auditoria_seguridad
  WHERE evento = 'acceso_denegado' AND usuario_id = p_usuario AND detalle ->> 'recurso' = p_recurso;
$$;

-- Tema de la clase N tal como lo ve la alumna en su portal
CREATE OR REPLACE FUNCTION pg_temp.tema_en_portal(p_n int) RETURNS text
LANGUAGE sql AS $$
  SELECT s ->> 'tema' FROM jsonb_array_elements(public.portal_alumna() -> 'sesiones') s
  WHERE s ->> 'id' = pg_temp.clase(p_n)::text;
$$;

INSERT INTO public.sedes (id, nombre) VALUES
  ('f19a0000-0000-0000-0000-00000000000a', 'Sede Planificación A'),
  ('f19b0000-0000-0000-0000-00000000000b', 'Sede Planificación B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f19c0000-0000-0000-0000-000000000001', 'Curso Planificación', 'PLA');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f1910000-0000-0000-0000-00000000000a', 'f19c0000-0000-0000-0000-000000000001', 'f19a0000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 30),
  ('f1910000-0000-0000-0000-00000000000b', 'f19c0000-0000-0000-0000-000000000001', 'f19b0000-0000-0000-0000-00000000000b', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 30);
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado, motivo_suspension) VALUES
  (pg_temp.clase(1), 'f1910000-0000-0000-0000-00000000000a', 1, public.hoy_chile() - 7, 'programada', NULL),
  (pg_temp.clase(2), 'f1910000-0000-0000-0000-00000000000a', 2, public.hoy_chile() + 7, 'programada', NULL),
  (pg_temp.clase(3), 'f1910000-0000-0000-0000-00000000000a', 3, public.hoy_chile() + 14, 'suspendida', 'Feriado'),
  (pg_temp.clase(9), 'f1910000-0000-0000-0000-00000000000b', 1, public.hoy_chile() - 7, 'programada', NULL);

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('pla.gestion.a@ninaspro.cl', 'equipo_gestion', 'f19a0000-0000-0000-0000-00000000000a', '21.190.001-6', 'Gestión', 'A', NULL),
  ('pla.tutora.a@ninaspro.cl', 'tutora', 'f19a0000-0000-0000-0000-00000000000a', '21.190.002-4', 'Tutora', 'A', NULL),
  ('pla.tutora.b@ninaspro.cl', 'tutora', 'f19b0000-0000-0000-0000-00000000000b', '21.190.003-2', 'Tutora', 'B', NULL);
SELECT pg_temp.crear_usuario('91900000-0000-0000-0000-00000000000a', 'pla.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('71900000-0000-0000-0000-000000000001', 'pla.tutora.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('71900000-0000-0000-0000-000000000002', 'pla.tutora.b@ninaspro.cl');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f19d0000-0000-0000-0000-000000000001', 'Paula', 'Planificación', 'paula.pla@correo.cl', '+56 9 3333 1919', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a1900000-0000-0000-0000-000000000001', '27.190.001-5', 'Ana', 'Planificación', '2011-01-01', 'f19d0000-0000-0000-0000-000000000001');
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por)
VALUES ('a1900000-0000-0000-0000-000000000001', 'f19d0000-0000-0000-0000-000000000001', 'otorgada', 'otorgada', '91900000-0000-0000-0000-00000000000a');
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion) VALUES
  ('f1930000-0000-0000-0000-000000000001', 'a1900000-0000-0000-0000-000000000001', 'f1910000-0000-0000-0000-00000000000a', 'activa', public.hoy_chile() - 30);
INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('ana.pla@correo.cl', 'alumna', 'f19a0000-0000-0000-0000-00000000000a', 'a1900000-0000-0000-0000-000000000001', NULL);
SELECT pg_temp.crear_usuario('51900000-0000-0000-0000-000000000001', 'ana.pla@correo.cl');

-- =============================================================================
-- 1. Guardar: la tutora y Gestión de la sede
-- =============================================================================
SELECT pg_temp.actuar_como('71900000-0000-0000-0000-000000000001');
SELECT lives_ok(
  $$ SELECT public.guardar_planificacion_clase(
       pg_temp.clase(1), '  Variables en Python  ', 'Tipos de datos y asignación', false,
       '[{"titulo": "Diapositivas", "tipo": "slides", "url": "https://slides.ninaspro.cl/1"},
         {"titulo": "Colab", "tipo": "codigo", "url": "https://colab.research.google.com/x"}]'::jsonb) $$,
  'La tutora de la sede guarda la planificación con sus recursos'
);
SELECT is(
  (SELECT row(tema, descripcion, publicado, jsonb_array_length(recursos), recursos -> 0 ->> 'titulo')::text
   FROM public.planificacion_curso('f1910000-0000-0000-0000-00000000000a') WHERE clase_id = pg_temp.clase(1)),
  row('Variables en Python', 'Tipos de datos y asignación', false, 2, 'Diapositivas')::text,
  'planificacion_curso entrega el tema sin espacios, la descripción y los recursos en orden'
);
SELECT is(
  (SELECT count(*) FROM public.planificacion_curso('f1910000-0000-0000-0000-00000000000a')),
  3::bigint,
  'planificacion_curso entrega todas las clases del curso, también las que no tienen planificación'
);

SELECT pg_temp.actuar_como('51900000-0000-0000-0000-000000000001');
SELECT is(pg_temp.tema_en_portal(1), NULL::text, 'Un borrador no se muestra en el portal de la alumna');

SELECT pg_temp.actuar_como('91900000-0000-0000-0000-00000000000a');
SELECT lives_ok(
  $$ SELECT public.guardar_planificacion_clase(
       pg_temp.clase(1), 'Variables y tipos', NULL, true,
       '[{"titulo": "Colab", "tipo": "codigo", "url": "https://colab.research.google.com/x"}]'::jsonb) $$,
  'Gestión de la sede edita y publica la planificación'
);
SELECT is(pg_temp.recursos(1), 1::bigint, 'Los recursos se reemplazan por la lista nueva');

SELECT pg_temp.actuar_como('51900000-0000-0000-0000-000000000001');
SELECT is(pg_temp.tema_en_portal(1), 'Variables y tipos', 'Publicada, la alumna ve el tema en su portal');

SELECT pg_temp.actuar_como('71900000-0000-0000-0000-000000000001');
SELECT lives_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(2), 'Condicionales', NULL, false, '[]'::jsonb) $$,
  'Se planifica una clase futura'
);

-- =============================================================================
-- 2. Validaciones
-- =============================================================================
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(1), 'Tema', NULL, true,
       '[{"titulo": "Inseguro", "tipo": "slides", "url": "http://slides.ninaspro.cl/1"}]'::jsonb) $$,
  '22023', 'El enlace «Inseguro» debe empezar con https:// (solo enlaces seguros).',
  'Un enlace http se rechaza'
);
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(1), 'Tema', NULL, true,
       '[{"titulo": "Raro", "tipo": "podcast", "url": "https://x.cl/1"}]'::jsonb) $$,
  '22023', 'Tipo de recurso desconocido: podcast.',
  'Un tipo de recurso fuera de la lista se rechaza'
);
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(1), '   ', NULL, true, '[]'::jsonb) $$,
  '22023', 'Escribe el tema de la clase.',
  'El tema es obligatorio'
);
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(3), 'Tema', NULL, true, '[]'::jsonb) $$,
  '22023', 'La clase está suspendida: no lleva planificación.',
  'Una clase suspendida no lleva planificación'
);

-- =============================================================================
-- 3. Permisos
-- =============================================================================
SELECT pg_temp.actuar_como('71900000-0000-0000-0000-000000000002');
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(1), 'Otra sede', NULL, true, '[]'::jsonb) $$,
  '42501', 'Solo las tutoras y el Equipo de Gestión de la sede editan la planificación.',
  'Una tutora de otra sede no edita la planificación'
);
SELECT is_empty(
  $$ SELECT 1 FROM public.planificacion_curso('f1910000-0000-0000-0000-00000000000a') $$,
  'Una tutora de otra sede no lee el editor del curso'
);
SELECT is(
  pg_temp.eventos_denegados('71900000-0000-0000-0000-000000000002', 'planificacion_curso'),
  1::bigint,
  'La lectura denegada queda registrada'
);
SELECT throws_ok(
  $$ SELECT public.eliminar_planificacion_clase(pg_temp.clase(1)) $$,
  '42501', NULL,
  'Una tutora de otra sede no elimina la planificación'
);

SELECT pg_temp.actuar_como('51900000-0000-0000-0000-000000000001');
SELECT throws_ok(
  $$ SELECT public.guardar_planificacion_clase(pg_temp.clase(1), 'Alumna', NULL, true, '[]'::jsonb) $$,
  '42501', NULL,
  'La alumna no edita la planificación'
);

-- =============================================================================
-- 4. Auditoría y eliminación
-- =============================================================================
SELECT pg_temp.como_sistema();
SELECT ok(
  (SELECT count(*) > 0 FROM public.auditoria_cambios_datos
   WHERE tabla_afectada = 'planificacion_clases' AND ejecutado_por = '71900000-0000-0000-0000-000000000001'),
  'El cambio de planificación queda en la auditoría con su autora (RF-12)'
);

SELECT pg_temp.actuar_como('91900000-0000-0000-0000-00000000000a');
SELECT lives_ok(
  $$ SELECT public.eliminar_planificacion_clase(pg_temp.clase(1)) $$,
  'Gestión de la sede elimina la planificación de una clase'
);
SELECT is(
  (SELECT row(tema, jsonb_array_length(recursos))::text
   FROM public.planificacion_curso('f1910000-0000-0000-0000-00000000000a') WHERE clase_id = pg_temp.clase(1)),
  row(NULL::text, 0)::text,
  'Al eliminarla, la clase queda sin tema ni recursos'
);

SELECT * FROM finish();
ROLLBACK;
