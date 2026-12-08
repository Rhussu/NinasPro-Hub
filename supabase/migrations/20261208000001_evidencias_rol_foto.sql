-- =============================================================================
-- Migration: 20261208000001_evidencias_rol_foto.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: «Recordar a» de las evidencias pendientes (US-20, RF-9) nombra
-- solo a quien tiene en esa clase un rol que toma la foto de evidencia.
--
--   - rol_tarea_tutor.toma_foto_evidencia: la Directiva marca en Ajustes →
--     Roles qué roles toman la foto. «Foto y Asistencia» la lleva desde ya.
--   - evidencias_pendientes.tutoras: las tutoras con ese rol en la clase. Si
--     nadie lo tiene, queda NULL y la app no muestra «Recordar a». El resto de
--     la vista no cambia: sigue listando las clases realizadas hace más de 48
--     horas sin foto.
-- =============================================================================

ALTER TABLE public.rol_tarea_tutor
  ADD COLUMN toma_foto_evidencia BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN public.rol_tarea_tutor.toma_foto_evidencia IS
  'Quien tiene este rol en una clase toma la foto de evidencia: es a quien Gestión le recuerda la foto pendiente (US-20).';

UPDATE public.rol_tarea_tutor SET toma_foto_evidencia = true WHERE codigo = 'foto_asistencia';

CREATE OR REPLACE VIEW public.evidencias_pendientes WITH (security_invoker = true) AS
SELECT
  c.id AS clase_id,
  c.instancia_curso_id,
  ic.sede_id,
  s.nombre AS sede_nombre,
  cu.nombre AS curso_nombre,
  ic.seccion,
  c.numero_sesion,
  c.fecha,
  pl.tema_titulo AS clase_tema,
  t.termino,
  floor(extract(epoch FROM now() - t.termino) / 3600)::int AS horas_sin_foto,
  (
    SELECT string_agg(n.nombre, ', ' ORDER BY n.nombre)
    FROM (
      SELECT DISTINCT nullif(btrim(concat_ws(' ', p.nombres, p.apellidos)), '') AS nombre
      FROM public.tareas_semanales_tutores ts
      JOIN public.rol_tarea_tutor r ON r.id = ts.rol_tarea_tutor_id AND r.toma_foto_evidencia
      JOIN public.perfiles p ON p.id = ts.tutor_id
      WHERE ts.clase_id = c.id
    ) n
  ) AS tutoras
FROM public.clases c
JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
JOIN public.sedes s ON s.id = ic.sede_id
JOIN public.cursos cu ON cu.id = ic.curso_id
LEFT JOIN public.planificacion_clases pl ON pl.clase_id = c.id
CROSS JOIN LATERAL (
  SELECT (c.fecha + coalesce(c.hora_fin, time '23:59')) AT TIME ZONE 'America/Santiago' AS termino
) t
WHERE c.estado = 'realizada'
  AND t.termino < now() - interval '48 hours'
  AND NOT EXISTS (SELECT 1 FROM public.evidencias_fotograficas e WHERE e.clase_id = c.id);

REVOKE ALL ON public.evidencias_pendientes FROM anon, public;
GRANT SELECT ON public.evidencias_pendientes TO authenticated;
