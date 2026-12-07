BEGIN;
SELECT plan(58);

-- =============================================================================
-- Datos de prueba: un curso de la sede A con una tutora, tres alumnas (Ana y
-- Berta con cuenta; Carla sin autorización de imagen) y un curso de la sede B
-- =============================================================================
CREATE OR REPLACE FUNCTION pg_temp.actuar_como(p_user uuid, p_aal text DEFAULT 'aal1') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text,
    true
  );
  PERFORM set_config('response.status', '', true);
  EXECUTE 'SET LOCAL role authenticated';
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.como_sistema() RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE 'RESET role';
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM set_config('response.status', '', true);
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.crear_usuario(p_id uuid, p_correo text) RETURNS void
LANGUAGE sql AS $$
  INSERT INTO auth.users (instance_id, id, aud, role, email)
  VALUES ('00000000-0000-0000-0000-000000000000', p_id, 'authenticated', 'authenticated', p_correo);
$$;

-- Clase N de la sede A
CREATE OR REPLACE FUNCTION pg_temp.clase(p_n int) RETURNS uuid
LANGUAGE sql AS $$ SELECT ('f6200000-0000-0000-0000-00000000000' || p_n)::uuid; $$;

-- Inscripción de la alumna N
CREATE OR REPLACE FUNCTION pg_temp.insc(p_n int) RETURNS uuid
LANGUAGE sql AS $$ SELECT ('f6300000-0000-0000-0000-00000000000' || p_n)::uuid; $$;

CREATE OR REPLACE FUNCTION pg_temp.asistencia(p_clase int, p_alumna int) RETURNS text
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT estado::text FROM public.asistencia_alumnas
  WHERE clase_id = pg_temp.clase(p_clase) AND inscripcion_id = pg_temp.insc(p_alumna);
$$;

CREATE OR REPLACE FUNCTION pg_temp.justificativo(p_clase int, p_alumna int) RETURNS uuid
LANGUAGE sql SECURITY DEFINER AS $$
  SELECT id FROM public.justificativos_inasistencia
  WHERE clase_id = pg_temp.clase(p_clase) AND inscripcion_id = pg_temp.insc(p_alumna)
  ORDER BY created_at DESC, estado = 'rechazado' LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION pg_temp.lista(p_pares text[]) RETURNS jsonb
LANGUAGE sql AS $$
  SELECT jsonb_agg(jsonb_build_object('inscripcion_id', pg_temp.insc(p[1]::int), 'estado', p[2]))
  FROM (SELECT string_to_array(x, ':') AS p FROM unnest(p_pares) AS x) AS pares;
$$;

INSERT INTO public.sedes (id, nombre) VALUES
  ('f6a00000-0000-0000-0000-00000000000a', 'Sede RF8 A'),
  ('f6b00000-0000-0000-0000-00000000000b', 'Sede RF8 B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES ('f6c00000-0000-0000-0000-000000000001', 'Curso RF8', 'RF8');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('f6100000-0000-0000-0000-00000000000a', 'f6c00000-0000-0000-0000-000000000001', 'f6a00000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 60),
  ('f6100000-0000-0000-0000-00000000000b', 'f6c00000-0000-0000-0000-000000000001', 'f6b00000-0000-0000-0000-00000000000b', '2026-2', public.hoy_chile() - 30, public.hoy_chile() + 60);

