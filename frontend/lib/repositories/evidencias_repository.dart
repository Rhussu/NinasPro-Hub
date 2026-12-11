import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/offline/cola_sincronizacion.dart';
import 'auditoria_archivos.dart';
import 'justificativos_repository.dart' show fechaCorta;

export '../data/offline/cola_sincronizacion.dart' show EstadoGuardado, ResultadoGuardado;

/// Foto de evidencia registrada en una clase (US-18, US-19)
@immutable
class EvidenciaFoto {
  final String id;
  final String claseId;

  /// Ruta en el bucket privado evidencias
  final String ruta;
  final int? tamanoBytes;

  /// Apta para difundir: todas las presentes con autorización o con la censura declarada
  final bool apta;
  final bool rostrosCensurados;

  /// Todas las presentes tenían autorización de imagen al subirla
  final bool consentimientoCompleto;
  final String? subidaPor;
  final DateTime subidaEn;

  /// URL firmada de corta duración para mostrarla
  final String? url;

  const EvidenciaFoto({
    required this.id,
    required this.claseId,
    required this.ruta,
    this.tamanoBytes,
    required this.apta,
    required this.rostrosCensurados,
    required this.consentimientoCompleto,
    this.subidaPor,
    required this.subidaEn,
    this.url,
  });

  /// 812 KB
  String get pesoEtiqueta => tamanoBytes == null ? '' : pesoLegible(tamanoBytes!);
}

/// 812 KB, 1,4 MB
String pesoLegible(int bytes) => bytes >= 1000000
    ? '${(bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',')} MB'
    : '${(bytes / 1000).round()} KB';

/// Clase realizada hace más de 48 horas sin foto de evidencia (US-20)
@immutable
class EvidenciaPendiente {
  final String claseId;
  final String cursoNombre;
  final String sedeNombre;
  /// Curso (instancia) al que pertenece; filtra el inicio de Gestión por el curso elegido
  final String? instanciaId;
  final int seccion;
  final int numeroSesion;
  final DateTime fecha;
  final String? tema;
  final int horasSinFoto;

  /// Quienes tienen en la clase un rol que toma la foto (migración 20261208000001); null si nadie
  final String? tutoras;

  const EvidenciaPendiente({
    required this.claseId,
    required this.cursoNombre,
    required this.sedeNombre,
    this.instanciaId,
    this.seccion = 1,
    required this.numeroSesion,
    required this.fecha,
    this.tema,
    required this.horasSinFoto,
    this.tutoras,
  });

  String get claseEtiqueta => 'Clase #$numeroSesion · ${fechaCorta(fecha)}';

  /// Hace 3 días
  String get demora {
    final dias = horasSinFoto ~/ 24;
    return dias >= 2 ? 'Hace $dias días' : 'Hace $horasSinFoto horas';
  }
}

/// Las fotos pasan por la cola sin conexión con una clave por foto, para que
/// una no reemplace a otra (RF-9 E1)
abstract final class OperacionesFoto {
  static const tipo = 'foto_evidencia';

  /// Después de la asistencia (0), la participación (1) y el podio (2): la
  /// base exige que la clase ya tenga su pase de lista
  static const prioridad = 3;

  /// Prefijo de las fotos de una clase, o de todas sin [claseId]
  static String prefijo([String? claseId]) => claseId == null ? 'foto:' : 'foto:$claseId:';
}

/// Foto guardada en el celular que todavía no llega a la nube
@immutable
class FotoPendiente {
  final String clave;
  final String claseId;
  final Uint8List jpeg;
  final bool apta;
  final bool rostrosCensurados;
  final DateTime guardadaEn;

  const FotoPendiente({
    required this.clave,
    required this.claseId,
    required this.jpeg,
    required this.apta,
    required this.rostrosCensurados,
    required this.guardadaEn,
  });

  factory FotoPendiente.desde(OperacionPendiente op) => FotoPendiente(
    clave: op.clave,
    claseId: op.datos['clase_id'] as String,
    jpeg: base64Decode(op.datos['jpeg'] as String),
    apta: op.datos['apta'] == true,
    rostrosCensurados: op.datos['rostros_censurados'] == true,
    guardadaEn: op.guardadoEn.toLocal(),
  );

  /// Para mostrarla junto a las ya subidas
  EvidenciaFoto get comoEvidencia => EvidenciaFoto(
    id: clave,
    claseId: claseId,
    ruta: '',
    tamanoBytes: jpeg.length,
    apta: apta,
    rostrosCensurados: rostrosCensurados,
    consentimientoCompleto: false,
    subidaEn: guardadaEn,
  );
}

/// Evidencia fotográfica de las clases (US-18..US-20).
///
/// La foto se comprime en el celular antes de llamar a [subir]. La base
/// valida que la clase tenga pase de lista y que solo se marque apta con
/// todas las autorizaciones o con la declaración de censura (US-19).
abstract class EvidenciasRepository {
  /// Fotos de la clase, con su URL firmada
  Future<List<EvidenciaFoto>> fotos(String claseId);

