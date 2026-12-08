import 'package:flutter/foundation.dart';

import 'package:ninas_pro_hub/repositories/evidencias_repository.dart';

/// [EvidenciasRepository] en memoria con la regla de US-19: apta solo si todas
/// las presentes autorizan o se declara la censura.
class FakeEvidenciasRepository implements EvidenciasRepository {
  /// Fotos por clase
  final fotosPorClase = <String, List<EvidenciaFoto>>{};

  /// Clases sin foto tras 48 horas
  final List<EvidenciaPendiente> listaPendientes;

  /// Clases con presentes sin autorización de imagen
  final Set<String> clasesSinAutorizacion;

  String? rechazo;

  /// Sin conexión las fotos quedan en [sinSubir] hasta [sincronizar] (RF-9 E1)
  bool sinConexion = false;
  final sinSubir = <FotoPendiente>[];
  final _cambios = ValueNotifier(0);
  var _secuencia = 0;

  FakeEvidenciasRepository({List<EvidenciaPendiente>? pendientes, this.clasesSinAutorizacion = const {}})
    : listaPendientes = pendientes ?? [];

  @override
  Future<List<EvidenciaFoto>> fotos(String claseId) async {
    if (sinConexion) throw Exception('Sin conexión');
    return List.of(fotosPorClase[claseId] ?? const []);
  }

  @override
  ValueListenable<int> get cambiosPendientes => _cambios;

  @override
  Future<List<FotoPendiente>> pendientesDeSubir([String? claseId]) async => [
    for (final f in sinSubir)
      if (claseId == null || f.claseId == claseId) f,
  ];

  @override
  Future<ResultadoGuardado> subir({
    required String claseId,
    required Uint8List jpeg,
    required bool apta,
    required bool rostrosCensurados,
  }) async {
    if (rechazo != null) return ResultadoGuardado(EstadoGuardado.rechazado, rechazo);
    if (sinConexion) {
      sinSubir.add(
        FotoPendiente(
          clave: 'foto:$claseId:${++_secuencia}',
          claseId: claseId,
          jpeg: jpeg,
          apta: apta,
          rostrosCensurados: rostrosCensurados,
          guardadaEn: DateTime.now(),
        ),
      );
      _cambios.value = sinSubir.length;
      return const ResultadoGuardado(EstadoGuardado.pendiente);
    }
    final error = _registrar(claseId, jpeg, apta, rostrosCensurados);
    return error == null
        ? const ResultadoGuardado(EstadoGuardado.guardado)
        : ResultadoGuardado(EstadoGuardado.rechazado, error);
  }

  /// Vuelve la conexión y se suben las fotos guardadas en el celular
  void sincronizar() {
    sinConexion = false;
    for (final f in sinSubir) {
      _registrar(f.claseId, f.jpeg, f.apta, f.rostrosCensurados);
    }
    sinSubir.clear();
    _cambios.value = 0;
  }

  String? _registrar(String claseId, Uint8List jpeg, bool apta, bool rostrosCensurados) {
    final sinAutorizacion = clasesSinAutorizacion.contains(claseId);
    if (apta && sinAutorizacion && !rostrosCensurados) {
      return 'Para marcarla apta, confirma que las alumnas sin autorización no son reconocibles o sus rostros fueron cubiertos.';
    }
    final foto = EvidenciaFoto(
      id: 'foto-${++_secuencia}',
      claseId: claseId,
      ruta: '$claseId/$_secuencia.jpg',
      tamanoBytes: jpeg.length,
      apta: apta,
      rostrosCensurados: rostrosCensurados,
      consentimientoCompleto: !sinAutorizacion,
      subidaPor: 'Daniela Valenzuela Castro',
      subidaEn: DateTime.now(),
    );
    (fotosPorClase[claseId] ??= []).add(foto);
    listaPendientes.removeWhere((p) => p.claseId == claseId);
    return null;
  }

  @override
  Future<List<EvidenciaPendiente>> pendientes() async => List.of(listaPendientes);
}
