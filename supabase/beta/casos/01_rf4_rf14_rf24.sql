-- =============================================================================
-- Datos de prueba de la BETA para RF-4, RF-14 y RF-24 (migración 26).
-- Los datos ficticios de la beta se cargaron una sola vez (17-11) y no traen
-- los casos que agregó el PR de Rama_Coni a seed.sql. Además, con las fechas de
-- ese día, el curso de PCB Beauchef ya terminó (5-12), así que estos casos van
-- en la Sede San Joaquín, cuyo curso sigue activo.
--
-- Uso: Actions → «CD - Deploy Supabase» → Run workflow en premain con
-- cargar_casos_prueba=true. También se puede pegar en el SQL Editor de la beta.
-- Se puede ejecutar más de una vez: no duplica nada.
--
-- Cuentas para revisar:
--   valeria.troncoso.f@ninaspro.cl  Gestión San Joaquín → ve a Josefa en «Consentimientos pendientes»
--   fernanda.pizarro@ninaspro.cl    Tutora San Joaquín  → designada para pasar la lista de tutoras
--   valentina.soto@correo.cl        Alumna Beauchef     → «Mis cursos anteriores» (Desarrollo Web)
-- =============================================================================
BEGIN;

-- RF-4: Josefa se preinscribió en PCB San Joaquín hace 3 semanas y su apoderado
-- aún no firma (3 sesiones transcurridas)
INSERT INTO public.apoderados (id, nombres, apellidos, correo, telefono, parentesco)
VALUES ('e1a2b3c4-0000-5000-8000-000000000030', 'Rodrigo', 'Pérez Lillo', 'rodrigo.perez@correo.cl', '+56 9 5555 0101', 'Apoderado/a')
ON CONFLICT DO NOTHING;
INSERT INTO public.alumnas (id, rut, nombres, apellidos, fecha_nacimiento, establecimiento_educacional, curso_escolar, apoderado_id)
VALUES ('e1a2b3c4-0000-5000-8000-000000000031', '23.456.789-6', 'Josefa', 'Pérez Rojas', '2012-06-15', 'Liceo demo', '1° medio', 'e1a2b3c4-0000-5000-8000-000000000030')
ON CONFLICT DO NOTHING;
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion)
VALUES ('e1a2b3c4-0000-5000-8000-000000000032', 'e1a2b3c4-0000-5000-8000-000000000031', '3a5ad0ad-2a99-50e2-8307-e0b7e8f6eb76', 'preinscrita', current_date - 21)
ON CONFLICT DO NOTHING;

-- RF-14: Valentina egresó de Desarrollo Web en Beauchef el período anterior
-- (4 clases: presente, presente, ausente, presente; 12 ejercicios; 2.º lugar)
INSERT INTO public.instancias_curso (id, curso_id, sede_id, periodo_academico, fecha_inicio, fecha_termino, activo)
VALUES ('e1a2b3c4-0000-5000-8000-000000000001', '815c420d-9425-5207-bbe0-1bbd7661a69d', '86e8126c-4085-5643-8d87-3ee4ed689f96',
        (extract(year FROM current_date)::int - 1)::text || '-2', current_date - 7 * 52, current_date - 7 * 48, false)
ON CONFLICT DO NOTHING;
INSERT INTO public.clases (id, instancia_curso_id, numero_sesion, fecha, hora_inicio, hora_fin, estado, fecha_realizacion)
SELECT ('e1a2b3c4-0000-5000-8000-00000000001' || n)::uuid, 'e1a2b3c4-0000-5000-8000-000000000001', n,
       current_date - 7 * (52 - n), '10:00', '13:00', 'realizada', (current_date - 7 * (52 - n))::timestamptz
