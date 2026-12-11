-- =============================================================================
-- Migration: 20261211000028_accesos_coordinados.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Accesos coordinado con las fichas del voluntariado y las cargas
--              masivas (US-04, US-30, RF-2).
--
--   - La ficha del voluntariado es la fuente de verdad del staff: autorizar a
--     una tutora o a Gestión desde Accesos crea su ficha con la misma lógica
--     de la carga (importar_voluntarias). Un RUT que ya tiene ficha, cuenta o
--     una autorización pendiente no se vuelve a autorizar con otro correo.
--   - Las autorizaciones que dejan las cargas masivas (voluntariado y alumnas)
--     se pueden invitar por correo desde Accesos: correo_para_invitar valida
--     la de cualquier origen, para enviar la invitación o reenviarla.
--   - Solo la Directiva maneja Accesos: invitaciones_sin_activar deja de
--     considerar a Gestión.
--   - Datos existentes: se borran las autorizaciones pendientes del staff que
--     contradicen una ficha o una cuenta con su RUT, y se crean las fichas que
--     faltan (autorizaciones de Accesos y cuentas del staff sin ficha).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. AUTORIZAR UN CORREO DESDE ACCESOS (US-04)
-- -----------------------------------------------------------------------------
-- Igual que en la migración 14, con estos cambios:
--   - Alumna: no se autoriza si ya tiene una autorización pendiente con otro correo.
--   - Staff: el RUT debe ser válido y no tener ficha, cuenta ni autorización
--     pendiente; la ficha se crea con importar_voluntarias, que también
--     autoriza su correo (autorizar_correo_voluntaria).
CREATE OR REPLACE FUNCTION public.autorizar_correo(
  p_correo text,
  p_rol public.rol_usuario,
  p_sede_id uuid DEFAULT NULL,
  p_alumna_id uuid DEFAULT NULL,
  p_rut text DEFAULT NULL,
  p_nombres text DEFAULT NULL,
  p_apellidos text DEFAULT NULL,
  p_es_lider_sede boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_actor public.rol_usuario := public.current_user_role();
  v_correo text := lower(btrim(coalesce(p_correo, '')));
  v_rut text := nullif(btrim(coalesce(p_rut, '')), '');
  v_alumna public.alumnas;
  v_ficha public.voluntarios_detalle;
  v_pendiente public.correos_autorizados;
  v_carga jsonb;
  v_fila public.correos_autorizados;
BEGIN
  IF v_actor IS DISTINCT FROM 'directorio' THEN
    PERFORM public.registrar_evento_seguridad(
      'autorizacion_denegada',
      auth.uid(),
      v_correo,
      jsonb_build_object(
        'rol_actor', v_actor,
        'rol_solicitado', p_rol,
        'sede_id', p_sede_id,
        'alumna_id', p_alumna_id
      )
    );
    PERFORM set_config('response.status', '403', true);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'No tienes permiso para autorizar este acceso. El intento quedó registrado.'
    );
  END IF;

  IF v_correo !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN
    RAISE EXCEPTION 'Revisa el formato del correo.';
  END IF;

  IF p_rol = 'alumna' THEN
    IF p_alumna_id IS NULL OR p_sede_id IS NULL THEN
      RAISE EXCEPTION 'Elige la alumna y su sede.';
    END IF;
    SELECT * INTO v_alumna FROM public.alumnas WHERE id = p_alumna_id;
    IF v_alumna.id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.inscripciones i
      JOIN public.instancias_curso ic ON ic.id = i.instancia_curso_id
      WHERE i.alumna_id = p_alumna_id AND ic.sede_id = p_sede_id
    ) THEN
      RAISE EXCEPTION 'La alumna no está inscrita en esa sede.';
    END IF;
    IF v_alumna.perfil_usuario_id IS NOT NULL THEN
      RAISE EXCEPTION 'La alumna ya tiene una cuenta.';
    END IF;
    SELECT * INTO v_pendiente FROM public.correos_autorizados
    WHERE alumna_id = p_alumna_id AND usado_en IS NULL AND expira_en > timezone('utc'::text, now())
    LIMIT 1;
    IF v_pendiente.id IS NOT NULL AND v_pendiente.correo <> v_correo THEN
      RAISE EXCEPTION 'La alumna ya tiene una autorización pendiente con el correo %: envíale la invitación desde la lista de Accesos.',
        v_pendiente.correo;
    END IF;
  ELSE
    IF v_correo NOT LIKE '%@ninaspro.cl' THEN
      RAISE EXCEPTION 'El voluntariado usa su correo institucional @ninaspro.cl.';
    END IF;
    IF v_rut IS NULL OR nullif(btrim(p_nombres), '') IS NULL OR nullif(btrim(p_apellidos), '') IS NULL THEN
      RAISE EXCEPTION 'Completa el RUT, los nombres y los apellidos.';
    END IF;
    IF NOT public.rut_valido(v_rut) THEN
      RAISE EXCEPTION 'Revisa el RUT: el dígito verificador no corresponde.';
    END IF;
    v_rut := public.formatear_rut(v_rut);
    IF p_rol <> 'directorio' AND p_sede_id IS NULL THEN
      RAISE EXCEPTION 'Elige la sede.';
    END IF;
    IF p_sede_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.sedes WHERE id = p_sede_id) THEN
      RAISE EXCEPTION 'Elige la sede.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.perfiles WHERE public.normalizar_rut(rut) = public.normalizar_rut(v_rut)) THEN
      RAISE EXCEPTION 'Ya existe una cuenta con el RUT %.', v_rut;
    END IF;
  END IF;

  IF p_es_lider_sede AND p_rol <> 'equipo_gestion' THEN
    RAISE EXCEPTION 'Solo el Equipo de Gestión puede liderar una sede.';
  END IF;

  IF EXISTS (SELECT 1 FROM auth.users WHERE lower(email) = v_correo) THEN
    RAISE EXCEPTION 'Ya existe una cuenta con el correo %.', v_correo;
  END IF;

  DELETE FROM public.correos_autorizados
  WHERE correo = v_correo AND usado_en IS NULL AND expira_en <= timezone('utc'::text, now());
  IF EXISTS (SELECT 1 FROM public.correos_autorizados WHERE correo = v_correo AND usado_en IS NULL) THEN
    RAISE EXCEPTION 'El correo % ya tiene una autorización pendiente: envíale la invitación desde la lista de Accesos.', v_correo;
  END IF;

  IF p_rol <> 'alumna' THEN
    -- El RUT ya está en el voluntariado: se trabaja desde su ficha
    SELECT * INTO v_ficha FROM public.voluntarios_detalle
    WHERE public.normalizar_rut(rut) = public.normalizar_rut(v_rut);
    IF v_ficha.id IS NOT NULL THEN
      IF v_ficha.fecha_salida IS NOT NULL THEN
        RAISE EXCEPTION 'El RUT % tiene ficha en Voluntariado y está retirada: reincorpórala desde Voluntariado.', v_rut;
      END IF;
      RAISE EXCEPTION 'El RUT % ya tiene ficha en Voluntariado con el correo %: envíale la invitación desde la lista de Accesos (o renueva su autorización en Voluntariado).',
        v_rut, v_ficha.correo;
    END IF;
    -- Otra autorización pendiente con el mismo RUT y otro correo
    SELECT * INTO v_pendiente FROM public.correos_autorizados
    WHERE public.normalizar_rut(coalesce(rut, '')) = public.normalizar_rut(v_rut)
      AND usado_en IS NULL AND expira_en > timezone('utc'::text, now())
    LIMIT 1;
    IF v_pendiente.id IS NOT NULL THEN
      RAISE EXCEPTION 'El RUT % ya tiene una autorización pendiente con el correo %: envíale la invitación desde la lista de Accesos.',
        v_rut, v_pendiente.correo;
    END IF;
  END IF;

  IF p_rol IN ('tutora', 'equipo_gestion') THEN
    -- La ficha es la fuente de verdad del staff: se crea con la carga individual,
    -- que valida igual que la masiva y autoriza el correo de la ficha
    v_carga := public.importar_voluntarias(
      p_sede_id,
      jsonb_build_array(jsonb_build_object(
        'fila', 1,
        'rut', v_rut,
        'nombres', btrim(p_nombres),
        'apellidos', btrim(p_apellidos),
        'correo', v_correo,
        'rol', p_rol::text
      )),
      false
    );
    IF v_carga -> 'filas' -> 0 ->> 'estado' IS DISTINCT FROM 'nueva' THEN
      RAISE EXCEPTION '%', coalesce(v_carga -> 'filas' -> 0 ->> 'motivo', 'No pudimos crear la ficha del voluntariado.');
    END IF;

    UPDATE public.correos_autorizados
    SET es_lider_sede = coalesce(p_es_lider_sede, false),
        autorizado_por = auth.uid()
    WHERE correo = v_correo AND usado_en IS NULL
    RETURNING * INTO v_fila;
    IF v_fila.id IS NULL THEN
      RAISE EXCEPTION 'No pudimos autorizar el correo %.', v_correo;
    END IF;
    RETURN to_jsonb(v_fila);
  END IF;

  INSERT INTO public.correos_autorizados
    (correo, rol, sede_id, alumna_id, rut, nombres, apellidos, es_lider_sede, autorizado_por)
  VALUES (
    v_correo,
    p_rol,
    CASE WHEN p_rol = 'directorio' THEN NULL ELSE p_sede_id END,
    CASE WHEN p_rol = 'alumna' THEN p_alumna_id END,
    CASE WHEN p_rol = 'alumna' THEN NULL ELSE v_rut END,
    CASE WHEN p_rol = 'alumna' THEN NULL ELSE btrim(p_nombres) END,
    CASE WHEN p_rol = 'alumna' THEN NULL ELSE btrim(p_apellidos) END,
    coalesce(p_es_lider_sede, false),
    auth.uid()
  )
  RETURNING * INTO v_fila;

  RETURN to_jsonb(v_fila);
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. CORREO PARA ENVIAR O REENVIAR LA INVITACIÓN (RF-2)
-- -----------------------------------------------------------------------------
-- La Edge Function invitar-cuenta la llama con la sesión de la Directiva antes
-- de auth.admin.inviteUserByEmail. Sirve para cualquier autorización:
--   - pendiente y vigente (de Accesos o de una carga masiva): la invitación
--     crea la cuenta, que el hook deja pasar y el trigger marca como usada;
--   - usada por una invitación cuyo enlace aún no se abre: se reenvía.
-- Devuelve {"correo"}. Sin permiso responde {"code": "42501", "message"} (403)
-- en vez de lanzar el error, para que el intento quede en la auditoría.
CREATE OR REPLACE FUNCTION public.correo_para_invitar(p_autorizacion_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_aut public.correos_autorizados;
  v_usuario auth.users;
BEGIN
  SELECT * INTO v_aut FROM public.correos_autorizados WHERE id = p_autorizacion_id;

  IF NOT public.is_directorio() THEN
    PERFORM public.registrar_evento_seguridad(
      'autorizacion_denegada',
      auth.uid(),
      v_aut.correo,
      jsonb_build_object('rol_actor', public.current_user_role(), 'accion', 'invitar', 'autorizacion_id', p_autorizacion_id)
    );
    PERFORM set_config('response.status', '403', true);
    RETURN jsonb_build_object(
      'code', '42501',
      'message', 'No tienes permiso para enviar invitaciones. El intento quedó registrado.'
    );
  END IF;

  IF v_aut.id IS NULL THEN
    RAISE EXCEPTION 'La autorización ya no existe.';
  END IF;

  SELECT * INTO v_usuario FROM auth.users WHERE lower(email) = v_aut.correo;

  IF v_aut.usado_en IS NULL THEN
    IF v_aut.expira_en <= timezone('utc'::text, now()) THEN
      RAISE EXCEPTION 'La autorización de % venció: renuévala antes de invitar.', v_aut.correo;
    END IF;
    IF v_usuario.id IS NOT NULL THEN
      RAISE EXCEPTION 'Ya existe una cuenta con el correo %.', v_aut.correo;
    END IF;
    RETURN jsonb_build_object('correo', v_aut.correo);
  END IF;

  IF v_usuario.id IS NULL OR NOT public.cuenta_sin_contrasena(v_usuario) THEN
    RAISE EXCEPTION 'La cuenta de % ya está activa.', v_aut.correo;
  END IF;
  IF v_usuario.email_confirmed_at IS NOT NULL THEN
    RAISE EXCEPTION 'Ya abrió la invitación. Para crear su contraseña puede usar "¿Olvidaste tu contraseña?" con su correo.';
  END IF;
  RETURN jsonb_build_object('correo', v_aut.correo);
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. INVITACIONES SIN ACTIVAR: SOLO LA DIRECTIVA
-- -----------------------------------------------------------------------------
-- Igual que en la migración 27, sin Gestión: Accesos es solo de la Directiva
CREATE OR REPLACE FUNCTION public.invitaciones_sin_activar()
RETURNS TABLE (autorizacion_id uuid, enlace_abierto boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT ca.id, u.email_confirmed_at IS NOT NULL
  FROM public.correos_autorizados ca
  JOIN auth.users u ON lower(u.email) = ca.correo
  WHERE ca.usado_en IS NOT NULL
    AND public.cuenta_sin_contrasena(u)
    AND public.is_directorio();
$$;

-- -----------------------------------------------------------------------------
-- 4. DATOS EXISTENTES
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_n int;
BEGIN
  -- 4a. Autorizaciones pendientes del staff que no podrían crear una cuenta
  -- coherente: su RUT ya tiene cuenta, o tiene ficha con otro correo, o hay otra
  -- pendiente más reciente con el mismo RUT (sin ficha)
  WITH staff AS (
    SELECT ca.id, ca.correo, public.normalizar_rut(ca.rut) AS rut_n,
           row_number() OVER (PARTITION BY public.normalizar_rut(ca.rut) ORDER BY ca.created_at DESC, ca.id) AS orden
    FROM public.correos_autorizados ca
    WHERE ca.usado_en IS NULL AND ca.rol IN ('tutora', 'equipo_gestion') AND coalesce(ca.rut, '') <> ''
  ), sobran AS (
    SELECT s.id FROM staff s
    LEFT JOIN public.voluntarios_detalle v ON public.normalizar_rut(v.rut) = s.rut_n
    WHERE EXISTS (SELECT 1 FROM public.perfiles p WHERE public.normalizar_rut(p.rut) = s.rut_n)
       OR (v.id IS NOT NULL AND v.correo <> s.correo)
       OR (v.id IS NULL AND s.orden > 1)
  )
  DELETE FROM public.correos_autorizados ca USING sobran WHERE ca.id = sobran.id;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RAISE NOTICE 'Autorizaciones pendientes del staff incoherentes borradas: %', v_n;

  -- 4b. Fichas para las autorizaciones pendientes del staff dadas desde Accesos
  INSERT INTO public.voluntarios_detalle (rut, nombres, apellidos, correo, rol, sede_id, fecha_ingreso)
  SELECT public.formatear_rut(ca.rut), ca.nombres, ca.apellidos, ca.correo, ca.rol, ca.sede_id,
         least((ca.created_at AT TIME ZONE 'America/Santiago')::date, public.hoy_chile())
  FROM public.correos_autorizados ca
  WHERE ca.usado_en IS NULL AND ca.rol IN ('tutora', 'equipo_gestion')
    AND coalesce(ca.rut, '') <> '' AND ca.nombres IS NOT NULL AND ca.apellidos IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE public.normalizar_rut(v.rut) = public.normalizar_rut(ca.rut))
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE v.correo = ca.correo);
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RAISE NOTICE 'Fichas creadas para autorizaciones pendientes del staff: %', v_n;

  -- 4c. Cuentas del staff sin ficha: se vincula la ficha con su RUT y su correo,
  -- o se crea (completar_ficha_voluntaria toma los datos del perfil y su sede)
  UPDATE public.voluntarios_detalle v
  SET perfil_id = p.id
  FROM public.perfiles p
  WHERE v.perfil_id IS NULL
    AND p.rol IN ('tutora', 'equipo_gestion')
    AND public.normalizar_rut(v.rut) = public.normalizar_rut(p.rut)
    AND v.correo = lower(p.correo)
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle o WHERE o.perfil_id = p.id);
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RAISE NOTICE 'Fichas vinculadas a su cuenta: %', v_n;

  INSERT INTO public.voluntarios_detalle (perfil_id, fecha_ingreso)
  SELECT p.id, least((p.created_at AT TIME ZONE 'America/Santiago')::date, public.hoy_chile())
  FROM public.perfiles p
  WHERE p.rol IN ('tutora', 'equipo_gestion')
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE v.perfil_id = p.id)
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE public.normalizar_rut(v.rut) = public.normalizar_rut(p.rut))
    AND NOT EXISTS (SELECT 1 FROM public.voluntarios_detalle v WHERE v.correo = lower(p.correo));
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RAISE NOTICE 'Fichas creadas para cuentas del staff: %', v_n;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. PERMISOS DE LAS FUNCIONES
-- -----------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.correo_para_invitar(uuid) FROM anon, public;
GRANT EXECUTE ON FUNCTION public.correo_para_invitar(uuid) TO authenticated;
