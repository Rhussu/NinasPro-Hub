BEGIN;
SELECT plan(52);

-- Datos sintéticos independientes: dos sedes, una alumna y fotos en cada sede.
-- Se comprueba la RPC y la bitácora; Storage HTTP se comprueba manualmente.
CREATE FUNCTION pg_temp.actuar_como(p_user uuid, p_aal text DEFAULT 'aal1') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)::text, true);
  PERFORM set_config('response.status', '', true);
  EXECUTE 'SET LOCAL role authenticated';
END;
$$;

CREATE FUNCTION pg_temp.como_sistema() RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE 'RESET role';
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM set_config('response.status', '', true);
END;
$$;

INSERT INTO public.sedes (id, nombre) VALUES
  ('e4a00000-0000-0000-0000-00000000000a', 'Sede Auditoria A'),
  ('e4b00000-0000-0000-0000-00000000000b', 'Sede Auditoria B');
INSERT INTO public.cursos (id, nombre, codigo) VALUES
  ('e4c00000-0000-0000-0000-000000000001', 'Curso Auditoria', 'AUD');
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino) VALUES
  ('e4100000-0000-0000-0000-00000000000a', 'e4c00000-0000-0000-0000-000000000001', 'e4a00000-0000-0000-0000-00000000000a', '2026-2', public.hoy_chile()-30, public.hoy_chile()+30),
  ('e4100000-0000-0000-0000-00000000000b', 'e4c00000-0000-0000-0000-000000000001', 'e4b00000-0000-0000-0000-00000000000b', '2026-2', public.hoy_chile()-30, public.hoy_chile()+30);
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, estado) VALUES
  ('e4200000-0000-0000-0000-000000000001', 'e4100000-0000-0000-0000-00000000000a', 1, public.hoy_chile()-7, 'realizada'),
  ('e4200000-0000-0000-0000-000000000009', 'e4100000-0000-0000-0000-00000000000b', 1, public.hoy_chile()-7, 'realizada');

INSERT INTO public.correos_autorizados (correo, rol, sede_id, rut, nombres, apellidos, autorizado_por) VALUES
  ('aud.directiva@ninaspro.cl', 'directorio', NULL, '21.160.001-2', 'Directiva', 'Auditoría', NULL),
  ('aud.gestion.a@ninaspro.cl', 'equipo_gestion', 'e4a00000-0000-0000-0000-00000000000a', '21.140.001-3', 'Gestión', 'A', NULL),
  ('aud.gestion.b@ninaspro.cl', 'equipo_gestion', 'e4b00000-0000-0000-0000-00000000000b', '21.140.002-1', 'Gestión', 'B', NULL),
  ('aud.tutora.a@ninaspro.cl', 'tutora', 'e4a00000-0000-0000-0000-00000000000a', '21.140.003-K', 'Tutora', 'A', NULL),
  ('aud.comunicacion@ninaspro.cl', 'comunicacion', 'e4b00000-0000-0000-0000-00000000000b', '21.140.004-8', 'Comunicación', 'B', NULL);
INSERT INTO auth.users (instance_id, id, aud, role, email) VALUES
  ('00000000-0000-0000-0000-000000000000', '9e400000-0000-0000-0000-00000000000d', 'authenticated', 'authenticated', 'aud.directiva@ninaspro.cl'),
  ('00000000-0000-0000-0000-000000000000', '9e400000-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', 'aud.gestion.a@ninaspro.cl'),
  ('00000000-0000-0000-0000-000000000000', '9e400000-0000-0000-0000-00000000000b', 'authenticated', 'authenticated', 'aud.gestion.b@ninaspro.cl'),
  ('00000000-0000-0000-0000-000000000000', '7e400000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'aud.tutora.a@ninaspro.cl'),
  ('00000000-0000-0000-0000-000000000000', '7e400000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'aud.comunicacion@ninaspro.cl');

INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono) VALUES
  ('e4d00000-0000-0000-0000-000000000001', 'Apoderada', 'Auditoría', 'aud.apoderada@correo.cl', '+56 9 2222 2222');
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, apoderado_id) VALUES
  ('a4000000-0000-0000-0000-000000000001', '27.140.001-2', 'Ana', 'Uno', '2011-01-01', 'e4d00000-0000-0000-0000-000000000001');
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado) VALUES
  ('e4300000-0000-0000-0000-000000000001', 'a4000000-0000-0000-0000-000000000001', 'e4100000-0000-0000-0000-00000000000a', 'activa');
