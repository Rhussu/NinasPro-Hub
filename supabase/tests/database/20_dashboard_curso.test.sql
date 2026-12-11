BEGIN;
SELECT plan(17);

-- =============================================================================
-- Dashboard por curso de la Directiva (RF-10, migración 23)
-- Datos: un curso en la sede A con 4 clases realizadas (hace 4 a 1 semanas),
-- una suspendida y una futura, y tres alumnas. Asistencia (P = presente,
-- A = ausente):
--   clase   1 2 3 4
--   Ana     P P P P   -> 100 %
--   Berta   P A A A   ->  25 %, bajo la meta (80 %) y con alerta
--   Carla   P P A P   ->  75 %, bajo la meta (80 %)
-- Ninguna clase tiene foto: las 4 realizadas están pendientes (> 48 h).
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

CREATE OR REPLACE FUNCTION pg_temp.crear_usuario(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo);
$$;

CREATE OR REPLACE FUNCTION pg_temp.clase(p_n int) RETURNS uuid
LANGUAGE sql AS $$ SELECT ('f2000000-0000-0000-0000-' || lpad(p_n::text, 12, '0'))::uuid; $$;

CREATE OR REPLACE FUNCTION pg_temp.insc(p_n int) RETURNS uuid
LANGUAGE sql AS $$ SELECT ('f2030000-0000-0000-0000-00000000000' || p_n)::uuid; $$;

CREATE OR REPLACE FUNCTION pg_temp.lista(p_pares text[]) RETURNS jsonb
LANGUAGE sql AS $$
  SELECT jsonb_agg(jsonb_build_object('inscripcion_id', pg_temp.insc(p[1]::int), 'estado', p[2]))
  FROM (SELECT string_to_array(x, ':') AS p FROM unnest(p_pares) AS x) AS pares;
$$;

CREATE OR REPLACE FUNCTION pg_temp.eventos_denegados(p_usuario uuid, p_recurso text) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.auditoria_seguridad
  WHERE evento = 'acceso_denegado' AND usuario_id = p_usuario AND detalle ->> 'recurso' = p_recurso;
$$;

CREATE TEMP TABLE resultado (clave text PRIMARY KEY, valor jsonb);
GRANT ALL ON resultado TO authenticated;

INSERT INTO public.sedes (id, nombre) VALUES ('f20a0000-0000-0000-0000-00000000000a', 'Sede Dashboard A');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f20c0000-0000-0000-0000-000000000001', 'Curso Dashboard', 'DSH');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f2010000-0000-0000-0000-00000000000a', 'f20c0000-0000-0000-0000-000000000001', 'f20a0000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile() - 35, public.hoy_chile() + 21);
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado, motivo_suspension)
SELECT pg_temp.clase(n), 'f2010000-0000-0000-0000-00000000000a', n, public.hoy_chile() - 7 * (5 - n), 'programada', NULL
FROM generate_series(1, 4) AS n;
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado, motivo_suspension) VALUES
  (pg_temp.clase(5), 'f2010000-0000-0000-0000-00000000000a', 5, public.hoy_chile() + 7, 'suspendida', 'Feriado'),
  (pg_temp.clase(6), 'f2010000-0000-0000-0000-00000000000a', 6, public.hoy_chile() + 14, 'programada', NULL);

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('dsh.directiva@ninaspro.cl', 'directorio', NULL, '21.200.001-9', 'Directiva', 'Dashboard', NULL),
  ('dsh.gestion.a@ninaspro.cl', 'equipo_gestion', 'f20a0000-0000-0000-0000-00000000000a', '21.200.002-7', 'Gestión', 'A', NULL),
  ('dsh.tutora.a@ninaspro.cl', 'tutora', 'f20a0000-0000-0000-0000-00000000000a', '21.200.003-5', 'Tutora', 'A', NULL);
