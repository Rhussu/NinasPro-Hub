BEGIN;
SELECT plan(19);

-- =============================================================================
-- Auditoría de las consultas de fichas (RF-12, migración 22).
-- Datos: una alumna en la sede A (Ana, con cuenta) y otra en la sede B; Gestión
-- en cada sede, una tutora de la sede A y la Directiva.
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

-- Consultas registradas de la ficha de la alumna
CREATE OR REPLACE FUNCTION pg_temp.consultas(p_alumna uuid) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.auditoria_accesos_descargas
  WHERE tipo_operacion = 'access_view' AND alumnas_incluidas = ARRAY[p_alumna];
$$;

CREATE OR REPLACE FUNCTION pg_temp.eventos_denegados(p_usuario uuid, p_recurso text) RETURNS bigint
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM public.auditoria_seguridad
  WHERE evento = 'acceso_denegado' AND usuario_id = p_usuario AND detalle ->> 'recurso' = p_recurso;
$$;

INSERT INTO public.sedes (id, nombre) VALUES
  ('f7a00000-0000-0000-0000-00000000000a', 'Sede Fichas A'),
  ('f7b00000-0000-0000-0000-00000000000b', 'Sede Fichas B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f7c00000-0000-0000-0000-000000000001', 'Curso Fichas', 'FIC');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f7100000-0000-0000-0000-00000000000a', 'f7c00000-0000-0000-0000-000000000001', 'f7a00000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 30),
  ('f7100000-0000-0000-0000-00000000000b', 'f7c00000-0000-0000-0000-000000000001', 'f7b00000-0000-0000-0000-00000000000b', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 30);

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('fic.directiva@ninaspro.cl', 'directorio', NULL, '21.170.001-7', 'Directiva', 'Fichas', NULL),
  ('fic.gestion.a@ninaspro.cl', 'equipo_gestion', 'f7a00000-0000-0000-0000-00000000000a', '21.170.002-5', 'Gestión', 'A', NULL),
  ('fic.gestion.b@ninaspro.cl', 'equipo_gestion', 'f7b00000-0000-0000-0000-00000000000b', '21.170.003-3', 'Gestión', 'B', NULL),
  ('fic.tutora.a@ninaspro.cl', 'tutora', 'f7a00000-0000-0000-0000-00000000000a', '21.170.004-1', 'Tutora', 'A', NULL);
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000d', 'fic.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000a', 'fic.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('97000000-0000-0000-0000-00000000000b', 'fic.gestion.b@ninaspro.cl');
SELECT pg_temp.crear_usuario('77000000-0000-0000-0000-000000000001', 'fic.tutora.a@ninaspro.cl');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f7d00000-0000-0000-0000-000000000001', 'Paula', 'Apoderada', 'paula.fic@correo.cl', '+56 9 3333 2222', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a7000000-0000-0000-0000-000000000001', '27.170.001-6', 'Ana', 'Fichas', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001'),
  ('a7000000-0000-0000-0000-000000000002', '27.170.002-4', 'Berta', 'Otra Sede', '2011-01-01', 'f7d00000-0000-0000-0000-000000000001');
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion) VALUES
  ('f7300000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', 'f7100000-0000-0000-0000-00000000000a', 'activa', public.hoy_chile() - 30),
  ('f7300000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000002', 'f7100000-0000-0000-0000-00000000000b', 'activa', public.hoy_chile() - 30);
INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('ana.fic@correo.cl', 'alumna', 'f7a00000-0000-0000-0000-00000000000a', 'a7000000-0000-0000-0000-000000000001', NULL);
SELECT pg_temp.crear_usuario('57000000-0000-0000-0000-000000000001', 'ana.fic@correo.cl');

-- =============================================================================
-- 1. Cada apertura de la ficha queda registrada
-- =============================================================================
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') -> 'registrada', 'true'::jsonb,
  'Gestión de la sede abre la ficha y la consulta queda registrada'
);