INSERT INTO public.correos_autorizados (correo, rol, sede_id, alumna_id, autorizado_por) VALUES
  ('aud.alumna@correo.cl', 'alumna', 'e4a00000-0000-0000-0000-00000000000a', 'a4000000-0000-0000-0000-000000000001', NULL);
INSERT INTO auth.users (instance_id, id, aud, role, email) VALUES
  ('00000000-0000-0000-0000-000000000000', '5e400000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'aud.alumna@correo.cl');

INSERT INTO public.autorizaciones_apoderado (
  id, alumna_id, apoderado_id, autoriza_tratamiento_datos, autoriza_uso_imagen_general,
  documento_respaldo_url, registrado_por
) VALUES (
  'a4100000-0000-0000-0000-000000000001', 'a4000000-0000-0000-0000-000000000001',
  'e4d00000-0000-0000-0000-000000000001', 'otorgada', 'otorgada',
  'a4000000-0000-0000-0000-000000000001/firma.pdf', '9e400000-0000-0000-0000-00000000000d'
);

INSERT INTO storage.objects (bucket_id, name, metadata) VALUES
  ('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf', '{"size":512}'),
  ('autorizaciones', 'a4000000-0000-0000-0000-000000000001/huerfano.pdf', '{"size":512}'),
  ('evidencias', 'e4200000-0000-0000-0000-000000000001/apta.jpg', '{"size":512}'),
  ('evidencias', 'e4200000-0000-0000-0000-000000000001/interna.jpg', '{"size":512}'),
  ('evidencias', 'e4200000-0000-0000-0000-000000000009/otra.jpg', '{"size":512}');
INSERT INTO public.evidencias_fotograficas (id, clase_id, archivo_url, apta_para_evidencia, subida_por) VALUES
  ('e4400000-0000-0000-0000-000000000001', 'e4200000-0000-0000-0000-000000000001', 'e4200000-0000-0000-0000-000000000001/apta.jpg', true, '7e400000-0000-0000-0000-000000000001'),
  ('e4400000-0000-0000-0000-000000000002', 'e4200000-0000-0000-0000-000000000001', 'e4200000-0000-0000-0000-000000000001/interna.jpg', false, '7e400000-0000-0000-0000-000000000001'),
  ('e4400000-0000-0000-0000-000000000003', 'e4200000-0000-0000-0000-000000000009', 'e4200000-0000-0000-0000-000000000009/otra.jpg', false, '9e400000-0000-0000-0000-00000000000b'),
  ('e4400000-0000-0000-0000-000000000004', 'e4200000-0000-0000-0000-000000000001', 'e4200000-0000-0000-0000-000000000001/no-existe.jpg', false, '7e400000-0000-0000-0000-000000000001');

-- Permisos básicos y MFA.
SELECT ok(NOT has_function_privilege('anon', 'public.registrar_descarga_archivo(text,text)', 'EXECUTE'), 'Anon no ejecuta la RPC');
SELECT ok(has_function_privilege('authenticated', 'public.registrar_descarga_archivo(text,text)', 'EXECUTE'), 'La RPC está disponible para autenticadas');
SELECT ok(NOT has_table_privilege('authenticated', 'public.auditoria_accesos_descargas', 'INSERT'), 'El cliente no fabrica filas directamente');

SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000d');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf')->>'code', '42501', 'Directiva sin MFA no abre respaldos');
SELECT is(current_setting('response.status', true), '403', 'La negativa de la RPC produce HTTP 403');
SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf')->>'ok', 'true', 'Directiva con MFA registra el acceso al respaldo');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/huerfano.pdf')->>'code', '42501', 'Objeto sin autorización vinculada no se registra como descarga');

SELECT pg_temp.como_sistema();
SELECT is((SELECT count(*) FROM public.auditoria_accesos_descargas WHERE archivo_bucket = 'autorizaciones' AND archivo_registro_id = 'a4100000-0000-0000-0000-000000000001'), 1::bigint, 'Solo la solicitud autorizada creó una descarga');
SELECT is((
  SELECT row(usuario_id, tipo_operacion, filtro_sede_id, formato_archivo, cantidad_registros, disociado, alumnas_incluidas)::text
  FROM public.auditoria_accesos_descargas
  WHERE archivo_registro_id = 'a4100000-0000-0000-0000-000000000001'
), row('9e400000-0000-0000-0000-00000000000d'::uuid, 'descarga_archivo', 'e4a00000-0000-0000-0000-00000000000a'::uuid, 'PDF', 1, false, ARRAY['a4000000-0000-0000-0000-000000000001'::uuid])::text,
  'Identidad, rol efectivo, sede, formato y alumna se determinan en el servidor');
