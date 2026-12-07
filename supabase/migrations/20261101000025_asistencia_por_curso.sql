-- =============================================================================
-- Migration: 20261101000025_asistencia_por_curso.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Asistencia clase a clase de cada curso para el gráfico
-- «Asistencia por clase» del dashboard de la Directiva (RF-10).
--
--   - asistencia_por_curso(): una fila por instancia y fecha de clase realizada,
--     con presentes y registros. Es el mismo criterio que asistencia_por_clase()
--     (migración 20), pero por instancia; el dashboard suma estas filas para las
--     líneas Nacional y Por sede.
--   - vigente: hoy está entre el inicio y el término de la instancia. Con esto
--     el dashboard filtra los cursos Activos, Inactivos o Todos.
--   - Igual que resumen_cursos(), excluye las instancias con activo = false.
--   - Solo lectura; cada usuaria ve las sedes que gestiona (la Directiva, todas).
--     No cambia tablas.
-- =============================================================================

DROP FUNCTION IF EXISTS public.asistencia_por_curso();

CREATE FUNCTION public.asistencia_por_curso()
RETURNS TABLE (
  instancia_id uuid,
  sede_id uuid,
  sede_nombre text,
  curso_codigo text,
  curso_nombre text,
  seccion int,
  periodo text,
  vigente boolean,
  fecha date,
  presentes int,
  total int
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT ic.id, s.id, s.nombre::text, cu.codigo::text, cu.nombre::text, ic.seccion::int,
         ic.periodo_academico::text,
         (ic.fecha_inicio <= public.hoy_chile() AND ic.fecha_termino >= public.hoy_chile()),
         c.fecha,
         (count(*) FILTER (WHERE aa.estado = 'presente'))::int,
         count(*)::int
  FROM public.asistencia_alumnas aa
  JOIN public.clases c ON c.id = aa.clase_id
  JOIN public.instancias_curso ic ON ic.id = c.instancia_curso_id
  JOIN public.sedes s ON s.id = ic.sede_id
  JOIN public.cursos cu ON cu.id = ic.curso_id
  WHERE c.estado = 'realizada' AND ic.activo AND public.gestiona_sede(s.id)
  GROUP BY ic.id, s.id, s.nombre, cu.codigo, cu.nombre, ic.seccion, ic.periodo_academico,
           ic.fecha_inicio, ic.fecha_termino, c.fecha
  ORDER BY c.fecha, s.nombre, cu.codigo, ic.seccion;
$$;

REVOKE ALL ON FUNCTION public.asistencia_por_curso() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.asistencia_por_curso() TO authenticated;