-- Sede A: clase de hace una semana, la de hoy, una futura y una suspendida. Sede B: hace una semana
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado, motivo_suspension) VALUES
  ('f6200000-0000-0000-0000-000000000001', 'f6100000-0000-0000-0000-00000000000a', 1, public.hoy_chile() - 7, 'programada', NULL),
  ('f6200000-0000-0000-0000-000000000002', 'f6100000-0000-0000-0000-00000000000a', 2, public.hoy_chile(), 'programada', NULL),
  ('f6200000-0000-0000-0000-000000000003', 'f6100000-0000-0000-0000-00000000000a', 3, public.hoy_chile() + 7, 'programada', NULL),
  ('f6200000-0000-0000-0000-000000000004', 'f6100000-0000-0000-0000-00000000000a', 4, public.hoy_chile() - 14, 'suspendida', 'Paro'),
  ('f6200000-0000-0000-0000-000000000009', 'f6100000-0000-0000-0000-00000000000b', 1, public.hoy_chile() - 7, 'realizada', NULL);

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('rf8.gestion.a@ninaspro.cl', 'equipo_gestion', 'f6a00000-0000-0000-0000-00000000000a', '21.180.011-9', 'Gestión', 'A', NULL),
  ('rf8.gestion.b@ninaspro.cl', 'equipo_gestion', 'f6b00000-0000-0000-0000-00000000000b', '21.180.012-7', 'Gestión', 'B', NULL),
  ('rf8.tutora.a@ninaspro.cl', 'tutora', 'f6a00000-0000-0000-0000-00000000000a', '21.180.013-5', 'Tutora', 'A', NULL),
  ('rf8.tutora.b@ninaspro.cl', 'tutora', 'f6b00000-0000-0000-0000-00000000000b', '21.180.014-3', 'Tutora', 'B', NULL);
SELECT pg_temp.crear_usuario('9f600000-0000-0000-0000-00000000000a', 'rf8.gestion.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('9f600000-0000-0000-0000-00000000000b', 'rf8.gestion.b@ninaspro.cl');
SELECT pg_temp.crear_usuario('7f600000-0000-0000-0000-000000000001', 'rf8.tutora.a@ninaspro.cl');
SELECT pg_temp.crear_usuario('7f600000-0000-0000-0000-000000000002', 'rf8.tutora.b@ninaspro.cl');
INSERT INTO public.voluntarios_detalle (perfil_id, fecha_ingreso, declaracion_adhesion_firmada) VALUES
  ('7f600000-0000-0000-0000-000000000001', '2025-03-01', true);
INSERT INTO public.tutores_instancia (instancia_curso_id, tutor_id, asignado_por) VALUES
  ('f6100000-0000-0000-0000-00000000000a', '7f600000-0000-0000-0000-000000000001', '9f600000-0000-0000-0000-00000000000a');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono) VALUES
  ('f6d00000-0000-0000-0000-000000000001', 'Apoderada', 'Justificativos', 'apoderada.rf8@correo.cl', '+56 9 2222 2222');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('af600000-0000-0000-0000-000000000001', '27.180.011-8', 'Ana', 'Uno', '2011-01-01', 'f6d00000-0000-0000-0000-000000000001'),
  ('af600000-0000-0000-0000-000000000002', '27.180.012-6', 'Berta', 'Dos', '2011-01-01', 'f6d00000-0000-0000-0000-000000000001'),
  ('af600000-0000-0000-0000-000000000003', '27.180.013-4', 'Carla', 'Tres', '2011-01-01', 'f6d00000-0000-0000-0000-000000000001'),
  ('af600000-0000-0000-0000-000000000004', '27.180.014-2', 'Dana', 'Otra Sede', '2011-01-01', 'f6d00000-0000-0000-0000-000000000001');
INSERT INTO public.autorizaciones_apoderado (alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general, registrado_por)
SELECT id, 'f6d00000-0000-0000-0000-000000000001', 'otorgada',
       CASE WHEN id = 'af600000-0000-0000-0000-000000000003' THEN 'no_otorgada' ELSE 'otorgada' END::public.estado_autorizacion,
       '9f600000-0000-0000-0000-00000000000a'
FROM public.alumnas WHERE id::text LIKE 'af600000-%';
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado) VALUES
  ('f6300000-0000-0000-0000-000000000001', 'af600000-0000-0000-0000-000000000001', 'f6100000-0000-0000-0000-00000000000a', 'activa'),
  ('f6300000-0000-0000-0000-000000000002', 'af600000-0000-0000-0000-000000000002', 'f6100000-0000-0000-0000-00000000000a', 'activa'),
  ('f6300000-0000-0000-0000-000000000003', 'af600000-0000-0000-0000-000000000003', 'f6100000-0000-0000-0000-00000000000a', 'activa'),
  ('f6300000-0000-0000-0000-000000000004', 'af600000-0000-0000-0000-000000000004', 'f6100000-0000-0000-0000-00000000000b', 'activa');

INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('ana.rf8@correo.cl', 'alumna', 'f6a00000-0000-0000-0000-00000000000a', 'af600000-0000-0000-0000-000000000001', NULL),
  ('berta.rf8@correo.cl', 'alumna', 'f6a00000-0000-0000-0000-00000000000a', 'af600000-0000-0000-0000-000000000002', NULL);
SELECT pg_temp.crear_usuario('5f600000-0000-0000-0000-000000000001', 'ana.rf8@correo.cl');
SELECT pg_temp.crear_usuario('5f600000-0000-0000-0000-000000000002', 'berta.rf8@correo.cl');

-- Pase de lista de hace una semana: Ana y Berta ausentes, Carla presente
SELECT pg_temp.actuar_como('7f600000-0000-0000-0000-000000000001');
SELECT public.guardar_asistencia_clase(pg_temp.clase(1), pg_temp.lista(ARRAY['1:ausente', '2:ausente', '3:presente']));


SELECT pg_temp.como_sistema();
INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por)
VALUES ('rf8.directiva@ninaspro.cl', 'directorio', NULL, '21.160.001-2', 'Directiva', 'RF8', NULL);
SELECT pg_temp.crear_usuario('9f600000-0000-0000-0000-00000000000d', 'rf8.directiva@ninaspro.cl');

CREATE FUNCTION pg_temp.ruta(p_clase int, p_insc int, p_num int DEFAULT 1, p_ext text DEFAULT 'pdf')
RETURNS text LANGUAGE sql AS $$
  SELECT pg_temp.clase(p_clase)::text || '/' || pg_temp.insc(p_insc)::text || '/' || lpad(p_num::text, 32, '0') || '.' || p_ext;
$$;
-- Simulamos únicamente el metadato que Storage crea; el cliente HTTP real
-- se verifica manualmente. Las inserciones bajo authenticated prueban RLS.
CREATE FUNCTION pg_temp.subir(p_ruta text, p_mime text DEFAULT 'application/pdf', p_size int DEFAULT 100)
RETURNS void LANGUAGE sql AS $$
  INSERT INTO storage.objects (bucket_id, name, owner_id, metadata)
  VALUES ('justificativos', p_ruta, auth.uid()::text, jsonb_build_object('size', p_size, 'mimetype', p_mime));
$$;

SELECT is(
  (SELECT public::text || ':' || file_size_limit || ':' || array_to_string(allowed_mime_types, ',')
   FROM storage.buckets WHERE id = 'justificativos'),
  'false:5242880:application/pdf,image/jpeg,image/png', 'Bucket privado: PDF y fotografías de hasta 5 MB');
SELECT ok(NOT has_function_privilege('anon', 'public.enviar_justificativo(uuid,public.motivo_justificativo,text,text)', 'EXECUTE'), 'Anon no envía');
SELECT ok(NOT has_function_privilege('anon', 'public.registrar_justificativo(uuid,uuid,public.motivo_justificativo,text,text)', 'EXECUTE'), 'Anon no registra');