SELECT ok((SELECT archivo_ruta = 'a4000000-0000-0000-0000-000000000001/firma.pdf' AND fecha_hora IS NOT NULL
  FROM public.auditoria_accesos_descargas WHERE archivo_registro_id = 'a4100000-0000-0000-0000-000000000001'),
  'Conserva ruta original y fecha, no la URL firmada');

-- Roles de Storage: Gestión no abre autorizaciones; staff de la sede abre fotos;
-- Comunicación solamente las aptas, incluso de otra sede.
SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000a');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf')->>'code', '42501', 'Gestión no obtiene respaldos administrativos');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/interna.jpg')->>'ok', 'true', 'Gestión registra foto de su sede');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000009/otra.jpg')->>'code', '42501', 'Gestión no abre foto ajena');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/no-existe.jpg')->>'code', '42501', 'Registro sin objeto de Storage no autoriza');
SELECT is(public.registrar_descarga_archivo('otro_bucket', 'e4200000-0000-0000-0000-000000000001/apta.jpg')->>'code', '42501', 'Bucket no permitido');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/apta.jpg?token=NO_GUARDAR')->>'code', '42501', 'No acepta URL firmada ni tokens');
SELECT is(public.registrar_descarga_archivo(NULL, NULL)->>'code', '42501', 'Parámetros nulos no autorizan');

SELECT pg_temp.actuar_como('7e400000-0000-0000-0000-000000000001');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/apta.jpg')->>'ok', 'true', 'Tutora de la sede registra acceso a foto');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000009/otra.jpg')->>'code', '42501', 'Tutora no registra foto de otra sede');
SELECT is_empty($$ SELECT 1 FROM public.consultar_auditoria(p_tipo => 'descarga_archivo') $$, 'La tutora no consulta la bitácora');

SELECT pg_temp.actuar_como('7e400000-0000-0000-0000-000000000002');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/apta.jpg')->>'ok', 'true', 'Comunicación solo accede a fotos aptas');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/interna.jpg')->>'code', '42501', 'Comunicación no abre fotos internas');

SELECT pg_temp.actuar_como('5e400000-0000-0000-0000-000000000001');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf')->>'code', '42501', 'Alumna no abre el respaldo de Directiva');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000001/apta.jpg')->>'code', '42501', 'Alumna no abre evidencias');
SELECT is_empty($$ SELECT 1 FROM public.consultar_auditoria(p_tipo => 'descarga_archivo') $$, 'Alumna no consulta la bitácora');

SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000b');
SELECT is(public.registrar_descarga_archivo('evidencias', 'e4200000-0000-0000-0000-000000000009/otra.jpg')->>'ok', 'true', 'Gestión B registra su propia foto');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo')), 1::bigint, 'Gestión B no ve las descargas de A');

SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000a');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo')), 4::bigint, 'Gestión A ve solamente los cuatro eventos de A');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_limite => 2, p_offset => 2)), 2::bigint, 'Gestión A accede a la segunda página local');
SELECT ok((SELECT bool_and(sede_id = 'e4a00000-0000-0000-0000-00000000000a') FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_limite => 2, p_offset => 2)), 'La segunda página tampoco muestra otras sedes');
SELECT is_empty($$ SELECT 1 FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_limite => 2, p_offset => 4) $$, 'La paginación solo cuenta eventos autorizados');

SELECT ok((SELECT bool_and(sede_id = 'e4a00000-0000-0000-0000-00000000000a') FROM public.consultar_auditoria(p_tipo => 'descarga_archivo')), 'Todos los eventos de Gestión A pertenecen a su sede');
SELECT ok((SELECT detalle->>'ruta' IS NULL FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_rut => '27.140.001-2')), 'Gestión ve el evento de respaldo local, no su ruta');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_usuaria => 'aud.tutora.a')), 1::bigint, 'Filtrar por correo conserva el alcance');
SELECT is((public.exportar_reporte('nomina', p_formato => 'CSV')->>'total')::int, 1, 'RF-11 sigue exportando la nómina local');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'exportacion', p_usuaria => 'aud.gestion.a')), 1::bigint, 'La exportación sigue siendo otro tipo de evento');

SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(
  (SELECT count(*)
   FROM public.consultar_auditoria(
     p_tipo => 'descarga_archivo',
     p_usuaria => 'aud.'
   )),
  5::bigint,
  'Directiva ve accesos a archivos de todas las sedes'
);