FROM generate_series(1, 4) AS n
ON CONFLICT DO NOTHING;
INSERT INTO public.planificacion_clases (clase_id, tema_titulo, publicado_para_alumnas, creado_por)
SELECT ('e1a2b3c4-0000-5000-8000-00000000001' || n)::uuid,
       (ARRAY['Mi primera página: estructura HTML', 'Estilos con CSS', 'Flexbox', 'Publicar mi sitio'])[n], true,
       (SELECT id FROM auth.users WHERE email = 'directiva@ninaspro.cl')
FROM generate_series(1, 4) AS n
ON CONFLICT DO NOTHING;
INSERT INTO public.inscripciones (id, alumna_id, instancia_curso_id, estado, fecha_inscripcion)
VALUES ('e1a2b3c4-0000-5000-8000-000000000020', '62791f53-841e-506c-bd78-17df2de237b4', 'e1a2b3c4-0000-5000-8000-000000000001',
        'egresada', current_date - 7 * 52)
ON CONFLICT DO NOTHING;
INSERT INTO public.asistencia_alumnas (clase_id, inscripcion_id, estado, registrado_por)
SELECT ('e1a2b3c4-0000-5000-8000-00000000001' || n)::uuid, 'e1a2b3c4-0000-5000-8000-000000000020',
       CASE WHEN n = 3 THEN 'ausente' ELSE 'presente' END::public.estado_asistencia,
       (SELECT id FROM auth.users WHERE email = 'directiva@ninaspro.cl')
FROM generate_series(1, 4) AS n
ON CONFLICT DO NOTHING;
INSERT INTO public.participacion_clase (clase_id, inscripcion_id, ejercicios_completados, participo_activa, podio_kahoot, registrado_por)
VALUES ('e1a2b3c4-0000-5000-8000-000000000014', 'e1a2b3c4-0000-5000-8000-000000000020', 12, true, 2,
        (SELECT id FROM auth.users WHERE email = 'directiva@ninaspro.cl'))
ON CONFLICT DO NOTHING;

-- RF-24: Fernanda Pizarro tiene «Foto y Asistencia» (pasa la lista de tutoras)
-- en la última clase realizada y en la próxima de PCB San Joaquín
UPDATE public.rol_tarea_tutor SET pasa_lista_tutoras = true WHERE codigo IN ('registro_asistencia', 'foto_asistencia');
INSERT INTO public.tareas_semanales_tutores (clase_id, tutor_id, rol_tarea_tutor_id, completada)
SELECT cl.id, '34151514-aeca-5778-b1fe-e141cc035af5', '62387432-fd3f-5337-87e4-ad655844367e', false
FROM (
  (SELECT id FROM public.clases
   WHERE instancia_curso_id = '3a5ad0ad-2a99-50e2-8307-e0b7e8f6eb76' AND estado <> 'suspendida' AND fecha < current_date
   ORDER BY fecha DESC LIMIT 1)
  UNION ALL
  (SELECT id FROM public.clases
   WHERE instancia_curso_id = '3a5ad0ad-2a99-50e2-8307-e0b7e8f6eb76' AND estado <> 'suspendida' AND fecha >= current_date
   ORDER BY fecha LIMIT 1)
) AS cl
ON CONFLICT DO NOTHING;

COMMIT;

-- Comprobación: debe mostrar 1 en cada fila
SELECT 'Josefa preinscrita' AS caso, count(*) FROM public.inscripciones WHERE id = 'e1a2b3c4-0000-5000-8000-000000000032'
UNION ALL SELECT 'Curso anterior de Valentina', count(*) FROM public.inscripciones WHERE id = 'e1a2b3c4-0000-5000-8000-000000000020'
UNION ALL SELECT 'Fernanda designada (próxima clase)', count(*)
  FROM public.tareas_semanales_tutores t JOIN public.clases c ON c.id = t.clase_id
  WHERE t.tutor_id = '34151514-aeca-5778-b1fe-e141cc035af5' AND t.rol_tarea_tutor_id = '62387432-fd3f-5337-87e4-ad655844367e'
    AND c.fecha >= current_date;