  /// Sube la foto ya comprimida (JPEG) y la vincula a la clase. Sin conexión
  /// queda guardada en el celular y se sube sola al volver internet (RF-9 E1).
  Future<ResultadoGuardado> subir({
    required String claseId,
    required Uint8List jpeg,
    required bool apta,
    required bool rostrosCensurados,
  });

  /// Fotos de la usuaria que siguen en el celular: las de [claseId] o, sin ella, todas
  Future<List<FotoPendiente>> pendientesDeSubir([String? claseId]);

  /// Cambia cuando la cola sube o guarda algo; null si las fotos no pasan por la cola
  ValueListenable<int>? get cambiosPendientes;

  /// Clases de las sedes de la usuaria realizadas hace más de 48 horas sin foto
  Future<List<EvidenciaPendiente>> pendientes();
}

class MapeoEvidencias {
  static const columnas =
      'id, clase_id, archivo_url, tamano_bytes, apta_para_evidencia, rostros_censurados, '
      'declaracion_consentimiento_completo, subida_en, perfiles(nombres, apellidos)';

  static EvidenciaFoto foto(Map<String, dynamic> f, {String? url}) {
    final autora = f['perfiles'] as Map<String, dynamic>?;
    final nombre = autora == null ? '' : '${autora['nombres'] ?? ''} ${autora['apellidos'] ?? ''}'.trim();
    return EvidenciaFoto(
      id: f['id'] as String,
      claseId: f['clase_id'] as String,
      ruta: f['archivo_url'] as String,
      tamanoBytes: (f['tamano_bytes'] as num?)?.toInt(),
      apta: f['apta_para_evidencia'] == true,
      rostrosCensurados: f['rostros_censurados'] == true,
      consentimientoCompleto: f['declaracion_consentimiento_completo'] == true,
      subidaPor: nombre.isEmpty ? null : nombre,
      subidaEn: DateTime.parse(f['subida_en'] as String).toLocal(),
      url: url,
    );
  }

  static EvidenciaPendiente pendiente(Map<String, dynamic> f) => EvidenciaPendiente(
    claseId: f['clase_id'] as String,
    cursoNombre: f['curso_nombre'] as String? ?? '',
    sedeNombre: f['sede_nombre'] as String? ?? '',
    instanciaId: f['instancia_curso_id'] as String?,
    seccion: (f['seccion'] as num?)?.toInt() ?? 1,
    numeroSesion: (f['numero_sesion'] as num).toInt(),
    fecha: DateTime.parse(f['fecha'] as String),
    tema: f['clase_tema'] as String?,
    horasSinFoto: (f['horas_sin_foto'] as num?)?.toInt() ?? 0,
    tutoras: f['tutoras'] as String?,
  );
}

class SupabaseEvidenciasRepository implements EvidenciasRepository {
  static const _bucket = 'evidencias';

  /// Las URLs firmadas de las fotos duran 10 minutos
  static const _duracionUrl = 600;

  /// Una foto de hasta 1,5 MB con mala señal tarda más que los 10 s de una lista
  static const _tiempoMaximoFoto = Duration(seconds: 60);

  static const _sinPermiso = 'No tienes permiso para subir fotos a esta clase.';

  final SupabaseClient _client;
  final DateTime Function() _ahora;

  /// Cola sin conexión de la clase; sin ella la foto se sube directo
  final ColaSincronizacion? _cola;

  SupabaseEvidenciasRepository(this._client, {DateTime Function()? ahora, ColaSincronizacion? cola})
    : _ahora = ahora ?? DateTime.now,
      _cola = cola {
    cola?.registrarEnvio(OperacionesFoto.tipo, _enviarFoto, tiempoMaximo: _tiempoMaximoFoto);
  }

  @override
  ValueListenable<int>? get cambiosPendientes => _cola?.cambiosPendientes;

  @override
  Future<List<FotoPendiente>> pendientesDeSubir([String? claseId]) async {
    final cola = _cola;
    if (cola == null) return const [];
    return [for (final op in await cola.pendientesDe(OperacionesFoto.prefijo(claseId))) FotoPendiente.desde(op)];
  }

  @override
  Future<List<EvidenciaFoto>> fotos(String claseId) async {
    final filas = await _client
        .from('evidencias_fotograficas')
        .select(MapeoEvidencias.columnas)
        .eq('clase_id', claseId)
        .order('subida_en', ascending: true);
    if (filas.isEmpty) return const [];
    final urls = <String, String>{};
    // Registra una solicitud por foto. Si alguna falla, no se firma esa
    // ruta, pero las demás fotos conservan el flujo de firma por lote.
    final registradas = await Future.wait([
      for (final f in filas) _registrarAcceso(f['archivo_url'] as String),
    ]);
    final rutas = registradas.whereType<String>().toList();
    if (rutas.isEmpty) {
      return [for (final f in filas) MapeoEvidencias.foto(f)];
    }
    try {
      final firmadas = await _client.storage.from(_bucket).createSignedUrlsResult(rutas, _duracionUrl);
      for (final u in firmadas.whereType<SignedUrlSuccess>()) {
        urls[u.path] = u.signedUrl;
      }
    } on StorageException {
      // Sin URL se muestra la ficha de la foto sin la imagen
    }
    return [for (final f in filas) MapeoEvidencias.foto(f, url: urls[f['archivo_url']])];
  }