SELECT is(
  (SELECT count(*)
   FROM public.consultar_auditoria(
     p_tipo => 'descarga_archivo',
     p_usuaria => 'aud.',
     p_limite => 2,
     p_offset => 0
   )),
  2::bigint,
  'Directiva: primera página de dos'
);

SELECT is(
  (SELECT count(*)
   FROM public.consultar_auditoria(
     p_tipo => 'descarga_archivo',
     p_usuaria => 'aud.',
     p_limite => 2,
     p_offset => 2
   )),
  2::bigint,
  'Directiva: segunda página de dos'
);

SELECT is(
  (SELECT count(*)
   FROM public.consultar_auditoria(
     p_tipo => 'descarga_archivo',
     p_usuaria => 'aud.',
     p_limite => 2,
     p_offset => 4
   )),
  1::bigint,
  'Directiva: última página parcial'
);

SELECT is_empty($$
  SELECT 1
  FROM public.consultar_auditoria(
    p_tipo => 'descarga_archivo',
    p_usuaria => 'aud.',
    p_limite => 2,
    p_offset => 6
  )
$$, 'No quedan más registros');

SELECT is_empty($$
  SELECT a.id
  FROM public.consultar_auditoria(
    p_tipo => 'descarga_archivo',
    p_usuaria => 'aud.',
    p_limite => 2,
    p_offset => 0
  ) a
  JOIN public.consultar_auditoria(
    p_tipo => 'descarga_archivo',
    p_usuaria => 'aud.',
    p_limite => 2,
    p_offset => 2
  ) b ON a.id = b.id
$$, 'Las páginas de datos estables no repiten eventos');

SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_rut => '27.140.001-2')), 1::bigint, 'TC-16: el RUT de la alumna encuentra su respaldo, no presume que aparece en fotos');
SELECT is((SELECT detalle->>'ruta' FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_rut => '27.140.001-2')), 'a4000000-0000-0000-0000-000000000001/firma.pdf', 'Directiva puede identificar el archivo solicitado');
SELECT ok((SELECT count(*) > 0 FROM public.consultar_auditoria(p_tipo => 'acceso_denegado', p_usuaria => 'aud.gestion.a') WHERE detalle->>'recurso' = 'registrar_descarga_archivo'), 'Los intentos denegados se consultan en la bitácora');

SELECT pg_temp.como_sistema();
SELECT ok((SELECT bool_and(tipo_operacion = 'descarga_archivo' AND archivo_clase_id IS NOT NULL AND cardinality(alumnas_incluidas) = 0 AND filtro_instancia_id IS NOT NULL)
   FROM public.auditoria_accesos_descargas WHERE archivo_bucket = 'evidencias'), 'Las fotos guardan clase y curso; no inventan identidades');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.auditoria_seguridad WHERE detalle::text LIKE '%NO_GUARDAR%'), 'No se copia el token rechazado en la auditoría');
-- Con historial en varias sedes, el respaldo no se atribuye arbitrariamente.
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado) VALUES
  ('e4300000-0000-0000-0000-000000000002', 'a4000000-0000-0000-0000-000000000001', 'e4100000-0000-0000-0000-00000000000b', 'activa');
SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000d', 'aal2');
SELECT is(public.registrar_descarga_archivo('autorizaciones', 'a4000000-0000-0000-0000-000000000001/firma.pdf')->>'ok', 'true', 'La Directiva sigue autorizada con alumna multisede');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_rut => '27.140.001-2') WHERE sede_id IS NULL), 1::bigint, 'El evento multisede se conserva sin atribución arbitraria');
SELECT pg_temp.actuar_como('9e400000-0000-0000-0000-00000000000a');
SELECT is((SELECT count(*) FROM public.consultar_auditoria(p_tipo => 'descarga_archivo', p_rut => '27.140.001-2')), 1::bigint, 'Gestión no ve el nuevo evento sin sede inequívoca');
SELECT pg_temp.como_sistema();
SELECT throws_ok($$ UPDATE public.auditoria_accesos_descargas SET archivo_ruta = 'otra' WHERE archivo_bucket IS NOT NULL $$, '42501', 'La bitácora de auditoría es inmutable: no se puede modificar ni eliminar.', 'Los eventos nuevos tampoco se modifican');
SELECT throws_ok($$ DELETE FROM public.auditoria_accesos_descargas WHERE archivo_bucket IS NOT NULL $$, '42501', 'La bitácora de auditoría es inmutable: no se puede modificar ni eliminar.', 'Los nuevos eventos tampoco se eliminan');

SELECT * FROM finish();
ROLLBACK;
