import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'justificativos_repository.dart' show Resultado;

export 'justificativos_repository.dart' show Resultado;

/// Nombre del mes de un período «2026-11»: «noviembre»
String mesDePeriodo(String periodo) {
  const meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];
  final partes = periodo.split('-');
  final mes = partes.length == 2 ? int.tryParse(partes[1]) : null;
  return mes == null || mes < 1 || mes > 12 ? periodo : meses[mes - 1];
}

/// «noviembre 2026»
String mesAnioDePeriodo(String periodo) {
  final anio = periodo.split('-').first;
  final mes = mesDePeriodo(periodo);
  return mes == periodo ? periodo : '$mes $anio';
}

/// Pregunta de la encuesta mensual (RF-21)
@immutable
class PreguntaEncuesta {
  final String id;
  final int orden;
  final String enunciado;

  /// 'escala_1_a_5' o 'texto_libre'
  final String tipo;
  final bool esObligatoria;

  /// Etiquetas de la escala del 1 al 5 («Muy mal»…«Muy bien»)
  final List<String> etiquetas;

  /// Texto guía del comentario: se muestra como hint del campo
  final String? textoAyuda;

  /// Ofrece «No necesité ayuda (no aplica)»
  final bool permiteNoAplica;

  const PreguntaEncuesta({
    required this.id,
    required this.orden,
    required this.enunciado,
    required this.tipo,
    this.esObligatoria = false,
    this.etiquetas = const [],
    this.textoAyuda,
    this.permiteNoAplica = false,
  });

  bool get esEscala => tipo == 'escala_1_a_5';
}

/// Encuesta del mes que la alumna ve en su portal
@immutable
class EncuestaMensual {
  final String id;

  /// «2026-11»
  final String periodo;
  final String titulo;

  /// Mensaje de bienvenida
  final String? descripcion;
  final DateTime abreEl;

  /// Primer día en que ya no se puede responder
  final DateTime cierraEl;
  final bool respondida;
  final List<PreguntaEncuesta> preguntas;

  const EncuestaMensual({
    required this.id,
    required this.periodo,
    required this.titulo,
    this.descripcion,
    required this.abreEl,
    required this.cierraEl,
    this.respondida = false,
    this.preguntas = const [],
  });

  /// Último día para responder
  DateTime get ultimoDia => cierraEl.subtract(const Duration(days: 1));
}

/// Respuesta de la alumna a una pregunta. En la escala, null = «no aplica»
@immutable
class RespuestaEncuesta {
  final String preguntaId;
  final int? valorEscala;
  final String? valorTexto;

  const RespuestaEncuesta({required this.preguntaId, this.valorEscala, this.valorTexto});

  Map<String, dynamic> toJson() {
    final texto = valorTexto?.trim();
    return {
      'pregunta_id': preguntaId,
      'valor_escala': valorEscala,
      'valor_texto': texto == null || texto.isEmpty ? null : texto,
    };
  }
}

/// Un mes de encuesta de un curso, para el selector de Gestión
@immutable
class PeriodoEncuesta {
  final String encuestaId;
  final String periodo;
  final DateTime abreEl;
  final DateTime cierraEl;
  final bool abiertaAhora;
  final int respuestas;
  final int inscritas;

  const PeriodoEncuesta({
    required this.encuestaId,
    required this.periodo,
    required this.abreEl,
    required this.cierraEl,
    this.abiertaAhora = false,
    this.respuestas = 0,
    this.inscritas = 0,
  });
}

/// Resultado de una pregunta: promedio, cuántas eligieron cada valor y los comentarios sin nombre
@immutable
class ResultadoPregunta {
  final String id;
  final int orden;
  final String enunciado;
  final String tipo;
  final List<String> etiquetas;
  final bool permiteNoAplica;
  final double? promedio;

  /// Cantidad de respuestas con 1, 2, 3, 4 y 5
  final List<int> distribucion;
  final int noAplica;
  final List<String> comentarios;

