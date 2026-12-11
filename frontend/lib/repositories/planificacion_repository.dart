import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/hub_models.dart' show RecursoEducativo;
import 'justificativos_repository.dart' show Resultado;

export '../models/hub_models.dart' show RecursoEducativo;
export 'justificativos_repository.dart' show Resultado;

/// Tipo de recurso de una clase (RF-13). El valor es el que guarda la base.
enum TipoRecurso {
  slides('slides', 'Diapositivas'),
  guia('guia', 'Guía'),
  codigo('codigo', 'Código'),
  ejercicios('ejercicios', 'Ejercicios'),
  video('video', 'Video'),
  otro('otro', 'Otro');

  final String valorDb;
  final String etiqueta;

  const TipoRecurso(this.valorDb, this.etiqueta);

  static TipoRecurso desdeDb(Object? valor) =>
      values.firstWhere((t) => t.valorDb == valor, orElse: () => TipoRecurso.otro);
}

/// Un recurso del formulario del editor: título, tipo y enlace https
@immutable
class RecursoPlanificado {
  final String titulo;
  final TipoRecurso tipo;
  final String url;

  const RecursoPlanificado({required this.titulo, required this.tipo, required this.url});

  Map<String, String> toJson() => {'titulo': titulo.trim(), 'tipo': tipo.valorDb, 'url': url.trim()};
}

/// Planificación de una clase del curso: tema, descripción, recursos y si la ven las alumnas (RF-13)
@immutable
class PlanificacionClase {
  final String claseId;
  final int numeroSesion;
  final DateTime fecha;
  final String estado; // 'programada' | 'realizada' | 'suspendida'
  final bool esEspecial;

  /// null si la clase aún no tiene planificación
  final String? tema;
  final String? descripcion;
  final bool publicado;
  final DateTime? actualizadoEn;
  final List<RecursoEducativo> recursos;

  const PlanificacionClase({
    required this.claseId,
    required this.numeroSesion,
    required this.fecha,
    required this.estado,
    this.esEspecial = false,
    this.tema,
    this.descripcion,
    this.publicado = false,
    this.actualizadoEn,
    this.recursos = const [],
  });

  bool get suspendida => estado == 'suspendida';
  bool get tienePlanificacion => tema != null && tema!.trim().isNotEmpty;
}

/// Valida un enlace de recurso: solo https y con dominio (igual que la base)
String? validarUrlRecurso(String url) {
  final u = url.trim();
  if (u.isEmpty) return 'Pega el enlace del recurso.';
  if (!u.toLowerCase().startsWith('https://')) return 'Solo enlaces seguros: debe empezar con https://';
  final uri = Uri.tryParse(u);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.') || u.contains(' ')) {
    return 'El enlace no es válido.';
  }
  return null;
}

/// Editor de planificación de las clases de un curso (RF-13).
/// Editan las tutoras y el Equipo de Gestión de la sede; la base valida los permisos.
abstract class PlanificacionRepository {
  /// Todas las clases del curso con su planificación y sus recursos, por fecha
  Future<List<PlanificacionClase>> planificacionCurso(String instanciaId);

  /// Guarda el tema, la descripción, los recursos (en orden) y si se publica para las alumnas
  Future<Resultado<void>> guardar({
    required String claseId,
    required String tema,
    String? descripcion,
    required bool publicado,
    List<RecursoPlanificado> recursos,
  });

  /// Quita la planificación y los recursos de la clase
  Future<Resultado<void>> eliminar(String claseId);
}

/// Traducción entre las respuestas de Supabase y los modelos de la app
class MapeoPlanificacion {
  static PlanificacionClase clase(Map<String, dynamic> f) => PlanificacionClase(
    claseId: f['clase_id'] as String,
    numeroSesion: (f['numero_sesion'] as num).toInt(),
    fecha: DateTime.parse(f['fecha'] as String),
    estado: f['estado'] as String? ?? 'programada',
    esEspecial: f['es_especial'] == true,
    tema: f['tema'] as String?,
    descripcion: f['descripcion'] as String?,
    publicado: f['publicado'] == true,
    actualizadoEn: f['actualizado_en'] == null ? null : DateTime.parse(f['actualizado_en'] as String).toLocal(),
    recursos: [
      for (final r in (f['recursos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        RecursoEducativo(
          id: r['id'] as String? ?? '',
          titulo: r['titulo'] as String? ?? '',
          tipo: r['tipo'] as String? ?? 'otro',
          url: r['url'] as String? ?? '',
        ),
    ],
  );
}

const _mensajeError = 'No pudimos guardar la planificación. Inténtalo nuevamente.';

class SupabasePlanificacionRepository implements PlanificacionRepository {
  final SupabaseClient _client;

  SupabasePlanificacionRepository(this._client);

  @override
  Future<List<PlanificacionClase>> planificacionCurso(String instanciaId) async {
    final filas = await _client.rpc('planificacion_curso', params: {'p_instancia_id': instanciaId}) as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoPlanificacion.clase(f)];
  }

  @override
  Future<Resultado<void>> guardar({
    required String claseId,
    required String tema,
    String? descripcion,
    required bool publicado,
    List<RecursoPlanificado> recursos = const [],
  }) => _rpc('guardar_planificacion_clase', {
    'p_clase_id': claseId,
    'p_tema': tema.trim(),
    'p_descripcion': descripcion?.trim().isEmpty ?? true ? null : descripcion!.trim(),
    'p_publicado': publicado,
    'p_recursos': [for (final r in recursos) r.toJson()],
  });

  @override
  Future<Resultado<void>> eliminar(String claseId) => _rpc('eliminar_planificacion_clase', {'p_clase_id': claseId});

  Future<Resultado<void>> _rpc(String funcion, Map<String, Object?> params) async {
    try {
      await _client.rpc(funcion, params: params);
      return const Resultado.ok();
    } on PostgrestException catch (e) {
      return Resultado.error(switch (e.code) {
        '22023' || '42501' || 'P0001' => e.message,
        _ => _mensajeError,
      });
    }
  }
}
