BEGIN;
SELECT plan(24);

-- =============================================================================
-- Accesos coordinado con las fichas del voluntariado y las cargas masivas
-- (migración 28, US-04, US-30, RF-2).
--   - Autorizar staff desde Accesos crea su ficha (fuente de verdad del staff).
--   - Un RUT con ficha, cuenta o autorización pendiente no se autoriza con otro correo.
--   - correo_para_invitar: la Directiva invita lo que dejó cualquier camino.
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

-- Cuenta creada con contraseña ("Primera vez")
CREATE OR REPLACE FUNCTION pg_temp.crear_usuario(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo, 'hash', now());
$$;

-- Cuenta creada por inviteUserByEmail, con el enlace sin abrir
CREATE OR REPLACE FUNCTION pg_temp.invitar(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, invited_at, confirmation_token)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo, '', now(), 'token-' || p_id);
$$;

CREATE OR REPLACE FUNCTION pg_temp.autorizacion(p_correo text) RETURNS uuid
LANGUAGE sql AS $$ SELECT id FROM public.correos_autorizados WHERE correo = p_correo ORDER BY created_at DESC LIMIT 1; $$;

-- Antes de los datos de esta prueba: toda cuenta del staff tiene su ficha
SELECT is(
  (SELECT count(*) FROM public.perfiles p
   WHERE p.rol IN ('tutora', 'equipo_gestion')
     AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE v.perfil_id = p.id)),
  0::bigint,
  'Toda cuenta del staff tiene su ficha del voluntariado'
);

INSERT INTO public.sedes (id, nombre) VALUES ('fa000000-0000-0000-0000-00000000000a', 'Sede Coordinada A');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('fc000000-0000-0000-0000-000000000001', 'Programación', 'TEST-COORD');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('fb000000-0000-0000-0000-000000000001', 'fc000000-0000-0000-0000-000000000001', 'fa000000-0000-0000-0000-00000000000a', '2026-1', '2026-04-04', '2026-06-06');
INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono) VALUES
  ('fd000000-0000-0000-0000-000000000001', 'Paula', 'Apoderada', 'paula.coord@correo.cl', '+56911112222');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('fe000000-0000-0000-0000-000000000001', '16.543.210-K', 'Olivia', 'Coordinada', '2011-03-03', 'fd000000-0000-0000-0000-000000000001');
INSERT INTO public.inscripciones (alumna_id, instancia_curso_id, estado) VALUES
  ('fe000000-0000-0000-0000-000000000001', 'fb000000-0000-0000-0000-000000000001', 'activa');

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('coord.directiva@ninaspro.cl', 'directorio', NULL, '21.250.001-0', 'Directiva', 'Coord', NULL),
  ('coord.gestion@ninaspro.cl', 'equipo_gestion', 'fa000000-0000-0000-0000-00000000000a', '21.250.002-9', 'Gestión', 'Coord', NULL);