  const ResultadoPregunta({
    required this.id,
    required this.orden,
    required this.enunciado,
    required this.tipo,
    this.etiquetas = const [],
    this.permiteNoAplica = false,
    this.promedio,
    this.distribucion = const [0, 0, 0, 0, 0],
    this.noAplica = 0,
    this.comentarios = const [],
  });

  bool get esEscala => tipo == 'escala_1_a_5';

  int get totalEscala => distribucion.fold(0, (t, n) => t + n);
}

/// Resultados de la encuesta de un mes para Gestión
@immutable
class ResultadosEncuesta {
  final String encuestaId;
  final String periodo;
  final String titulo;
  final DateTime abreEl;
  final DateTime cierraEl;
  final bool abiertaAhora;
  final int respuestas;
  final int inscritas;

  /// % de las alumnas activas que respondió; null sin alumnas
  final double? participacion;

  final List<ResultadoPregunta> preguntas;

  const ResultadosEncuesta({
    required this.encuestaId,
    required this.periodo,
    required this.titulo,
    required this.abreEl,
    required this.cierraEl,
    this.abiertaAhora = false,
    this.respuestas = 0,
    this.inscritas = 0,
    this.participacion,
    this.preguntas = const [],
  });
}

/// Encuesta mensual de satisfacción (RF-21): la alumna la responde en su portal
/// del 25 al 25 + 14 días, y el Equipo de Gestión de la sede ve los resultados.
abstract class EncuestasRepository {
  /// Encuesta abierta para la alumna autenticada; null si hoy no hay una
  Future<EncuestaMensual?> encuestaVigente();

  /// Envía todas las respuestas de una vez
  Future<Resultado<void>> responder(String encuestaId, List<RespuestaEncuesta> respuestas);

  /// Meses con encuesta del curso, el más reciente primero
  Future<List<PeriodoEncuesta>> periodos(String instanciaId);

  /// Resultados de la encuesta de un mes
  Future<Resultado<ResultadosEncuesta>> resultados(String encuestaId);
}

/// Conversión de las respuestas de la base
class MapeoEncuestas {
  static int _n(Object? v) => (v as num?)?.toInt() ?? 0;

  static List<String> _textos(Object? v) => [for (final t in v as List<dynamic>? ?? const []) if (t != null) '$t'];

  static PreguntaEncuesta pregunta(Map<String, dynamic> p) => PreguntaEncuesta(
    id: p['id'] as String,
    orden: _n(p['orden']),
    enunciado: p['enunciado'] as String? ?? '',
    tipo: p['tipo'] as String? ?? 'escala_1_a_5',
    esObligatoria: p['es_obligatoria'] == true,
    etiquetas: _textos(p['etiquetas']),
    textoAyuda: p['texto_ayuda'] as String?,
    permiteNoAplica: p['permite_no_aplica'] == true,
  );