SELECT pg_temp.actuar_como('5f600000-0000-0000-0000-000000000001');
SELECT lives_ok($$ SELECT pg_temp.subir(pg_temp.ruta(1,1)) $$, 'Alumna puede subir PDF para su propia clase');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Antes de vincular, objeto no es legible');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(1,2)) $$, '42501', NULL, 'Alumna no sube para otra alumna de su sede');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(9,4)) $$, '42501', NULL, 'Alumna no sube para otra sede');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(1,1,2,'exe')) $$, '42501', NULL, 'Ruta con extension prohibida');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(4,1)) $$, '42501', NULL, 'No se sube para clase suspendida');
SELECT throws_ok($$ SELECT public.enviar_justificativo(pg_temp.clase(2), 'otro', 'Aviso', pg_temp.ruta(1,1)) $$, '42501', NULL, 'No se vincula el archivo a otra clase');
SELECT throws_ok($$ SELECT public.enviar_justificativo(pg_temp.clase(2), 'otro', 'Aviso', pg_temp.ruta(2,1)) $$, '22023', NULL, 'Rechaza una ruta sin objeto');
SELECT lives_ok($$ SELECT pg_temp.subir(pg_temp.ruta(2,1), 'application/pdf', 5242881) $$, 'Simula metadato sobredimensionado para probar la RPC');
SELECT throws_ok($$ SELECT public.enviar_justificativo(pg_temp.clase(2), 'otro', 'Aviso', pg_temp.ruta(2,1)) $$, '22023', NULL, 'La RPC rechaza tamaño superior a 5 MB');
SELECT lives_ok($$ SELECT pg_temp.subir(pg_temp.ruta(2,1,2,'png'), 'application/pdf') $$, 'Simula MIME discordante');
SELECT throws_ok($$ SELECT public.enviar_justificativo(pg_temp.clase(2), 'otro', 'Aviso', pg_temp.ruta(2,1,2,'png')) $$, '22023', NULL, 'La RPC rechaza MIME discordante');
SELECT is(public.enviar_justificativo(pg_temp.clase(1), 'otro', 'Aviso', pg_temp.ruta(1,1))->>'estado', 'pendiente', 'Alumna envía PDF y queda pendiente');
SELECT is((SELECT archivo_adjunto_url FROM public.justificativos_detalle WHERE id=pg_temp.justificativo(1,1)), pg_temp.ruta(1,1), 'La vista devuelve la ruta propia');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1)), 1::bigint, 'Puede leer el PDF vinculado propio');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'ok', 'true', 'Alumna registra acceso a su respaldo');
SELECT throws_ok($$ SELECT public.enviar_justificativo(pg_temp.clase(1), 'otro', 'Duplicado', pg_temp.ruta(1,1)) $$, '23505', NULL, 'No duplica justificativo vigente');
SELECT throws_ok($$ SELECT public.resolver_justificativo(pg_temp.justificativo(1,1), true) $$, '42501', NULL, 'Alumna no aprueba su solicitud');
SELECT is(
  public.adjunto_justificativo_sin_vinculo(pg_temp.ruta(1,1)),
  false,
  'El respaldo vinculado no cumple la condicion de borrado'
);

SELECT pg_temp.actuar_como('5f600000-0000-0000-0000-000000000002');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Otra alumna no lee archivo');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'code', '42501', 'Otra alumna no consigue autorización de auditoría');
SELECT lives_ok($$ SELECT pg_temp.subir(pg_temp.ruta(1,2,1,'jpg'), 'image/jpeg') $$, 'Berta sube foto propia');
SELECT is(public.enviar_justificativo(pg_temp.clase(1), 'otro', 'Aviso', pg_temp.ruta(1,2,1,'jpg'))->>'estado', 'pendiente', 'Berta envía foto');

SELECT pg_temp.actuar_como('7f600000-0000-0000-0000-000000000001');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Tutora no lee el archivo');
SELECT is_empty($$ SELECT id FROM public.justificativos_detalle WHERE id=pg_temp.justificativo(1,1) $$, 'Tutora no lee detalle');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(2,1,3)) $$, '42501', NULL, 'Tutora no sube');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'code', '42501', 'Tutora no registra descarga');

SELECT pg_temp.actuar_como('9f600000-0000-0000-0000-00000000000b');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Gestión B no lee respaldo de A');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'code', '42501', 'Gestión B no registra acceso de A');
SELECT throws_ok($$ SELECT pg_temp.subir(pg_temp.ruta(2,1,3)) $$, '42501', NULL, 'Gestión B no sube para A');
SELECT throws_ok($$ SELECT public.resolver_justificativo(pg_temp.justificativo(1,1), true) $$, '42501', NULL, 'Gestión B no aprueba de A');
SELECT throws_ok($$ SELECT public.registrar_justificativo(pg_temp.clase(2), pg_temp.insc(1), 'otro', 'Aviso') $$, '42501', NULL, 'Gestión B no registra para A');