SELECT pg_temp.crear_usuario('da000000-0000-0000-0000-000000000001', 'coord.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('9a000000-0000-0000-0000-000000000001', 'coord.gestion@ninaspro.cl');

-- =============================================================================
-- 1. Autorizar staff desde Accesos crea su ficha (fallas 1 y 4)
-- =============================================================================
SELECT pg_temp.actuar_como('da000000-0000-0000-0000-000000000001', 'aal2');
SELECT is(
  public.autorizar_correo('coord.tutora@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a', NULL, '32123456-9', 'Tamara', 'Tutora') ->> 'rut',
  '32.123.456-9',
  'La autorización del staff guarda el RUT formateado'
);
SELECT results_eq(
  $$ SELECT rut::text, correo::text, rol::text, sede_id, perfil_id FROM public.voluntarios_detalle WHERE correo = 'coord.tutora@ninaspro.cl' $$,
  $$ VALUES ('32.123.456-9', 'coord.tutora@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a'::uuid, NULL::uuid) $$,
  'Autorizar a una tutora desde Accesos crea su ficha en Voluntariado'
);
SELECT is(
  (SELECT autorizado_por FROM public.correos_autorizados WHERE correo = 'coord.tutora@ninaspro.cl'),
  'da000000-0000-0000-0000-000000000001'::uuid,
  'La autorización registra quién la dio'
);
SELECT is(
  public.autorizar_correo('coord.lider@ninaspro.cl', 'equipo_gestion', 'fa000000-0000-0000-0000-00000000000a', NULL, '33.444.555-0', 'Laura', 'Líder', true) ->> 'es_lider_sede',
  'true',
  'La líder de sede conserva la marca en su autorización'
);
SELECT is(
  (SELECT rol::text FROM public.voluntarios_detalle WHERE correo = 'coord.lider@ninaspro.cl'),
  'equipo_gestion',
  'La ficha de Gestión queda con su rol'
);

-- Mismo RUT con otro correo: ya tiene ficha
SELECT throws_like(
  $$ SELECT public.autorizar_correo('coord.otra@ninaspro.cl', 'equipo_gestion', 'fa000000-0000-0000-0000-00000000000a', NULL, '32.123.456-9', 'Tamara', 'Otra') $$,
  '%ya tiene ficha en Voluntariado con el correo coord.tutora@ninaspro.cl%',
  'Un RUT con ficha no se autoriza con otro correo ni otro rol'
);

-- Ficha de la carga masiva
SELECT is(
  public.importar_voluntarias('fa000000-0000-0000-0000-00000000000a',
    '[{"fila": 1, "rut": "34.567.890-5", "nombres": "Carla", "apellidos": "Carga", "correo": "coord.carga@ninaspro.cl", "rol": "Tutora"}]'::jsonb) ->> 'creadas',
  '1',
  'La carga masiva crea la ficha y autoriza su correo'
);
SELECT throws_like(
  $$ SELECT public.autorizar_correo('coord.carga.b@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a', NULL, '34.567.890-5', 'Carla', 'Carga') $$,
  '%ya tiene ficha en Voluntariado con el correo coord.carga@ninaspro.cl%',
  'Accesos no duplica una ficha de la carga con otro correo'
);
SELECT throws_like(
  $$ SELECT public.autorizar_correo('coord.carga@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a', NULL, '34.567.890-5', 'Carla', 'Carga') $$,
  '%ya tiene una autorización pendiente: envíale la invitación desde la lista de Accesos.',
  'Con el mismo correo indica que se le envíe la invitación'
);

-- RUT con una autorización pendiente de otro rol
SELECT lives_ok(
  $$ SELECT public.autorizar_correo('coord.dir@ninaspro.cl', 'directorio', NULL, NULL, '12.345.678-5', 'Diana', 'Directiva') $$,
  'La Directiva autoriza otra cuenta de la Directiva (sin ficha)'
);
SELECT throws_like(
  $$ SELECT public.autorizar_correo('coord.dir.b@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a', NULL, '12345678-5', 'Diana', 'Otra') $$,
  '%ya tiene una autorización pendiente con el correo coord.dir@ninaspro.cl%',
  'Un RUT con una autorización pendiente no se autoriza con otro correo'
);
SELECT throws_ok(
  $$ SELECT public.autorizar_correo('coord.malo@ninaspro.cl', 'tutora', 'fa000000-0000-0000-0000-00000000000a', NULL, '12.345.678-9', 'Rut', 'Malo') $$,
  'P0001',
  'Revisa el RUT: el dígito verificador no corresponde.',
  'Accesos valida el dígito verificador del RUT'
);

-- Alumna con una autorización pendiente de la carga
SELECT pg_temp.como_sistema();
INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por)
VALUES ('olivia.carga@correo.cl', 'alumna', 'fa000000-0000-0000-0000-00000000000a', 'fe000000-0000-0000-0000-000000000001', NULL);
SELECT pg_temp.actuar_como('da000000-0000-0000-0000-000000000001', 'aal2');
SELECT throws_like(
  $$ SELECT public.autorizar_correo('olivia.otro@correo.cl', 'alumna', 'fa000000-0000-0000-0000-00000000000a', 'fe000000-0000-0000-0000-000000000001') $$,
  '%La alumna ya tiene una autorización pendiente con el correo olivia.carga@correo.cl%',
  'Una alumna con autorización pendiente no se autoriza con otro correo'
);