  static EncuestaMensual? encuesta(Object? respuesta) {
    if (respuesta == null) return null;
    final e = respuesta as Map<String, dynamic>;
    final preguntas = [
      for (final p in (e['preguntas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) pregunta(p),
    ]..sort((a, b) => a.orden.compareTo(b.orden));
    return EncuestaMensual(
      id: e['encuesta_id'] as String,
      periodo: e['periodo'] as String? ?? '',
      titulo: e['titulo'] as String? ?? 'Encuesta mensual',
      descripcion: e['descripcion'] as String?,
      abreEl: DateTime.parse(e['abre_el'] as String),
      cierraEl: DateTime.parse(e['cierra_el'] as String),
      respondida: e['respondida'] == true,
      preguntas: preguntas,
    );
  }

  static PeriodoEncuesta periodo(Map<String, dynamic> f) => PeriodoEncuesta(
    encuestaId: f['encuesta_id'] as String,
    periodo: f['periodo'] as String? ?? '',
    abreEl: DateTime.parse(f['abre_el'] as String),
    cierraEl: DateTime.parse(f['cierra_el'] as String),
    abiertaAhora: f['abierta_ahora'] == true,
    respuestas: _n(f['respuestas']),
    inscritas: _n(f['inscritas']),
  );

  /// Respuesta de resultados_encuesta; un {code, message} es un rechazo
  static Resultado<ResultadosEncuesta> resultados(Object? respuesta) {
    final r = respuesta as Map<String, dynamic>;
    if (r['code'] != null) return Resultado.error(r['message'] as String? ?? 'No tienes permiso para ver esta encuesta.');
    return Resultado.ok(
      ResultadosEncuesta(
        encuestaId: r['encuesta_id'] as String,
        periodo: r['periodo'] as String? ?? '',
        titulo: r['titulo'] as String? ?? '',
        abreEl: DateTime.parse(r['abre_el'] as String),
        cierraEl: DateTime.parse(r['cierra_el'] as String),
        abiertaAhora: r['abierta_ahora'] == true,
        respuestas: _n(r['respuestas']),
        inscritas: _n(r['inscritas']),
        participacion: (r['participacion'] as num?)?.toDouble(),
        preguntas: [
          for (final p in (r['preguntas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
            ResultadoPregunta(
              id: p['id'] as String,
              orden: _n(p['orden']),
              enunciado: p['enunciado'] as String? ?? '',
              tipo: p['tipo'] as String? ?? 'escala_1_a_5',
              etiquetas: _textos(p['etiquetas']),
              permiteNoAplica: p['permite_no_aplica'] == true,
              promedio: (p['promedio'] as num?)?.toDouble(),
              distribucion: switch (p['distribucion']) {
                final List<dynamic> d when d.length == 5 => [for (final n in d) _n(n)],
                _ => const [0, 0, 0, 0, 0],
              },
              noAplica: _n(p['no_aplica']),
              comentarios: _textos(p['comentarios']),
            ),
        ]..sort((a, b) => a.orden.compareTo(b.orden)),
      ),
    );
  }
}

class SupabaseEncuestasRepository implements EncuestasRepository {
  final SupabaseClient _client;

  SupabaseEncuestasRepository(this._client);

  @override
  Future<EncuestaMensual?> encuestaVigente() async =>
      MapeoEncuestas.encuesta(await _client.rpc('encuesta_vigente_alumna'));

  @override
  Future<Resultado<void>> responder(String encuestaId, List<RespuestaEncuesta> respuestas) async {
    try {
      await _client.rpc('responder_encuesta', params: {
        'p_encuesta_id': encuestaId,
        'p_respuestas': [for (final r in respuestas) r.toJson()],
      });
      return const Resultado.ok();
    } on PostgrestException catch (e) {
      return Resultado.error(switch (e.code) {
        '22023' || '42501' || '23505' => e.message,
        _ => 'No pudimos enviar tu encuesta. Revisa tu conexión e inténtalo nuevamente.',
      });
    } catch (_) {
      return const Resultado.error('No pudimos enviar tu encuesta. Revisa tu conexión e inténtalo nuevamente.');
    }
  }

  @override
  Future<List<PeriodoEncuesta>> periodos(String instanciaId) async {
    final filas = await _client.rpc('periodos_encuesta', params: {'p_instancia_id': instanciaId}) as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoEncuestas.periodo(f)];
  }

  @override
  Future<Resultado<ResultadosEncuesta>> resultados(String encuestaId) async {
    try {
      return MapeoEncuestas.resultados(await _client.rpc('resultados_encuesta', params: {'p_encuesta_id': encuestaId}));
    } on PostgrestException catch (e) {
      return Resultado.error(e.code == '42501' ? e.message : 'No pudimos cargar los resultados. Inténtalo nuevamente.');
    } catch (_) {
      return const Resultado.error('No pudimos cargar los resultados. Revisa la conexión e inténtalo nuevamente.');
    }
  }
}
