BEGIN;
SELECT plan(13);

-- =============================================================================
-- Invitación por correo (RF-2). La Edge Function invitar-cuenta crea la cuenta
-- con inviteUserByEmail: queda en auth.users con invited_at y sin contraseña
-- hasta que la persona abre el enlace y la crea.
--   - estado_mi_cuenta() avisa la contraseña pendiente para que la app la pida.
--   - invitaciones_sin_activar() lista solo lo que cada quien administra:
--     la Directiva todo; Gestión, las alumnas de su sede; el resto, nada.
--
-- Datos: sede A con Gestión y una tutora con cuenta normal; una tutora y una
-- alumna de la sede A invitadas y sin activar.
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

-- Cuenta creada con contraseña ("Primera vez" o la carga inicial)
CREATE OR REPLACE FUNCTION pg_temp.crear_usuario(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo, 'hash', now());
$$;

-- Cuenta creada por inviteUserByEmail: sin contraseña ni correo confirmado,
-- con el token del enlace pendiente de canje
CREATE OR REPLACE FUNCTION pg_temp.invitar(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email, encrypted_password, invited_at, confirmation_token)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo, '', now(), 'token-' || p_id);
$$;

CREATE OR REPLACE FUNCTION pg_temp.sin_activar() RETURNS SETOF uuid
LANGUAGE sql AS $$ SELECT autorizacion_id FROM public.invitaciones_sin_activar(); $$;

INSERT INTO public.sedes (id, nombre) VALUES ('f9a00000-0000-0000-0000-00000000000a', 'Sede Invitación A');
INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco) VALUES
  ('f9d00000-0000-0000-0000-000000000001', 'Rosa', 'Apoderada', 'rosa.inv@correo.cl', '+56 9 3333 4444', 'Madre');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a9000000-0000-0000-0000-000000000001', '27.190.001-5', 'Inés', 'Invitada', '2011-01-01', 'f9d00000-0000-0000-0000-000000000001');