  Future<String?> _registrarAcceso(String ruta) async {
    try {
      await registrarDescargaArchivo(_client, bucket: _bucket, ruta: ruta);
      return ruta;
    } catch (_) {
      // No se pide URL si la auditoría falla o rechaza el acceso.
      return null;
    }
  }

  @override
  Future<ResultadoGuardado> subir({
    required String claseId,
    required Uint8List jpeg,
    required bool apta,
    required bool rostrosCensurados,
  }) async {
    final ahora = _ahora();
    final ruta = '$claseId/${ahora.millisecondsSinceEpoch}.jpg';
    final cola = _cola;
    if (cola == null) {
      try {
        await _subirFoto(claseId: claseId, ruta: ruta, jpeg: jpeg, apta: apta, rostrosCensurados: rostrosCensurados);
        return const ResultadoGuardado(EstadoGuardado.guardado);
      } on RechazoServidorException catch (e) {
        return ResultadoGuardado(EstadoGuardado.rechazado, e.mensaje);
      } catch (_) {
        return const ResultadoGuardado(
          EstadoGuardado.rechazado,
          'No pudimos subir la foto. Revisa tu conexión e inténtalo nuevamente.',
        );
      }
    }

    final perfil = cola.perfilActual;
    if (perfil == null) return const ResultadoGuardado(EstadoGuardado.rechazado, 'Tu sesión terminó. Vuelve a ingresar.');
    // La ruta queda fija en la operación: un reintento sube al mismo lugar y no duplica la foto
    return cola.guardar(
      OperacionPendiente(
        clave: '${OperacionesFoto.prefijo(claseId)}${ahora.millisecondsSinceEpoch}',
        tipo: OperacionesFoto.tipo,
        datos: {
          'clase_id': claseId,
          'ruta': ruta,
          'jpeg': base64Encode(jpeg),
          'apta': apta,
          'rostros_censurados': rostrosCensurados,
        },
        guardadoEn: ahora.toUtc(),
        perfilId: perfil,
        prioridad: OperacionesFoto.prioridad,
      ),
    );
  }

  /// Sube una foto de la cola
  Future<String?> _enviarFoto(OperacionPendiente op) async {
    final d = op.datos;
    await _subirFoto(
      claseId: d['clase_id'] as String,
      ruta: d['ruta'] as String,
      jpeg: base64Decode(d['jpeg'] as String),
      apta: d['apta'] == true,
      rostrosCensurados: d['rostros_censurados'] == true,
    );
    return null;
  }

  /// Sube el archivo y lo registra. Lanza [RechazoServidorException] si la
  /// nube no la acepta; un error de red se relanza para reintentarlo.
  Future<void> _subirFoto({
    required String claseId,
    required String ruta,
    required Uint8List jpeg,
    required bool apta,
    required bool rostrosCensurados,
  }) async {
    try {
      await _client.storage
          .from(_bucket)
          .uploadBinary(ruta, jpeg, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    } on StorageException catch (e) {
      // Ya estaba en el bucket: un intento anterior subió el archivo y se cortó antes de registrarlo
      final yaSubida = e.statusCode == '409' || e.error == 'Duplicate';
      if (!yaSubida) {
        if (e.statusCode == '403') throw const RechazoServidorException(_sinPermiso);
        if (e.statusCode == '413') throw const RechazoServidorException('La foto pesa demasiado para subirla.');
        rethrow;
      }
    }
    try {
      await _client.from('evidencias_fotograficas').insert({
        'clase_id': claseId,
        'archivo_url': ruta,
        'apta_para_evidencia': apta,
        'rostros_censurados': rostrosCensurados,
      });
    } on PostgrestException catch (e) {
      // Ya registrada: llegó en un intento anterior cuya respuesta se perdió
      if (e.code == '23505') return;
      // Sesión vencida: se reintenta cuando el cliente renueve el token
      if (e.code == 'PGRST301' || e.code == 'PGRST303') rethrow;
      // La foto no quedó registrada: se borra para no dejarla huérfana
      await _client.storage.from(_bucket).remove([ruta]).catchError((_) => <FileObject>[]);
      throw RechazoServidorException(switch (e.code) {
        '22023' || 'P0001' => e.message,
        '42501' => _sinPermiso,
        _ => 'No pudimos registrar la foto. Inténtalo nuevamente.',
      });
    }
  }

  @override
  Future<List<EvidenciaPendiente>> pendientes() async {
    final filas = await _client.from('evidencias_pendientes').select().order('fecha', ascending: true).order('curso_nombre', ascending: true);
    return [for (final f in filas) MapeoEvidencias.pendiente(f)];
  }
}
