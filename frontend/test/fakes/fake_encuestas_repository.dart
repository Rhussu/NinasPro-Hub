import 'package:ninas_pro_hub/repositories/encuestas_repository.dart';

/// [EncuestasRepository] en memoria con las reglas de `responder_encuesta`:
/// una respuesta por mes, las preguntas de escala obligatorias y «no aplica»
/// solo donde se permite.
class FakeEncuestasRepository implements EncuestasRepository {
  /// Encuesta abierta para la alumna; null = hoy no hay
  EncuestaMensual? vigente;

  /// Meses con encuesta por curso
  final Map<String, List<PeriodoEncuesta>> periodosPorCurso;

  /// Resultados por encuesta
  final Map<String, ResultadosEncuesta> resultadosPorEncuesta;

  /// Respuestas enviadas, por encuesta
  final enviadas = <String, List<RespuestaEncuesta>>{};

  /// Si no es null, la base rechaza con este mensaje
  String? rechazo;

  bool sinConexion = false;

  FakeEncuestasRepository({
    this.vigente,
    Map<String, List<PeriodoEncuesta>>? periodos,
    Map<String, ResultadosEncuesta>? resultados,
  }) : periodosPorCurso = periodos ?? {'curso-1': periodosDemo()},
       resultadosPorEncuesta = resultados ?? {'enc-nov': resultadosDemo()};

  @override
  Future<EncuestaMensual?> encuestaVigente() async {
    if (sinConexion) throw Exception('sin conexión');
    return vigente;
  }

  @override
  Future<Resultado<void>> responder(String encuestaId, List<RespuestaEncuesta> respuestas) async {
    if (rechazo != null) return Resultado.error(rechazo);
    final e = vigente;
    if (e == null || e.id != encuestaId) return const Resultado.error('La encuesta de este mes ya está cerrada.');
    if (enviadas.containsKey(encuestaId) || e.respondida) {
      return const Resultado.error('Ya respondiste la encuesta de este mes. ¡Gracias!');
    }
    for (final p in e.preguntas) {
      final r = respuestas.where((r) => r.preguntaId == p.id).firstOrNull;
      if (p.esEscala && p.esObligatoria && r?.valorEscala == null && !p.permiteNoAplica) {
        return Resultado.error('Responde la pregunta ${p.orden}.');
      }
      if ((r?.valorTexto?.trim().length ?? 0) > 500) {
        return Resultado.error('Los comentarios admiten hasta 500 caracteres (pregunta ${p.orden}).');
      }
    }
    enviadas[encuestaId] = respuestas;
    return const Resultado.ok();
  }

  @override
  Future<List<PeriodoEncuesta>> periodos(String instanciaId) async {
    if (sinConexion) throw Exception('sin conexión');
    return List.of(periodosPorCurso[instanciaId] ?? const []);
  }

  @override
  Future<Resultado<ResultadosEncuesta>> resultados(String encuestaId) async {
    if (rechazo != null) return Resultado.error(rechazo);
    final r = resultadosPorEncuesta[encuestaId];
    return r == null ? const Resultado.error('La encuesta no existe.') : Resultado.ok(r);
  }