INSERT INTO public.correos_autorizados (id, correo, rol, sede_id, alumna_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('f9e00000-0000-0000-0000-000000000001', 'inv.directiva@ninaspro.cl', 'directorio', NULL, NULL, '21.190.001-6', 'Directiva', 'Inv', NULL),
  ('f9e00000-0000-0000-0000-000000000002', 'inv.gestion@ninaspro.cl', 'equipo_gestion', 'f9a00000-0000-0000-0000-00000000000a', NULL, '21.190.002-4', 'Gestión', 'Inv', NULL),
  ('f9e00000-0000-0000-0000-000000000003', 'inv.tutora@ninaspro.cl', 'tutora', 'f9a00000-0000-0000-0000-00000000000a', NULL, '21.190.003-2', 'Tutora', 'Activa', NULL),
  ('f9e00000-0000-0000-0000-000000000004', 'inv.nueva@ninaspro.cl', 'tutora', 'f9a00000-0000-0000-0000-00000000000a', NULL, '21.190.004-0', 'Tutora', 'Invitada', NULL),
  ('f9e00000-0000-0000-0000-000000000005', 'ines.inv@correo.cl', 'alumna', 'f9a00000-0000-0000-0000-00000000000a', 'a9000000-0000-0000-0000-000000000001', NULL, NULL, NULL, NULL);

SELECT pg_temp.crear_usuario('99000000-0000-0000-0000-00000000000d', 'inv.directiva@ninaspro.cl');
SELECT pg_temp.crear_usuario('99000000-0000-0000-0000-00000000000a', 'inv.gestion@ninaspro.cl');
SELECT pg_temp.crear_usuario('79000000-0000-0000-0000-000000000001', 'inv.tutora@ninaspro.cl');
SELECT pg_temp.invitar('79000000-0000-0000-0000-000000000002', 'inv.nueva@ninaspro.cl');
SELECT pg_temp.invitar('59000000-0000-0000-0000-000000000001', 'ines.inv@correo.cl');

-- =============================================================================
-- 1. La cuenta invitada sabe que le falta su contraseña
-- =============================================================================
SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000002');
SELECT is(public.estado_mi_cuenta() ->> 'contrasena_pendiente', 'true',
  'quien entra con el enlace de la invitación tiene la contraseña pendiente');

SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000001');
SELECT is(public.estado_mi_cuenta() ->> 'contrasena_pendiente', 'false',
  'una cuenta creada con contraseña no tiene nada pendiente');

-- =============================================================================
-- 2. Cada quien ve las invitaciones sin activar que administra
-- =============================================================================
SELECT pg_temp.actuar_como('99000000-0000-0000-0000-00000000000d', 'aal2');
SELECT set_eq('SELECT pg_temp.sin_activar()',
  ARRAY['f9e00000-0000-0000-0000-000000000004', 'f9e00000-0000-0000-0000-000000000005']::uuid[],
  'la Directiva ve las dos invitaciones sin activar, no las cuentas activas');
SELECT is(
  (SELECT enlace_abierto FROM public.invitaciones_sin_activar() WHERE autorizacion_id = 'f9e00000-0000-0000-0000-000000000004'),
  false,
  'mientras no abra el enlace, la invitación se puede reenviar');

SELECT pg_temp.actuar_como('99000000-0000-0000-0000-00000000000a');
SELECT set_eq('SELECT pg_temp.sin_activar()',
  ARRAY['f9e00000-0000-0000-0000-000000000005']::uuid[],
  'Gestión ve solo las alumnas invitadas de su sede');

SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000001');
SELECT is_empty('SELECT pg_temp.sin_activar()', 'una tutora no ve invitaciones');

SELECT pg_temp.como_sistema();
SET LOCAL role anon;
SELECT throws_ok('SELECT * FROM public.invitaciones_sin_activar()', '42501', NULL,
  'sin sesión no se pueden listar las invitaciones');

SELECT pg_temp.como_sistema();
SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000001');
SELECT throws_ok(
  $$SELECT public.cuenta_sin_contrasena(u) FROM auth.users u LIMIT 1$$,
  '42501', NULL,
  'el ayudante que mira auth.users no se expone');

-- =============================================================================
-- 3. Abrir el enlace y crear la contraseña
-- =============================================================================
-- Lo que hace Auth al canjear el enlace: borra el token y pone una contraseña
-- al azar en la misma escritura, y después confirma el correo
SELECT pg_temp.como_sistema();
UPDATE auth.users SET encrypted_password = 'al-azar', confirmation_token = '' WHERE id = '79000000-0000-0000-0000-000000000002';
UPDATE auth.users SET email_confirmed_at = now() WHERE id = '79000000-0000-0000-0000-000000000002';

SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000002');
SELECT is(public.estado_mi_cuenta() ->> 'contrasena_pendiente', 'true',
  'tras canjear el enlace sigue pendiente aunque Auth le puso una contraseña al azar');
SELECT is_empty('SELECT user_id FROM public.contrasenas_pendientes',
  'nadie lee directo las contraseñas pendientes');

SELECT pg_temp.actuar_como('99000000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  (SELECT enlace_abierto FROM public.invitaciones_sin_activar() WHERE autorizacion_id = 'f9e00000-0000-0000-0000-000000000004'),
  true,
  'después de abrir el enlace ya no se reenvía: falta solo su contraseña');

SELECT pg_temp.como_sistema();
UPDATE auth.users SET encrypted_password = 'hash' WHERE id = '79000000-0000-0000-0000-000000000002';
SELECT pg_temp.actuar_como('99000000-0000-0000-0000-00000000000d', 'aal2');
SELECT set_eq('SELECT pg_temp.sin_activar()',
  ARRAY['f9e00000-0000-0000-0000-000000000005']::uuid[],
  'con la contraseña creada la cuenta queda activa');

SELECT pg_temp.actuar_como('79000000-0000-0000-0000-000000000002');
SELECT is(public.estado_mi_cuenta() ->> 'contrasena_pendiente', 'false',
  'y ya no se le pide crear la contraseña');

SELECT * FROM finish();
ROLLBACK;