-- =============================================================================
-- 2. Invitar lo que dejó cualquier camino (falla 2)
-- =============================================================================
SELECT is(
  public.correo_para_invitar(pg_temp.autorizacion('coord.carga@ninaspro.cl')) ->> 'correo',
  'coord.carga@ninaspro.cl',
  'Se puede invitar la autorización que dejó la carga del voluntariado'
);
SELECT is(
  public.correo_para_invitar(pg_temp.autorizacion('olivia.carga@correo.cl')) ->> 'correo',
  'olivia.carga@correo.cl',
  'Se puede invitar la autorización que dejó la carga de alumnas'
);

SELECT pg_temp.como_sistema();
UPDATE public.correos_autorizados SET expira_en = now() - interval '1 day' WHERE correo = 'olivia.carga@correo.cl';
SELECT pg_temp.invitar('7a000000-0000-0000-0000-000000000001', 'coord.lider@ninaspro.cl');
SELECT pg_temp.crear_usuario('7a000000-0000-0000-0000-000000000002', 'coord.tutora@ninaspro.cl');
SELECT pg_temp.actuar_como('da000000-0000-0000-0000-000000000001', 'aal2');
SELECT throws_like(
  $$ SELECT public.correo_para_invitar(pg_temp.autorizacion('olivia.carga@correo.cl')) $$,
  '%venció%',
  'Una autorización vencida no se invita'
);
SELECT is(
  public.correo_para_invitar(pg_temp.autorizacion('coord.lider@ninaspro.cl')) ->> 'correo',
  'coord.lider@ninaspro.cl',
  'Una invitación sin abrir se puede reenviar'
);
SELECT throws_like(
  $$ SELECT public.correo_para_invitar(pg_temp.autorizacion('coord.tutora@ninaspro.cl')) $$,
  '%ya está activa%',
  'Una cuenta activa no se vuelve a invitar'
);

-- Gestión no lee correos_autorizados: el id se toma antes
SELECT set_config('prueba.carga', pg_temp.autorizacion('coord.carga@ninaspro.cl')::text, true);
SELECT pg_temp.actuar_como('9a000000-0000-0000-0000-000000000001');
SELECT is(
  public.correo_para_invitar(current_setting('prueba.carga')::uuid) ->> 'code',
  '42501',
  'Gestión no envía invitaciones'
);
SELECT is_empty($$ SELECT 1 FROM public.invitaciones_sin_activar() $$, 'Gestión no ve las invitaciones sin activar');

-- =============================================================================
-- 3. La cuenta queda vinculada a su ficha y se administra desde Voluntariado
-- =============================================================================
SELECT pg_temp.como_sistema();
SELECT is(
  (SELECT count(*) FROM public.auditoria_seguridad
   WHERE evento::text = 'autorizacion_denegada' AND correo = 'coord.carga@ninaspro.cl'),
  1::bigint,
  'El intento de Gestión de invitar queda en la auditoría'
);
SELECT is(
  (SELECT perfil_id FROM public.voluntarios_detalle WHERE correo = 'coord.tutora@ninaspro.cl'),
  '7a000000-0000-0000-0000-000000000002'::uuid,
  'Al crear la cuenta, la ficha creada desde Accesos queda vinculada'
);

SELECT pg_temp.actuar_como('da000000-0000-0000-0000-000000000001', 'aal2');
SELECT public.registrar_salida_voluntaria(
  (SELECT id FROM public.voluntarios_detalle WHERE correo = 'coord.tutora@ninaspro.cl'), public.hoy_chile());
SELECT pg_temp.como_sistema();
SELECT is(
  (SELECT activo FROM public.perfiles WHERE id = '7a000000-0000-0000-0000-000000000002'),
  false,
  'Una cuenta autorizada desde Accesos se puede desactivar con su salida del voluntariado'
);

SELECT * FROM finish();
ROLLBACK;
