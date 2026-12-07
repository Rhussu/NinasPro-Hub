import 'package:supabase_flutter/supabase_flutter.dart';

/// Registra la solicitud de acceso antes de pedir la URL a Storage (RF-12).
/// Un fallo de la RPC nunca debe producir una URL firmada desde la app.
/// No recibe la identidad, sede ni token; la base determina los permisos.
Future<void> registrarDescargaArchivo(
  SupabaseClient client, {
  required String bucket,
  required String ruta,
}) async {
  final respuesta = await client.rpc(
    'registrar_descarga_archivo',
    params: {'p_bucket': bucket, 'p_ruta': ruta},
  );
  if (respuesta is! Map || respuesta['ok'] != true) {
    throw StateError('No se pudo registrar el acceso al archivo.');
  }
}