SELECT pg_temp.actuar_como('9f600000-0000-0000-0000-00000000000d', 'aal2');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Directiva no lee el archivo');
SELECT is((SELECT archivo_adjunto_url FROM public.justificativos_detalle WHERE id=pg_temp.justificativo(1,1)), NULL::text, 'Directiva no recibe ruta en vista');
SELECT is((SELECT tiene_adjunto FROM public.justificativos_detalle WHERE id=pg_temp.justificativo(1,1)), true, 'Directiva sabe que hay respaldo reservado');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'code', '42501', 'Directiva no registra descarga');
SELECT throws_ok($$ SELECT public.resolver_justificativo(pg_temp.justificativo(1,1), true) $$, '42501', NULL, 'Directiva no resuelve justificativo con respaldo reservado');

SELECT pg_temp.actuar_como('9f600000-0000-0000-0000-00000000000a');
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1)), 1::bigint, 'Gestión A lee PDF propio de sede');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'ok', 'true', 'Gestión registra apertura');
SELECT ok(EXISTS(SELECT 1 FROM public.consultar_auditoria(p_usuaria=>'rf8.gestion.a', p_tipo=>'descarga_archivo', p_limite=>50, p_offset=>0)
  WHERE detalle->>'bucket'='justificativos' AND alumna_rut IS NOT NULL AND detalle->>'ruta' IS NULL), 'Auditoría paginada muestra la alumna sin URL');
SELECT is(public.resolver_justificativo(pg_temp.justificativo(1,1), true)->>'estado', 'aceptado', 'Gestión acepta PDF');
SELECT is(pg_temp.asistencia(1,1), 'justificada', 'Aceptación cambia asistencia');
SELECT throws_ok($$ SELECT public.resolver_justificativo(pg_temp.justificativo(1,2), false) $$, '22023', NULL, 'Rechazo exige observación');
SELECT is(public.resolver_justificativo(pg_temp.justificativo(1,2), false, 'Falta constancia')->>'estado', 'rechazado', 'Gestión rechaza foto');
SELECT is(pg_temp.asistencia(1,2), 'ausente', 'Rechazo conserva ausente');
SELECT lives_ok($$ SELECT pg_temp.subir(pg_temp.ruta(2,1,3,'png'),'image/png') $$, 'Gestión carga PNG para aviso manual');
SELECT throws_ok($$ SELECT public.registrar_justificativo(pg_temp.clase(2), pg_temp.insc(1), 'otro', 'Correo', pg_temp.ruta(2,1)) $$, '22023', NULL, 'Gestión no vincula archivo subido por otra usuaria');
SELECT is(public.registrar_justificativo(pg_temp.clase(2), pg_temp.insc(1), 'otro', 'Aviso por correo', pg_temp.ruta(2,1,3,'png'))->>'estado', 'aceptado', 'Registro manual con respaldo queda aprobado');
SELECT is((SELECT archivo_adjunto_url FROM public.justificativos_detalle WHERE id=pg_temp.justificativo(2,1)), pg_temp.ruta(2,1,3,'png'), 'Conserva respaldo manual');
SELECT is(public.registrar_justificativo(pg_temp.clase(3), pg_temp.insc(1), 'otro', 'Aviso sin archivo')->>'estado', 'aceptado', 'Registro manual sin respaldo sigue válido');
SELECT lives_ok($$ SELECT public.eliminar_justificativo(pg_temp.justificativo(1,1)) $$, 'Gestión elimina justificativo erróneo');
SELECT is(pg_temp.asistencia(1,1), 'ausente', 'Al eliminar, vuelve a ausente');
SELECT is_empty($$ SELECT name FROM storage.objects WHERE bucket_id='justificativos' AND name=pg_temp.ruta(1,1) $$, 'Objeto desvinculado deja de ser legible');
SELECT is(public.registrar_descarga_archivo('justificativos', pg_temp.ruta(1,1))->>'code', '42501', 'No se registra una descarga válida del archivo desvinculado');

SELECT pg_temp.como_sistema();
SELECT is((SELECT count(*) FROM public.auditoria_accesos_descargas WHERE archivo_bucket='justificativos' AND archivo_ruta=pg_temp.ruta(1,1)), 2::bigint, 'Solo las aperturas permitidas quedan como descargas');
SELECT * FROM finish();
ROLLBACK;