SELECT pg_temp.crear_usuario('92000000-0000-0000-0000-00000000000d', 'dsh.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('92000000-0000-0000-0000-00000000000a', 'dsh.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('72000000-0000-0000-0000-000000000001', 'dsh.tutora.a@ninaspro.cl');
INSERT INTO public.voluntarios_detalle (perfil_id, fecha_ingreso, declaracion_adhesion_firmada) VALUES
  ('72000000-0000-0000-0000-000000000001', '2025-03-01', true);
INSERT INTO public.tutores_instancia (instancia_curso_id, tutor_id, asignado_por) VALUES
  ('f2010000-0000-0000-0000-00000000000a', '72000000-0000-0000-0000-000000000001', '92000000-0000-0000-0000-00000000000d');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f20d0000-0000-0000-0000-000000000001', 'Paula', 'Dashboard', 'paula.dsh@correo.cl', '+56 9 3333 2020', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a2000000-0000-0000-0000-000000000001', '27.200.001-8', 'Ana', 'Dashboard', '2011-01-01', 'f20d0000-0000-0000-0000-000000000001'),
  ('a2000000-0000-0000-0000-000000000002', '27.200.002-6', 'Berta', 'Dashboard', '2011-01-01', 'f20d0000-0000-0000-0000-000000000001'),
  ('a2000000-0000-0000-0000-000000000003', '27.200.003-4', 'Carla', 'Dashboard', '2011-01-01', 'f20d0000-0000-0000-0000-000000000001');
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por)
SELECT id, 'f20d0000-0000-0000-0000-000000000001', 'otorgada', 'otorgada', '92000000-0000-0000-0000-00000000000d'
FROM public.alumnas WHERE id::text LIKE 'a2000000-%';
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion)
SELECT pg_temp.insc(n), ('a2000000-0000-0000-0000-00000000000' || n)::uuid, 'f2010000-0000-0000-0000-00000000000a', 'activa', public.hoy_chile() - 35
FROM generate_series(1, 3) AS n;

SELECT pg_temp.actuar_como('72000000-0000-0000-0000-000000000001');
SELECT public.guardar_asistencia_clase(pg_temp.clase(1), pg_temp.lista(ARRAY['1:presente', '2:presente', '3:presente']));
SELECT public.guardar_asistencia_clase(pg_temp.clase(2), pg_temp.lista(ARRAY['1:presente', '2:ausente', '3:presente']));
SELECT public.guardar_asistencia_clase(pg_temp.clase(3), pg_temp.lista(ARRAY['1:presente', '2:ausente', '3:ausente']));
SELECT public.guardar_asistencia_clase(pg_temp.clase(4), pg_temp.lista(ARRAY['1:presente', '2:ausente', '3:presente']));

-- =============================================================================
-- 1. La Directiva ve el detalle del curso
-- =============================================================================
SELECT pg_temp.actuar_como('92000000-0000-0000-0000-00000000000d', 'aal2');
INSERT INTO resultado VALUES ('dashboard', public.dashboard_curso('f2010000-0000-0000-0000-00000000000a'));

