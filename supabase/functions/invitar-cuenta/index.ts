// Invitación por correo con enlace de un solo uso (RF-2).
//
// La autorización sigue en SQL: autorizar_correo se llama con la sesión de
// quien invita, así que valida sus privilegios y registra el intento sin
// permiso (403) igual que desde la app. Esta función solo agrega el envío del
// correo, que necesita la clave de servicio (auth.admin.inviteUserByEmail).
//
// POST { accion: "invitar", redirect_to, autorizacion: { p_correo, p_rol, ... } }
// POST { accion: "reenviar", redirect_to, autorizacion_id }
// 200 { autorizacion_id, invitacion_enviada, aviso? } · error { code, message }

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const sinEnvio =
  "Autorizamos el correo, pero no pudimos enviar la invitación. Puede crear su cuenta desde " +
  '"Primera vez: crear mi cuenta" o puedes reenviarla más tarde.';

function responder(cuerpo: unknown, status = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function error(code: string, message: string, status: number): Response {
  return responder({ code, message }, status);
}

/** Error de PostgREST de la RPC: 403 para los permisos, 400 para las validaciones */
function errorRpc(e: { code?: string; message?: string }): Response {
  const code = e.code ?? "";
  if (code === "42501") return error(code, e.message ?? "No tienes permiso.", 403);
  if (code === "P0001") return error(code, e.message ?? "Revisa los datos.", 400);
  return error(code || "500", "No pudimos completar la operación. Inténtalo nuevamente.", 500);
}

async function invitar(admin: SupabaseClient, correo: string, redirectTo?: string) {
  const { error: e } = await admin.auth.admin.inviteUserByEmail(correo, { redirectTo });
  if (e) console.error("inviteUserByEmail", e.status, e.code, e.message);
  return !e;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return error("405", "Método no permitido.", 405);

  const jwt = req.headers.get("Authorization");
  if (!jwt) return error("401", "Inicia sesión para continuar.", 401);

  let cuerpo: Record<string, unknown>;
  try {
    cuerpo = await req.json();
  } catch {
    return error("400", "Solicitud mal formada.", 400);
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  // Con la sesión de quien invita: la base decide qué puede autorizar y ver
  const usuaria = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: jwt } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const redirectTo = typeof cuerpo.redirect_to === "string" ? cuerpo.redirect_to : undefined;

  if (cuerpo.accion === "reenviar") {
    const id = cuerpo.autorizacion_id;
    if (typeof id !== "string") return error("400", "Falta la autorización.", 400);
    const { data: fila } = await usuaria.from("correos_autorizados").select("id, correo").eq("id", id).maybeSingle();
    const { data: sinActivar, error: e } = await usuaria.rpc("invitaciones_sin_activar");
    if (e) return errorRpc(e);
    const invitacion = (sinActivar as { autorizacion_id: string; enlace_abierto: boolean }[] | null)?.find(
      (i) => i.autorizacion_id === id,
    );
    if (!fila || !invitacion) {
      return error("P0001", "Esta cuenta ya está activa o no tienes permiso para reenviar su invitación.", 400);
    }
    if (invitacion.enlace_abierto) {
      return error(
        "P0001",
        'Ya abrió la invitación. Para crear su contraseña puede usar "¿Olvidaste tu contraseña?" con su correo.',
        400,
      );
    }
    const enviada = await invitar(admin, fila.correo, redirectTo);
    if (!enviada) return error("500", "No pudimos reenviar la invitación. Inténtalo más tarde.", 502);
    return responder({ autorizacion_id: id, invitacion_enviada: true });
  }

  const params = cuerpo.autorizacion;
  if (typeof params !== "object" || params === null) return error("400", "Faltan los datos del acceso.", 400);
  const { data: fila, error: e } = await usuaria.rpc("autorizar_correo", params);
  if (e) return errorRpc(e);
  const autorizacion = fila as { id?: string; correo?: string; code?: string; message?: string };
  // 403 de autorizar_correo con su mensaje (el intento ya quedó en la auditoría)
  if (autorizacion.code) return errorRpc(autorizacion);

  // Si el correo no sale, la autorización queda vigente para "Primera vez"
  const enviada = await invitar(admin, autorizacion.correo!, redirectTo);
  return responder({
    autorizacion_id: autorizacion.id,
    invitacion_enviada: enviada,
    ...(enviada ? {} : { aviso: sinEnvio }),
  });
});
