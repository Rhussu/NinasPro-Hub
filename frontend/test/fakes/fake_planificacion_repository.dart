import 'package:ninas_pro_hub/repositories/planificacion_repository.dart';

/// [PlanificacionRepository] en memoria con las reglas de
/// `guardar_planificacion_clase`: tema obligatorio, enlaces https, tipos
/// conocidos, hasta 10 recursos y nada en las clases suspendidas.
class FakePlanificacionRepository implements PlanificacionRepository {
  /// Clases por instancia de curso
  final Map<String, List<PlanificacionClase>> clases;

  /// Si es true, falla la conexión al leer
  bool sinConexion = false;

  /// Llamadas a guardar, para las pruebas
  final List<String> guardadas = [];

  FakePlanificacionRepository({Map<String, List<PlanificacionClase>>? clases})
    : clases = clases ?? {'curso-1': clasesDemo()};

  @override
  Future<List<PlanificacionClase>> planificacionCurso(String instanciaId) async {
    if (sinConexion) throw Exception('sin conexión');
    return List.of(clases[instanciaId] ?? const []);
  }

  (String, int)? _ubicar(String claseId) {
    for (final e in clases.entries) {
      final i = e.value.indexWhere((c) => c.claseId == claseId);
      if (i >= 0) return (e.key, i);
    }
    return null;
  }

  @override
  Future<Resultado<void>> guardar({
    required String claseId,
    required String tema,
    String? descripcion,
    required bool publicado,
    List<RecursoPlanificado> recursos = const [],
  }) async {
    final lugar = _ubicar(claseId);
    if (lugar == null) return const Resultado.error('La clase no existe.');
    final c = clases[lugar.$1]![lugar.$2];
    if (c.suspendida) return const Resultado.error('La clase está suspendida: no lleva planificación.');
    if (tema.trim().isEmpty) return const Resultado.error('Escribe el tema de la clase.');
    if (recursos.length > 10) return const Resultado.error('Una clase admite hasta 10 recursos.');
    for (final r in recursos) {
      if (validarUrlRecurso(r.url) != null) {
        return Resultado.error('El enlace «${r.titulo}» debe empezar con https:// (solo enlaces seguros).');
      }
    }
    guardadas.add(claseId);
    clases[lugar.$1]![lugar.$2] = PlanificacionClase(
      claseId: c.claseId,
      numeroSesion: c.numeroSesion,
      fecha: c.fecha,
      estado: c.estado,
      esEspecial: c.esEspecial,
      tema: tema.trim(),
      descripcion: descripcion?.trim().isEmpty ?? true ? null : descripcion!.trim(),
      publicado: publicado,
      actualizadoEn: DateTime.now(),
      recursos: [
        for (final (i, r) in recursos.indexed)
          RecursoEducativo(id: '$claseId-$i', titulo: r.titulo.trim(), tipo: r.tipo.valorDb, url: r.url.trim()),
      ],
    );
    return const Resultado.ok();
  }

  @override
  Future<Resultado<void>> eliminar(String claseId) async {
    final lugar = _ubicar(claseId);
    if (lugar == null) return const Resultado.error('La clase no existe.');
    final c = clases[lugar.$1]![lugar.$2];
    clases[lugar.$1]![lugar.$2] = PlanificacionClase(
      claseId: c.claseId,
      numeroSesion: c.numeroSesion,
      fecha: c.fecha,
      estado: c.estado,
      esEspecial: c.esEspecial,
    );
    return const Resultado.ok();
  }

  /// Tres clases: una planificada y visible, una sin planificar y una suspendida
  static List<PlanificacionClase> clasesDemo() => [
    PlanificacionClase(
      claseId: 'clase-1',
      numeroSesion: 1,
      fecha: DateTime(2026, 4, 4),
      estado: 'realizada',
      tema: 'Variables en Python',
      publicado: true,
      recursos: const [
        RecursoEducativo(id: 'r1', titulo: 'Diapositivas', tipo: 'slides', url: 'https://slides.ninaspro.cl/1'),
      ],
    ),
    PlanificacionClase(claseId: 'clase-2', numeroSesion: 2, fecha: DateTime(2026, 4, 11), estado: 'programada'),
    PlanificacionClase(claseId: 'clase-3', numeroSesion: 3, fecha: DateTime(2026, 4, 18), estado: 'suspendida'),
  ];
}