SELECT is(
  (SELECT row(valor #>> '{curso,sede_nombre}', valor #>> '{curso,codigo}', valor #> '{curso,tutoras}')::text
   FROM resultado WHERE clave = 'dashboard'),
  row('Sede Dashboard A', 'DSH', '["Tutora A"]'::jsonb)::text,
  'El encabezado trae el curso, la sede y las tutoras'
);
SELECT is(
  (SELECT valor -> 'alumnas' FROM resultado WHERE clave = 'dashboard'),
  '{"activas": 3, "preinscritas": 0, "retiradas": 0, "egresadas": 0}'::jsonb,
  'Cuenta las alumnas por estado de inscripción'
);
SELECT is(
  (SELECT valor -> 'sesiones' FROM resultado WHERE clave = 'dashboard'),
  '{"total": 5, "realizadas": 4, "programadas": 1, "suspendidas": 1, "sin_registro": 0}'::jsonb,
  'Cuenta las sesiones: la suspendida no entra en el total'
);
SELECT is(
  (SELECT (valor ->> 'asistencia_promedio')::numeric FROM resultado WHERE clave = 'dashboard'),
  66.7,
  'Asistencia promedio: presentes sobre registros de las clases realizadas (8 de 12)'
);
SELECT is(
  (SELECT row(jsonb_array_length(valor -> 'clases'), valor #>> '{clases,1,presentes}', valor #>> '{clases,1,ausentes}')::text
   FROM resultado WHERE clave = 'dashboard'),
  row(6, '2', '1')::text,
  'La serie trae todas las clases con sus presentes y ausentes'
);
SELECT is(
  (SELECT row(jsonb_array_length(valor -> 'bajo_meta'), valor #>> '{bajo_meta,0,nombre}',
              (valor #>> '{bajo_meta,0,porcentaje}')::numeric, (valor #>> '{bajo_meta,0,umbral}')::int,
              (valor #>> '{bajo_meta,0,alerta_activa}')::boolean)::text
   FROM resultado WHERE clave = 'dashboard'),
  row(2, 'Berta Dashboard', 25.0, 80, true)::text,
  'Berta (25 %) y Carla (75 %) están bajo la meta del 80 %; Berta, la más baja, va primero con su alerta activa'
);
SELECT is(
  (SELECT jsonb_array_length(valor -> 'fotos_pendientes') FROM resultado WHERE clave = 'dashboard'),
  4,
  'Las 4 clases realizadas sin foto hace más de 48 h figuran como pendientes'
);

-- =============================================================================
-- 2. Indicadores por curso (tabla del dashboard nacional)
-- =============================================================================
SELECT is(
  (SELECT row(vigente, alumnas_activas, asistencia_promedio, sesiones_realizadas, sesiones_totales,
              alumnas_bajo_meta, fotos_pendientes)::text
   FROM public.resumen_cursos('f20a0000-0000-0000-0000-00000000000a')),
  row(true, 3, 66.7, 4, 5, 2, 4)::text,
  'resumen_cursos entrega los indicadores del curso de la sede'
);
SELECT is(
  (SELECT count(*) FROM public.resumen_cursos() WHERE instancia_id = 'f2010000-0000-0000-0000-00000000000a'),
  1::bigint,
  'Sin sede, resumen_cursos incluye los cursos de todas las sedes'
);

-- Gráfico «Asistencia por clase», vista «Por curso»: solo instancias activas
SELECT is(
  (SELECT row(count(*), sum(total), min(presentes), bool_and(vigente), min(periodo))::text
   FROM public.asistencia_por_curso() WHERE instancia_id = 'f2010000-0000-0000-0000-00000000000a'),
  row(4, 12, 1, true, '2026-2')::text,
  'asistencia_por_curso trae una fila por clase realizada, con su período y si el curso está vigente'
);
RESET role;
UPDATE public.instancias_curso SET activo = false WHERE id = 'f2010000-0000-0000-0000-00000000000a';
SELECT pg_temp.actuar_como('92000000-0000-0000-0000-00000000000d', 'aal2');
SELECT is_empty(
  $$ SELECT 1 FROM public.asistencia_por_curso() WHERE instancia_id = 'f2010000-0000-0000-0000-00000000000a' $$,
  'Una instancia inactiva no aparece en el gráfico por curso'
);
RESET role;
UPDATE public.instancias_curso SET activo = true WHERE id = 'f2010000-0000-0000-0000-00000000000a';

-- =============================================================================
-- 3. Solo la Directiva
-- =============================================================================
SELECT pg_temp.actuar_como('92000000-0000-0000-0000-00000000000a');
SELECT is(
  public.dashboard_curso('f2010000-0000-0000-0000-00000000000a') ->> 'code',
  '42501',
  'Gestión de la sede no abre el dashboard por curso'
);
SELECT is(
  pg_temp.eventos_denegados('92000000-0000-0000-0000-00000000000a', 'dashboard_curso'),
  1::bigint,
  'El intento queda registrado'
);
SELECT is_empty(
  $$ SELECT 1 FROM public.resumen_cursos() $$,
  'Gestión no lee los indicadores por curso'
);

SELECT pg_temp.actuar_como('72000000-0000-0000-0000-000000000001');
SELECT is(
  public.dashboard_curso('f2010000-0000-0000-0000-00000000000a') ->> 'code',
  '42501',
  'La tutora no abre el dashboard por curso'
);

SELECT pg_temp.actuar_como('92000000-0000-0000-0000-00000000000d', 'aal1');
SELECT is(
  public.dashboard_curso('f2010000-0000-0000-0000-00000000000a') ->> 'code',
  '42501',
  'La Directiva sin segundo factor no abre el dashboard'
);

SELECT pg_temp.actuar_como('92000000-0000-0000-0000-00000000000d', 'aal2');
SELECT throws_ok(
  $$ SELECT public.dashboard_curso('00000000-0000-0000-0000-000000000000') $$,
  '22023', 'El curso no existe.',
  'Un curso inexistente se informa'
);

SELECT * FROM finish();
ROLLBACK;
