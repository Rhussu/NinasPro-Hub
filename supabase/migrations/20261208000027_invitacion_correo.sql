-- =============================================================================
-- Migration: 20261208000027_invitacion_correo.sql
-- Proyecto: Plataforma de Gestión Académica y Rendición - NiñasPro Hub
-- Descripción: Invitación por correo con enlace de un solo uso (RF-2).
--
-- La Edge Function invitar-cuenta autoriza el correo con autorizar_correo
-- (mismos privilegios y auditoría) y luego crea la cuenta con
-- auth.admin.inviteUserByEmail. El hook de registro la deja pasar porque la
-- autorización está vigente, y crear_perfil_desde_autorizacion crea el perfil
-- y marca la autorización como usada, igual que en "Primera vez".
--
-- La cuenta invitada todavía no tiene contraseña:
--   - estado_mi_cuenta() lo informa para que la app pida crearla al abrir el
--     enlace (o al volver a abrir la app con esa sesión).
--   - invitaciones_sin_activar() lista las autorizaciones cuya cuenta aún no
--     define su contraseña, para mostrarlas en "Accesos" y reenviar el correo.
-- =============================================================================

-- La cuenta se creó por invitación y todavía no define su contraseña
CREATE OR REPLACE FUNCTION public.cuenta_sin_contrasena(p_user auth.users)
RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = ''
AS $$
  SELECT p_user.invited_at IS NOT NULL AND coalesce(p_user.encrypted_password, '') = '';
$$;

REVOKE EXECUTE ON FUNCTION public.cuenta_sin_contrasena(auth.users) FROM anon, authenticated, public;

-- Igual que en la migración 10, con contrasena_pendiente
CREATE OR REPLACE FUNCTION public.estado_mi_cuenta()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'recuperacion_pendiente', EXISTS (SELECT 1 FROM public.recuperaciones_pendientes WHERE user_id = auth.uid()),
    'bloqueada', EXISTS (SELECT 1 FROM public.intentos_login WHERE user_id = auth.uid() AND bloqueada_en IS NOT NULL),
    -- La Directiva debe verificar su segundo factor en esta sesión
    'mfa_requerida', EXISTS (
      SELECT 1 FROM public.perfiles WHERE id = auth.uid() AND rol = 'directorio' AND activo
    ) AND NOT public.sesion_con_mfa(),
    -- Ya tiene un autenticador inscrito (si no, la app la guía a inscribirlo)
    'mfa_inscrita', EXISTS (
      SELECT 1 FROM auth.mfa_factors
      WHERE user_id = auth.uid() AND factor_type = 'totp' AND status = 'verified'
    ),
    -- Entró con el enlace de la invitación y aún no crea su contraseña (RF-2)
    'contrasena_pendiente', EXISTS (
      SELECT 1 FROM auth.users u WHERE u.id = auth.uid() AND public.cuenta_sin_contrasena(u)
    )
  );
$$;

-- Autorizaciones con la invitación enviada y la cuenta sin activar. Solo
-- entrega ids: los datos de cada autorización se leen con su política RLS.
-- enlace_abierto: ya abrió el enlace (el correo quedó confirmado), así que no
-- se puede reenviar la invitación; define su contraseña con "¿Olvidaste tu contraseña?".
CREATE OR REPLACE FUNCTION public.invitaciones_sin_activar()
RETURNS TABLE (autorizacion_id uuid, enlace_abierto boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT ca.id, u.email_confirmed_at IS NOT NULL
  FROM public.correos_autorizados ca
  JOIN auth.users u ON lower(u.email) = ca.correo
  WHERE ca.usado_en IS NOT NULL
    AND public.cuenta_sin_contrasena(u)
    AND (public.is_directorio() OR (ca.rol = 'alumna' AND public.gestiona_sede(ca.sede_id)));
$$;

REVOKE EXECUTE ON FUNCTION public.invitaciones_sin_activar() FROM anon, public;
GRANT EXECUTE ON FUNCTION public.invitaciones_sin_activar() TO authenticated;
