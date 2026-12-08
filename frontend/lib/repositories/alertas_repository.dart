import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'justificativos_repository.dart' show Resultado, fechaCorta;

/// Alerta de deserción con la alumna, su curso y el contacto de la apoderada (US-39, US-40)
@immutable
class AlertaDesercionDetalle {
  final String id;
  final String inscripcionId;
  final String alumnaId;
  final String alumnaNombre;
  final String alumnaRut;
  final String cursoCodigo;
  final String cursoNombre;
  final String sedeId;
  final String sedeNombre;
  /// Curso (instancia) al que pertenece; filtra el inicio de Gestión por el curso elegido
  final String? instanciaId;

  /// Última clase de la racha
  final int numeroSesion;
  final DateTime claseFecha;
  final int inasistenciasConsecutivas;

  final bool atendida;
  final DateTime? fechaContacto;
  final String? observacion;
  final String? atendidaPor;

  final String? apoderadoNombre;
  final String? apoderadoTelefono;
  final String? apoderadoCorreo;
  final String? apoderadoParentesco;
  final DateTime creadaEn;

  const AlertaDesercionDetalle({
    required this.id,
    required this.inscripcionId,
    required this.alumnaId,
    required this.alumnaNombre,
    required this.alumnaRut,
    required this.cursoCodigo,
    required this.cursoNombre,
    required this.sedeId,
    required this.sedeNombre,
    this.instanciaId,
    required this.numeroSesion,
    required this.claseFecha,
    required this.inasistenciasConsecutivas,
    this.atendida = false,
    this.fechaContacto,
    this.observacion,
    this.atendidaPor,
    this.apoderadoNombre,
    this.apoderadoTelefono,
    this.apoderadoCorreo,
    this.apoderadoParentesco,
    required this.creadaEn,
  });

  /// Clase #7 · 14/11/2026
  String get ultimaClase => 'Clase #$numeroSesion · ${fechaCorta(claseFecha)}';
}

/// Alumna preinscrita que lleva 2 o más sesiones sin la autorización de datos
/// del apoderado (RF-4 E1). Gestión la ve para contactar a la apoderada; la
/// autorización la registra la Directiva.
@immutable
class ConsentimientoPendiente {
  final String inscripcionId;
  final String alumnaId;
  final String alumnaNombre;
  final String instanciaId;
  final String sedeId;
  final String sedeNombre;
  final String cursoCodigo;
  final String cursoNombre;
  final int seccion;
  final DateTime fechaInscripcion;

  /// Sesiones no suspendidas desde la inscripción (2 o más)
  final int sesionesTranscurridas;

  /// 'pendiente' (sin respuesta) o 'no_otorgada'
  final String tratamientoDatos;

  final String? apoderadoNombre;
  final String? apoderadoTelefono;
  final String? apoderadoCorreo;

  const ConsentimientoPendiente({
    required this.inscripcionId,
    required this.alumnaId,
    required this.alumnaNombre,
    required this.instanciaId,
    required this.sedeId,
    required this.sedeNombre,
    required this.cursoCodigo,
    required this.cursoNombre,
    this.seccion = 1,
    required this.fechaInscripcion,
    required this.sesionesTranscurridas,
    this.tratamientoDatos = 'pendiente',
    this.apoderadoNombre,
    this.apoderadoTelefono,
    this.apoderadoCorreo,
  });

  bool get noOtorgada => tratamientoDatos == 'no_otorgada';

  /// "Sin respuesta del apoderado · 3 sesiones"
  String get resumen =>
      '${noOtorgada ? 'Autorización no otorgada' : 'Sin respuesta del apoderado'} · '
      '$sesionesTranscurridas ${sesionesTranscurridas == 1 ? 'sesión' : 'sesiones'} desde su inscripción';
}

/// Alertas de deserción de la sede y registro del contacto preventivo (US-39, US-40).
///
/// Las crea la base al guardar la asistencia (3 faltas seguidas sin
/// justificar). Las ve y atiende el Equipo de Gestión de la sede (y la
/// Directiva); las tutoras y las alumnas no las ven.
abstract class AlertasRepository {
  /// Sin atender primero, de la más reciente a la más antigua
  Future<List<AlertaDesercionDetalle>> alertas();

  /// Gestión registra lo que conversó con la apoderada: la alerta queda atendida
  Future<Resultado<void>> registrarContacto(String id, String observacion);