SELECT pg_temp.como_sistema();
SELECT is(
  (SELECT row(usuario_id, filtro_sede_id, cantidad_registros)::text FROM public.auditoria_accesos_descargas
   WHERE tipo_operacion = 'access_view' AND alumnas_incluidas = ARRAY['a7000000-0000-0000-0000-000000000001'::uuid]),
  row('97000000-0000-0000-0000-00000000000a'::uuid, 'f7a00000-0000-0000-0000-00000000000a'::uuid, 1)::text,
  'El registro guarda quién consultó y la sede de la alumna'
);

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') -> 'registrada', 'false'::jsonb,
  'Volver a abrir la misma ficha antes de 5 minutos no repite el registro'
);
SELECT is(pg_temp.consultas('a7000000-0000-0000-0000-000000000001'), 1::bigint, 'Sigue habiendo una sola consulta');

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') -> 'registrada', 'true'::jsonb,
  'La Directiva abre la ficha y queda registrada'
);

SELECT pg_temp.actuar_como('77000000-0000-0000-0000-000000000001');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') -> 'registrada', 'true'::jsonb,
  'Una tutora de la sede abre la ficha y queda registrada'
);
SELECT is(pg_temp.consultas('a7000000-0000-0000-0000-000000000001'), 3::bigint, 'Tres personas distintas, tres consultas');

-- =============================================================================
-- 2. Sin permiso: 403 y el intento queda en la bitácora de seguridad
-- =============================================================================
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000b');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') ->> 'code', '42501',
  'Gestión de otra sede no puede abrir la ficha'
);
SELECT pg_temp.como_sistema();
SELECT is(pg_temp.consultas('a7000000-0000-0000-0000-000000000001'), 3::bigint, 'El intento denegado no cuenta como consulta');
SELECT is(
  pg_temp.eventos_denegados('97000000-0000-0000-0000-00000000000b', 'ficha_alumna'), 1::bigint,
  'El intento denegado queda en la auditoría de seguridad'
);

-- La alumna que mira sus propios datos no es un acceso de terceros
SELECT pg_temp.actuar_como('57000000-0000-0000-0000-000000000001');
SELECT is(
  public.registrar_consulta_ficha('a7000000-0000-0000-0000-000000000001') -> 'registrada', 'false'::jsonb,
  'La alumna que ve sus propios datos no se registra como consulta'
);
SELECT pg_temp.como_sistema();
SELECT is(
  pg_temp.eventos_denegados('57000000-0000-0000-0000-000000000001', 'ficha_alumna'), 0::bigint,
  'Tampoco cuenta como acceso denegado'
);

-- =============================================================================
-- 3. Bitácora: tipo 'consulta' y búsqueda por RUT (US-24)
-- =============================================================================
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  (SELECT array_agg(DISTINCT descripcion || ' · ' || alumna_rut) FROM public.consultar_auditoria(p_tipo => 'consulta', p_rut => '27.170.001-6')),
  ARRAY['Abrió la ficha de la alumna · 27.170.001-6'],
  'La Directiva encuentra las consultas por el RUT de la alumna'
);
SELECT is(
  (SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'consulta', p_rut => '27.170.001-6')),
  3::bigint,
  'Aparecen las tres consultas'
);
SELECT is_empty(
  $$ SELECT 1 FROM public.consultar_auditoria(p_tipo => 'exportacion', p_rut => '27.170.001-6') $$,
  'Las consultas no se mezclan con las exportaciones'
);
SELECT is(
  (SELECT descripcion FROM public.consultar_auditoria(p_tipo => 'acceso_denegado', p_rut => '27.170.001-6')),
  'Acceso denegado: ficha de una alumna fuera de su alcance',
  'El intento denegado se encuentra por el RUT de la alumna'
);

SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000a');
SELECT is(
  (SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'consulta', p_rut => '27.170.001-6')),
  3::bigint,
  'Gestión ve las consultas de las fichas de su sede'
);
SELECT pg_temp.actuar_como('97000000-0000-0000-0000-00000000000b');
SELECT is_empty(
  $$ SELECT 1 FROM public.consultar_auditoria(p_tipo => 'consulta') WHERE alumna_rut = '27.170.001-6' $$,
  'Gestión de otra sede no ve esas consultas'
);

-- =============================================================================
-- 4. La bitácora es inmutable
-- =============================================================================
SELECT pg_temp.como_sistema();
SELECT throws_ok(
  $$ DELETE FROM public.auditoria_accesos_descargas WHERE tipo_operacion = 'access_view' $$,
  '42501', NULL,
  'Las consultas registradas no se pueden borrar'
);

SELECT * FROM finish();
ROLLBACK;