  /// Las 10 preguntas de la plantilla, como las crea la base
  static List<PreguntaEncuesta> preguntasDemo() => const [
    PreguntaEncuesta(
      id: 'p1',
      orden: 1,
      enunciado: '¿Cómo te sentiste durante las clases de este mes?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Muy mal', 'Mal', 'Regular', 'Bien', 'Muy bien'],
      textoAyuda: '¿Hay algo que te haya hecho sentir especialmente bien o mal durante las clases?',
    ),
    PreguntaEncuesta(
      id: 'p2',
      orden: 2,
      enunciado: '¿Qué tan claro te quedó lo que aprendimos este mes?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nada claro', 'Poco claro', 'Algo claro', 'Bastante claro', 'Muy claro'],
      textoAyuda: '¿Hubo algún contenido que te costó entender o que te gustaría repasar?',
    ),
    PreguntaEncuesta(
      id: 'p3',
      orden: 3,
      enunciado: '¿Cómo sentiste el ritmo de las clases de este mes?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Muy lento', 'Algo lento', 'Adecuado', 'Algo rápido', 'Muy rápido'],
      textoAyuda: '¿Hubo algún momento en el que necesitaste más tiempo para aprender o practicar?',
    ),
    PreguntaEncuesta(
      id: 'p4',
      orden: 4,
      enunciado: '¿Te sentiste acompañada por los tutores cuando necesitaste ayuda?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nunca', 'Pocas veces', 'A veces', 'Casi siempre', 'Siempre'],
      textoAyuda: '¿Hay alguna experiencia con los tutores que te gustaría compartirnos?',
      permiteNoAplica: true,
    ),
    PreguntaEncuesta(
      id: 'p5',
      orden: 5,
      enunciado: '¿Qué tan cómoda te sentiste haciendo preguntas cuando no entendías algo?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nada cómoda', 'Poco cómoda', 'Algo cómoda', 'Bastante cómoda', 'Muy cómoda'],
    ),
    PreguntaEncuesta(
      id: 'p6',
      orden: 6,
      enunciado: '¿Te sentiste parte del grupo durante las clases de este mes?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nunca', 'Pocas veces', 'A veces', 'Casi siempre', 'Siempre'],
    ),
    PreguntaEncuesta(
      id: 'p7',
      orden: 7,
      enunciado: '¿Qué tan motivada te sientes para seguir aprendiendo programación?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nada motivada', 'Poco motivada', 'Algo motivada', 'Bastante motivada', 'Muy motivada'],
    ),
    PreguntaEncuesta(
      id: 'p8',
      orden: 8,
      enunciado: '¿Qué tan capaz te sientes de resolver ejercicios de programación por tu cuenta?',
      tipo: 'escala_1_a_5',
      esObligatoria: true,
      etiquetas: ['Nada capaz', 'Poco capaz', 'Algo capaz', 'Bastante capaz', 'Muy capaz'],
    ),
    PreguntaEncuesta(
      id: 'p9',
      orden: 9,
      enunciado: '¿Qué fue lo que más te gustó de las clases de este mes?',
      tipo: 'texto_libre',
      textoAyuda: 'Cuéntanos sobre alguna actividad, experiencia o momento que hayas disfrutado...',
    ),
    PreguntaEncuesta(
      id: 'p10',
      orden: 10,
      enunciado: '¿Hay algo que te gustaría que hiciéramos diferente en las próximas clases?',
      tipo: 'texto_libre',
      textoAyuda: '¡Nos encantaría conocer tus ideas y sugerencias!',
    ),
  ];

  /// Encuesta de noviembre de 2026, abierta del 25/11 al 08/12
  static EncuestaMensual encuestaDemo({bool respondida = false}) => EncuestaMensual(
    id: 'enc-nov',
    periodo: '2026-11',
    titulo: 'Encuesta mensual de satisfacción',
    descripcion: 'Queremos conocer cómo ha sido tu experiencia en las clases de este mes.',
    abreEl: DateTime(2026, 11, 25),
    cierraEl: DateTime(2026, 12, 9),
    respondida: respondida,
    preguntas: preguntasDemo(),
  );

  static List<PeriodoEncuesta> periodosDemo() => [
    PeriodoEncuesta(
      encuestaId: 'enc-nov',
      periodo: '2026-11',
      abreEl: DateTime(2026, 11, 25),
      cierraEl: DateTime(2026, 12, 9),
      abiertaAhora: true,
      respuestas: 3,
      inscritas: 8,
    ),
    PeriodoEncuesta(
      encuestaId: 'enc-oct',
      periodo: '2026-10',
      abreEl: DateTime(2026, 10, 25),
      cierraEl: DateTime(2026, 11, 8),
      respuestas: 6,
      inscritas: 8,
    ),
  ];

  /// Noviembre: 3 respuestas (muestra reducida), con comentarios
  static ResultadosEncuesta resultadosDemo() {
    final preguntas = preguntasDemo();
    return ResultadosEncuesta(
      encuestaId: 'enc-nov',
      periodo: '2026-11',
      titulo: 'Encuesta mensual de satisfacción',
      abreEl: DateTime(2026, 11, 25),
      cierraEl: DateTime(2026, 12, 9),
      abiertaAhora: true,
      respuestas: 3,
      inscritas: 8,
      participacion: 37.5,
      preguntas: [
        for (final p in preguntas)
          ResultadoPregunta(
            id: p.id,
            orden: p.orden,
            enunciado: p.enunciado,
            tipo: p.tipo,
            etiquetas: p.etiquetas,
            permiteNoAplica: p.permiteNoAplica,
            promedio: p.esEscala ? (p.orden == 3 ? 3.3 : 4.3) : null,
            distribucion: !p.esEscala
                ? const [0, 0, 0, 0, 0]
                : p.orden == 3
                ? const [0, 0, 2, 1, 0]
                : p.orden == 4
                ? const [0, 0, 0, 1, 1]
                : const [0, 0, 0, 2, 1],
            noAplica: p.orden == 4 ? 1 : 0,
            comentarios: switch (p.orden) {
              1 => const ['Me gustó trabajar en grupo.'],
              9 => const ['El Kahoot del final.', 'Los ejercicios de bucles.'],
              _ => const [],
            },
          ),
      ],
    );
  }
}