  /// Preinscritas de la sede sin consentimiento tras 2 sesiones (RF-4 E1),
  /// de la que lleva más sesiones a la que lleva menos
  Future<List<ConsentimientoPendiente>> consentimientosPendientes();
}

class MapeoAlertas {
  static DateTime? _fecha(Object? v) => v is String ? DateTime.parse(v) : null;

  /// Filas de la vista `alertas_detalle`
  static AlertaDesercionDetalle alerta(Map<String, dynamic> f) => AlertaDesercionDetalle(
    id: f['id'] as String,
    inscripcionId: f['inscripcion_id'] as String,
    alumnaId: f['alumna_id'] as String,
    alumnaNombre: '${f['alumna_nombres'] ?? ''} ${f['alumna_apellidos'] ?? ''}'.trim(),
    alumnaRut: f['alumna_rut'] as String? ?? '',
    cursoCodigo: f['curso_codigo'] as String? ?? '',
    cursoNombre: f['curso_nombre'] as String? ?? '',
    sedeId: f['sede_id'] as String,
    sedeNombre: f['sede_nombre'] as String? ?? '',
    instanciaId: f['instancia_curso_id'] as String?,
    numeroSesion: (f['numero_sesion'] as num).toInt(),
    claseFecha: DateTime.parse(f['clase_fecha'] as String),
    inasistenciasConsecutivas: (f['inasistencias_consecutivas'] as num).toInt(),
    atendida: f['atendida'] == true,
    fechaContacto: _fecha(f['fecha_contacto']),
    observacion: f['observacion_gestion'] as String?,
    atendidaPor: f['atendida_por_nombre'] as String?,
    apoderadoNombre: f['apoderado_nombre'] as String?,
    apoderadoTelefono: f['apoderado_telefono'] as String?,
    apoderadoCorreo: f['apoderado_correo'] as String?,
    apoderadoParentesco: f['apoderado_parentesco'] as String?,
    creadaEn: DateTime.parse(f['created_at'] as String).toLocal(),
  );
}

/// Filas de la RPC `consentimientos_pendientes` (migración 26)
class MapeoConsentimientos {
  static ConsentimientoPendiente pendiente(Map<String, dynamic> f) => ConsentimientoPendiente(
    inscripcionId: f['inscripcion_id'] as String,
    alumnaId: f['alumna_id'] as String,
    alumnaNombre: '${f['nombres'] ?? ''} ${f['apellidos'] ?? ''}'.trim(),
    instanciaId: f['instancia_id'] as String,
    sedeId: f['sede_id'] as String,
    sedeNombre: f['sede_nombre'] as String? ?? '',
    cursoCodigo: f['curso_codigo'] as String? ?? '',
    cursoNombre: f['curso_nombre'] as String? ?? '',
    seccion: (f['seccion'] as num?)?.toInt() ?? 1,
    fechaInscripcion: DateTime.parse(f['fecha_inscripcion'] as String),
    sesionesTranscurridas: (f['sesiones_transcurridas'] as num?)?.toInt() ?? 0,
    tratamientoDatos: f['tratamiento_datos'] as String? ?? 'pendiente',
    apoderadoNombre: f['apoderado_nombre'] as String?,
    apoderadoTelefono: f['apoderado_telefono'] as String?,
    apoderadoCorreo: f['apoderado_correo'] as String?,
  );
}

class SupabaseAlertasRepository implements AlertasRepository {
  final SupabaseClient _client;

  SupabaseAlertasRepository(this._client);

  @override
  Future<List<AlertaDesercionDetalle>> alertas() async {
    final filas = await _client
        .from('alertas_detalle')
        .select()
        .order('atendida', ascending: true)
        .order('created_at', ascending: false);
    return [for (final f in filas) MapeoAlertas.alerta(f)];
  }

  @override
  Future<Resultado<void>> registrarContacto(String id, String observacion) async {
    try {
      await _client.rpc('registrar_contacto_alerta', params: {'p_id': id, 'p_observacion': observacion.trim()});
      return const Resultado.ok();
    } on PostgrestException catch (e) {
      return Resultado.error(switch (e.code) {
        '22023' || '42501' || 'P0001' => e.message,
        _ => 'No pudimos registrar el contacto. Inténtalo nuevamente.',
      });
    }
  }

  @override
  Future<List<ConsentimientoPendiente>> consentimientosPendientes() async {
    final filas = await _client.rpc('consentimientos_pendientes') as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoConsentimientos.pendiente(f)];
  }
}
