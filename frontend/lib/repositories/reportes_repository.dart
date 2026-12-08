import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/hub_models.dart' show PuntoAsistencia, SerieAsistencia, SerieAsistenciaCurso;
import '../utils/exportacion.dart';
import 'justificativos_repository.dart' show Resultado;

export '../models/hub_models.dart' show PuntoAsistencia, SerieAsistencia, SerieAsistenciaCurso;
export '../utils/exportacion.dart' show FormatoExportacion;

/// Indicadores de una sede para el dashboard de la Directiva
@immutable
class ResumenSedeReporte {
  final String sedeId;
  final String nombre;
  final String? institucion;
  final bool activa;
  final int cursos;
  final int alumnasActivas;

  /// Presentes sobre los registros de las clases realizadas; null sin clases
  final double? asistenciaPromedio;
  final int voluntariasActivas;

  const ResumenSedeReporte({
    required this.sedeId,
    required this.nombre,
    this.institucion,
    this.activa = true,
    required this.cursos,
    required this.alumnasActivas,
    this.asistenciaPromedio,
    required this.voluntariasActivas,
  });
}

/// Indicadores de un curso (instancia) para la tabla del dashboard de la Directiva (RF-10)
@immutable
class ResumenCursoReporte {
  final String instanciaId;
  final String sedeId;
  final String sedeNombre;
  final String cursoCodigo;
  final String cursoNombre;
  final String periodo;

  /// Sección paralela: 1 = A, 2 = B…
  final int seccion;

  /// Hoy está entre su inicio y su término
  final bool vigente;
  final int alumnasActivas;

  /// Presentes sobre los registros de las clases realizadas; null sin clases
  final double? asistenciaPromedio;
  final int sesionesRealizadas;

  /// Sesiones no suspendidas
  final int sesionesTotales;
  final int alumnasBajoMeta;
  final int fotosPendientes;

  const ResumenCursoReporte({
    required this.instanciaId,
    required this.sedeId,
    required this.sedeNombre,
    required this.cursoCodigo,
    required this.cursoNombre,
    required this.periodo,
    this.seccion = 1,
    this.vigente = true,
    required this.alumnasActivas,
    this.asistenciaPromedio,
    required this.sesionesRealizadas,
    required this.sesionesTotales,
    this.alumnasBajoMeta = 0,
    this.fotosPendientes = 0,
  });

  /// «PCB · Sección B» si hay secciones paralelas
  String get nombreCorto => seccion > 1 ? '$cursoCodigo · Sección ${String.fromCharCode(64 + seccion)}' : cursoCodigo;
}

/// Una clase del curso con su asistencia (dashboard por curso)
@immutable
class ClaseDashboard {
  final String claseId;
  final int numeroSesion;
  final DateTime fecha;
  final String estado; // 'programada' | 'realizada' | 'suspendida'
  final String? tema;
  final int presentes;
  final int ausentes;
  final int justificadas;
  final int total;

  const ClaseDashboard({
    required this.claseId,
    required this.numeroSesion,
    required this.fecha,
    required this.estado,
    this.tema,
    this.presentes = 0,
    this.ausentes = 0,
    this.justificadas = 0,
    this.total = 0,
  });
}

/// Alumna activa bajo la meta de asistencia del curso (80 %, o 70 % con justificativo)
@immutable
class AlumnaBajoMeta {
  final String inscripcionId;
  final String nombre;
  final double porcentaje;
  final int asistidas;
  final int realizadas;
  final int umbral;
  final bool alertaActiva;

  const AlumnaBajoMeta({
    required this.inscripcionId,
    required this.nombre,
    required this.porcentaje,
    required this.asistidas,
    required this.realizadas,
    required this.umbral,
    this.alertaActiva = false,
  });
}

/// Clase realizada sin foto hace más de 48 horas
@immutable
class FotoPendienteCurso {
  final String claseId;
  final int numeroSesion;
  final DateTime fecha;
  final String? tema;
  final int horasSinFoto;
  final String? tutoras;

  const FotoPendienteCurso({
    required this.claseId,
    required this.numeroSesion,
    required this.fecha,
    this.tema,
    required this.horasSinFoto,
    this.tutoras,
  });
}

/// Detalle de un curso para la Directiva (RF-10)
@immutable
class DashboardCurso {
  final String instanciaId;
  final String codigo;
  final String nombre;
  final String sedeNombre;
  final String periodo;
  final int seccion;
  final String? diaSemana;
  final String? horaInicio;
  final String? horaFin;
  final int porcentajeMinimo;
  final List<String> tutoras;

  final int alumnasActivas;
  final int alumnasPreinscritas;
  final int alumnasRetiradas;

  final int sesionesTotales;
  final int sesionesRealizadas;
  final int sesionesProgramadas;
  final int sesionesSuspendidas;

  /// Ya pasó su fecha y no tiene pase de lista
  final int sesionesSinRegistro;
  final double? asistenciaPromedio;

  final List<ClaseDashboard> clases;
  final List<AlumnaBajoMeta> bajoMeta;
  final List<FotoPendienteCurso> fotosPendientes;

  const DashboardCurso({
    required this.instanciaId,
    required this.codigo,
    required this.nombre,
    required this.sedeNombre,
    required this.periodo,
    this.seccion = 1,
    this.diaSemana,
    this.horaInicio,
    this.horaFin,
    this.porcentajeMinimo = 80,
    this.tutoras = const [],
    this.alumnasActivas = 0,
    this.alumnasPreinscritas = 0,
    this.alumnasRetiradas = 0,
    this.sesionesTotales = 0,
    this.sesionesRealizadas = 0,
    this.sesionesProgramadas = 0,
    this.sesionesSuspendidas = 0,
    this.sesionesSinRegistro = 0,
    this.asistenciaPromedio,
    this.clases = const [],
    this.bajoMeta = const [],
    this.fotosPendientes = const [],
  });

  /// Asistencia de cada clase realizada con registros, como serie del gráfico
  SerieAsistencia get serie => SerieAsistencia(
    sedeId: instanciaId,
    sedeNombre: codigo,
    puntos: [
      for (final c in clases)
        if (c.estado == 'realizada' && c.total > 0) PuntoAsistencia(fecha: c.fecha, presentes: c.presentes, total: c.total),
    ],
  );
}

/// Reporte que se puede exportar (US-21)
enum TipoReporte {
  asistencia('Asistencia'),
  nomina('Nómina de alumnas'),
  participacion('Participación y ejercicios');

  final String etiqueta;

  const TipoReporte(this.etiqueta);
}

/// Filtros del formulario de exportación (US-21, US-22)
@immutable
class FiltroReporte {
  final TipoReporte tipo;
  final String? sedeId;

  /// Instancia de curso (curso + sede + período)
  final String? instanciaId;
  final DateTime? desde;
  final DateTime? hasta;

  /// Nombres y RUT reemplazados por ALUMNA-001, ALUMNA-002… (US-22)
  final bool disociado;

  const FiltroReporte({
    required this.tipo,
    this.sedeId,
    this.instanciaId,
    this.desde,
    this.hasta,
    this.disociado = false,
  });

  /// asistencia_2026-11-16 o asistencia_disociado_2026-11-16
  String nombreArchivo(DateTime hoy) {
    String dos(int n) => n.toString().padLeft(2, '0');
    final fecha = '${hoy.year}-${dos(hoy.month)}-${dos(hoy.day)}';
    return [tipo.name, if (disociado) 'disociado', fecha].join('_');
  }
}

/// Filas de un reporte; [total] cuenta todas aunque la vista previa traiga menos
@immutable
class Reporte {
  final List<String> encabezados;
  final List<List<String>> filas;
  final int total;

  const Reporte({required this.encabezados, required this.filas, required this.total});
}

/// Cifras agregadas y fotos aptas para rendir cuentas a patrocinadores (RF-15)
@immutable
class ReportePatrocinadores {
  final String cursoCodigo;
  final String cursoNombre;
  final String periodo;
  final int sedes;
  final int sesionesRealizadas;
  final int presentes;
  final int registrosAsistencia;
  final double? porcentajeAsistencia;
  final int fotosAptas;
  final List<String> fotosUrls;

  const ReportePatrocinadores({
    required this.cursoCodigo,
    required this.cursoNombre,
    required this.periodo,
    required this.sedes,
    required this.sesionesRealizadas,
    required this.presentes,
    required this.registrosAsistencia,
    this.porcentajeAsistencia,
    required this.fotosAptas,
    this.fotosUrls = const [],
  });
}

/// Tipo de evento de la bitácora (US-23, US-24)
enum TipoEventoAuditoria {
  modificacion('modificacion', 'Modificación'),
  exportacion('exportacion', 'Exportación'),
  descargaArchivo('descarga_archivo', 'Acceso a archivo'),
  // Apertura de la ficha de una alumna (RF-12)
  consulta('consulta', 'Consulta de ficha'),
  accesoDenegado('acceso_denegado', 'Acceso denegado'),
  seguridad('seguridad', 'Seguridad');

  final String valorDb;
  final String etiqueta;

  const TipoEventoAuditoria(this.valorDb, this.etiqueta);

  static TipoEventoAuditoria desdeDb(Object? valor) =>
      values.firstWhere((t) => t.valorDb == valor, orElse: () => TipoEventoAuditoria.modificacion);
}

/// Evento inmutable de la bitácora: cambio de datos, descarga o evento de seguridad
@immutable
class EventoAuditoria {
  final String id;
  final DateTime fecha;
  final TipoEventoAuditoria tipo;
  final String usuariaNombre;
  final String? usuariaCorreo;
  final String? sedeNombre;
  final String descripcion;
  final String? alumnaRut;
  final String? alumnaNombre;

  /// Valores anterior y nuevo, filtros de la descarga o parámetros del intento
  final Map<String, dynamic> detalle;

  const EventoAuditoria({
    required this.id,
    required this.fecha,
    required this.tipo,
    required this.usuariaNombre,
    this.usuariaCorreo,
    this.sedeNombre,
    required this.descripcion,
    this.alumnaRut,
    this.alumnaNombre,
    this.detalle = const {},
  });
}

/// Dashboard, exportación y auditoría de la Directiva y de Gestión de la sede
/// (US-21..US-24). La base decide el alcance: Gestión solo ve y exporta su
/// sede, y cada descarga queda registrada en la misma llamada que la arma.
abstract class ReportesRepository {
  /// Indicadores por sede
  Future<List<ResumenSedeReporte>> resumenSedes();

  /// Asistencia de cada sede en cada clase realizada, ordenada por fecha
  Future<List<SerieAsistencia>> asistenciaPorClase();

  /// Asistencia de cada curso activo en cada clase realizada, para el gráfico «Por curso» (RF-10)
  Future<List<SerieAsistenciaCurso>> asistenciaPorCurso();

  /// Indicadores de cada curso activo; con [sedeId], solo los de esa sede (RF-10)
  Future<List<ResumenCursoReporte>> resumenCursos({String? sedeId});

  /// Detalle de un curso: alumnas, sesiones, asistencia, bajo la meta y fotos pendientes (RF-10)
  Future<Resultado<DashboardCurso>> dashboardCurso(String instanciaId);

  /// Las primeras filas y el total, sin registrar la descarga
  Future<Resultado<Reporte>> vistaPrevia(FiltroReporte filtro);

  /// Todas las filas; la descarga queda en la auditoría (US-22 E2)
  Future<Resultado<Reporte>> exportar(FiltroReporte filtro, FormatoExportacion formato);

  /// Reporte agregado por curso y período para patrocinadores (RF-15)
  Future<Resultado<ReportePatrocinadores>> reportePatrocinadores({
    required String cursoId,
    required String periodo,
    });

  /// Bitácora filtrada, del evento más reciente al más antiguo (US-24)
  Future<List<EventoAuditoria>> auditoria({
    DateTime? desde,
    DateTime? hasta,
    String? usuaria,
    TipoEventoAuditoria? tipo,
    String? rutAlumna,
    int limite = 500,
    int offset = 0,
  });
}

/// Traducción entre las respuestas de Supabase y los modelos de la app
class MapeoReportes {
  static String? fecha(DateTime? f) {
    if (f == null) return null;
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${f.year}-${dos(f.month)}-${dos(f.day)}';
  }

  static ReportePatrocinadores patrocinadores(Map<String, dynamic> r) {
  final curso = (r['curso'] as Map<String, dynamic>?) ?? const {};
  final asistencia = (r['asistencia'] as Map<String, dynamic>?) ?? const {};
  return ReportePatrocinadores(
    cursoCodigo: curso['codigo'] as String? ?? '',
    cursoNombre: curso['nombre'] as String? ?? '',
    periodo: r['periodo'] as String? ?? '',
    sedes: (r['sedes'] as num?)?.toInt() ?? 0,
    sesionesRealizadas: (r['sesiones_realizadas'] as num?)?.toInt() ?? 0,
    presentes: (asistencia['presentes'] as num?)?.toInt() ?? 0,
    registrosAsistencia: (asistencia['registros'] as num?)?.toInt() ?? 0,
    porcentajeAsistencia: (asistencia['porcentaje'] as num?)?.toDouble(),
    fotosAptas: (r['fotos_aptas'] as num?)?.toInt() ?? 0,
    fotosUrls: [for (final u in (r['fotos'] as List<dynamic>? ?? const [])) '$u'],
  );
}

  static ResumenSedeReporte resumen(Map<String, dynamic> f) => ResumenSedeReporte(
    sedeId: f['sede_id'] as String,
    nombre: f['nombre'] as String? ?? '',
    institucion: f['institucion'] as String?,
    activa: f['activa'] != false,
    cursos: (f['cursos'] as num?)?.toInt() ?? 0,
    alumnasActivas: (f['alumnas_activas'] as num?)?.toInt() ?? 0,
    asistenciaPromedio: (f['asistencia_promedio'] as num?)?.toDouble(),
    voluntariasActivas: (f['voluntarias_activas'] as num?)?.toInt() ?? 0,
  );

  static ResumenCursoReporte resumenCurso(Map<String, dynamic> f) => ResumenCursoReporte(
    instanciaId: f['instancia_id'] as String,
    sedeId: f['sede_id'] as String,
    sedeNombre: f['sede_nombre'] as String? ?? '',
    cursoCodigo: f['curso_codigo'] as String? ?? '',
    cursoNombre: f['curso_nombre'] as String? ?? '',
    periodo: f['periodo'] as String? ?? '',
    seccion: (f['seccion'] as num?)?.toInt() ?? 1,
    vigente: f['vigente'] != false,
    alumnasActivas: (f['alumnas_activas'] as num?)?.toInt() ?? 0,
    asistenciaPromedio: (f['asistencia_promedio'] as num?)?.toDouble(),
    sesionesRealizadas: (f['sesiones_realizadas'] as num?)?.toInt() ?? 0,
    sesionesTotales: (f['sesiones_totales'] as num?)?.toInt() ?? 0,
    alumnasBajoMeta: (f['alumnas_bajo_meta'] as num?)?.toInt() ?? 0,
    fotosPendientes: (f['fotos_pendientes'] as num?)?.toInt() ?? 0,
  );

  /// Respuesta de dashboard_curso; un {code, message} es un rechazo
  static Resultado<DashboardCurso> dashboardCurso(Object? respuesta) {
    final r = respuesta as Map<String, dynamic>;
    if (r['code'] != null) return Resultado.error(r['message'] as String? ?? 'No tienes permiso para ver este curso.');
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    final curso = r['curso'] as Map<String, dynamic>;
    final alumnas = (r['alumnas'] as Map<String, dynamic>?) ?? const {};
    final sesiones = (r['sesiones'] as Map<String, dynamic>?) ?? const {};
    List<Map<String, dynamic>> lista(String clave) => (r[clave] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    return Resultado.ok(
      DashboardCurso(
        instanciaId: curso['instancia_id'] as String,
        codigo: curso['codigo'] as String? ?? '',
        nombre: curso['nombre'] as String? ?? '',
        sedeNombre: curso['sede_nombre'] as String? ?? '',
        periodo: curso['periodo'] as String? ?? '',
        seccion: (curso['seccion'] as num?)?.toInt() ?? 1,
        diaSemana: curso['dia_semana'] as String?,
        horaInicio: curso['hora_inicio'] as String?,
        horaFin: curso['hora_fin'] as String?,
        porcentajeMinimo: (curso['porcentaje_minimo'] as num?)?.toInt() ?? 80,
        tutoras: [for (final t in curso['tutoras'] as List<dynamic>? ?? const []) if (t != null) '$t'],
        alumnasActivas: n(alumnas['activas']),
        alumnasPreinscritas: n(alumnas['preinscritas']),
        alumnasRetiradas: n(alumnas['retiradas']),
        sesionesTotales: n(sesiones['total']),
        sesionesRealizadas: n(sesiones['realizadas']),
        sesionesProgramadas: n(sesiones['programadas']),
        sesionesSuspendidas: n(sesiones['suspendidas']),
        sesionesSinRegistro: n(sesiones['sin_registro']),
        asistenciaPromedio: (r['asistencia_promedio'] as num?)?.toDouble(),
        clases: [
          for (final c in lista('clases'))
            ClaseDashboard(
              claseId: c['clase_id'] as String,
              numeroSesion: n(c['numero_sesion']),
              fecha: DateTime.parse(c['fecha'] as String),
              estado: c['estado'] as String? ?? 'programada',
              tema: c['tema'] as String?,
              presentes: n(c['presentes']),
              ausentes: n(c['ausentes']),
              justificadas: n(c['justificadas']),
              total: n(c['total']),
            ),
        ],
        bajoMeta: [
          for (final a in lista('bajo_meta'))
            AlumnaBajoMeta(
              inscripcionId: a['inscripcion_id'] as String,
              nombre: a['nombre'] as String? ?? '',
              porcentaje: (a['porcentaje'] as num?)?.toDouble() ?? 0,
              asistidas: n(a['asistidas']),
              realizadas: n(a['realizadas']),
              umbral: n(a['umbral']),
              alertaActiva: a['alerta_activa'] == true,
            ),
        ],
        fotosPendientes: [
          for (final f in lista('fotos_pendientes'))
            FotoPendienteCurso(
              claseId: f['clase_id'] as String,
              numeroSesion: n(f['numero_sesion']),
              fecha: DateTime.parse(f['fecha'] as String),
              tema: f['tema'] as String?,
              horasSinFoto: n(f['horas_sin_foto']),
              tutoras: f['tutoras'] as String?,
            ),
        ],
      ),
    );
  }

  /// Filas de asistencia_por_curso agrupadas en una serie por instancia, en el orden en que llegan
  static List<SerieAsistenciaCurso> seriesPorCurso(List<Map<String, dynamic>> filas) {
    final datos = <String, Map<String, dynamic>>{};
    final puntos = <String, List<PuntoAsistencia>>{};
    for (final f in filas) {
      final id = f['instancia_id'] as String;
      datos.putIfAbsent(id, () => f);
      puntos.putIfAbsent(id, () => []).add(
        PuntoAsistencia(
          fecha: DateTime.parse(f['fecha'] as String),
          presentes: (f['presentes'] as num).toInt(),
          total: (f['total'] as num).toInt(),
        ),
      );
    }
    final series = [
      for (final e in datos.entries)
        SerieAsistenciaCurso(
          instanciaId: e.key,
          sedeId: e.value['sede_id'] as String,
          sedeNombre: e.value['sede_nombre'] as String? ?? '',
          cursoCodigo: e.value['curso_codigo'] as String? ?? '',
          cursoNombre: e.value['curso_nombre'] as String? ?? '',
          seccion: (e.value['seccion'] as num?)?.toInt() ?? 1,
          periodo: e.value['periodo'] as String? ?? '',
          vigente: e.value['vigente'] != false,
          puntos: puntos[e.key]!,
        ),
    ];
    // Orden estable: por sede, curso y sección
    series.sort((a, b) {
      final s = a.sedeNombre.compareTo(b.sedeNombre);
      if (s != 0) return s;
      final c = a.cursoCodigo.compareTo(b.cursoCodigo);
      return c != 0 ? c : a.seccion.compareTo(b.seccion);
    });
    return series;
  }

  /// Suma los cursos de cada sede, clase a clase: las líneas «Por sede» (y «Nacional»)
  /// del dashboard con los mismos cursos que deja pasar el filtro Activos / Inactivos / Todos
  static List<SerieAsistencia> seriesPorSede(List<SerieAsistenciaCurso> cursos) {
    final nombres = <String, String>{};
    final sumas = <String, Map<DateTime, (int, int)>>{};
    for (final c in cursos) {
      nombres[c.sedeId] = c.sedeNombre;
      final porFecha = sumas.putIfAbsent(c.sedeId, () => {});
      for (final p in c.puntos) {
        final (presentes, total) = porFecha[p.fecha] ?? (0, 0);
        porFecha[p.fecha] = (presentes + p.presentes, total + p.total);
      }
    }
    final series = [
      for (final e in sumas.entries)
        SerieAsistencia(
          sedeId: e.key,
          sedeNombre: nombres[e.key]!,
          puntos: [
            for (final f in e.value.keys.toList()..sort())
              PuntoAsistencia(fecha: f, presentes: e.value[f]!.$1, total: e.value[f]!.$2),
          ],
        ),
    ]..sort((a, b) => a.sedeNombre.compareTo(b.sedeNombre));
    return series;
  }

  /// Filas de asistencia_por_clase agrupadas en una serie por sede
  static List<SerieAsistencia> series(List<Map<String, dynamic>> filas) {
    final porSede = <String, (String, List<PuntoAsistencia>)>{};
    for (final f in filas) {
      final id = f['sede_id'] as String;
      final serie = porSede.putIfAbsent(id, () => (f['sede_nombre'] as String? ?? '', []));
      serie.$2.add(
        PuntoAsistencia(
          fecha: DateTime.parse(f['fecha'] as String),
          presentes: (f['presentes'] as num).toInt(),
          total: (f['total'] as num).toInt(),
        ),
      );
    }
    return [
      for (final e in porSede.entries) SerieAsistencia(sedeId: e.key, sedeNombre: e.value.$1, puntos: e.value.$2),
    ];
  }

  /// Respuesta de exportar_reporte; un {code, message} es un rechazo
  static Resultado<Reporte> reporte(Object? respuesta) {
    final r = respuesta as Map<String, dynamic>;
    if (r['code'] != null) return Resultado.error(r['message'] as String? ?? 'No tienes permiso para exportar.');
    return Resultado.ok(
      Reporte(
        encabezados: [for (final e in r['encabezados'] as List<dynamic>) '$e'],
        filas: [
          for (final fila in r['filas'] as List<dynamic>)
            [for (final c in fila as List<dynamic>) c == null ? '' : '$c'],
        ],
        total: (r['total'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  static EventoAuditoria evento(Map<String, dynamic> f) => EventoAuditoria(
    id: f['id'] as String,
    fecha: DateTime.parse(f['fecha_hora'] as String).toLocal(),
    tipo: TipoEventoAuditoria.desdeDb(f['tipo']),
    usuariaNombre: f['usuaria_nombre'] as String? ?? 'Sistema',
    usuariaCorreo: f['usuaria_correo'] as String?,
    sedeNombre: f['sede_nombre'] as String?,
    descripcion: f['descripcion'] as String? ?? '',
    alumnaRut: f['alumna_rut'] as String?,
    alumnaNombre: f['alumna_nombre'] as String?,
    detalle: (f['detalle'] as Map<String, dynamic>?) ?? const {},
  );
}

const _mensajeError = 'No pudimos armar el reporte. Inténtalo nuevamente.';

class SupabaseReportesRepository implements ReportesRepository {
  final SupabaseClient _client;

  SupabaseReportesRepository(this._client);

  @override
  Future<List<ResumenSedeReporte>> resumenSedes() async {
    final filas = await _client.rpc('resumen_sedes') as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoReportes.resumen(f)];
  }

  @override
  Future<List<SerieAsistencia>> asistenciaPorClase() async {
    final filas = await _client.rpc('asistencia_por_clase') as List<dynamic>;
    return MapeoReportes.series(filas.cast<Map<String, dynamic>>());
  }

  @override
  Future<List<SerieAsistenciaCurso>> asistenciaPorCurso() async {
    final filas = await _client.rpc('asistencia_por_curso') as List<dynamic>;
    return MapeoReportes.seriesPorCurso(filas.cast<Map<String, dynamic>>());
  }

  @override
  Future<List<ResumenCursoReporte>> resumenCursos({String? sedeId}) async {
    final filas = await _client.rpc('resumen_cursos', params: {'p_sede_id': sedeId}) as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoReportes.resumenCurso(f)];
  }

  @override
  Future<Resultado<DashboardCurso>> dashboardCurso(String instanciaId) async {
    try {
      final respuesta = await _client.rpc('dashboard_curso', params: {'p_instancia_id': instanciaId});
      return MapeoReportes.dashboardCurso(respuesta);
    } on PostgrestException catch (e) {
      return Resultado.error(switch (e.code) {
        '22023' || '42501' => e.message,
        _ => 'No pudimos cargar el curso. Revisa la conexión e inténtalo nuevamente.',
      });
    }
  }

  @override
  Future<Resultado<Reporte>> vistaPrevia(FiltroReporte filtro) => _reporte(filtro, null);

  @override
  Future<Resultado<Reporte>> exportar(FiltroReporte filtro, FormatoExportacion formato) => _reporte(filtro, formato);

  @override
  Future<Resultado<ReportePatrocinadores>> reportePatrocinadores({
    required String cursoId,
    required String periodo,
    }) async {
      try {
       final respuesta = await _client.rpc(
        'reporte_patrocinadores',
        params: {'p_curso_id': cursoId, 'p_periodo': periodo.trim()},
    );
       return Resultado.ok(MapeoReportes.patrocinadores(respuesta as Map<String, dynamic>));
       } on PostgrestException catch (e) {
        return Resultado.error(switch (e.code) {
      '22023' || '42501' || 'P0001' => e.message,
      _ => _mensajeError,
    });
  }
}

  Future<Resultado<Reporte>> _reporte(FiltroReporte filtro, FormatoExportacion? formato) async {
    try {
      final respuesta = await _client.rpc(
        'exportar_reporte',
        params: {
          'p_tipo': filtro.tipo.name,
          'p_sede_id': filtro.sedeId,
          'p_instancia_id': filtro.instanciaId,
          'p_desde': MapeoReportes.fecha(filtro.desde),
          'p_hasta': MapeoReportes.fecha(filtro.hasta),
          'p_disociado': filtro.disociado,
          'p_formato': (formato ?? FormatoExportacion.csv).extension.toUpperCase(),
          'p_vista_previa': formato == null,
        },
      );
      return MapeoReportes.reporte(respuesta);
    } on PostgrestException catch (e) {
      return Resultado.error(switch (e.code) {
        '22023' || '42501' || 'P0001' => e.message,
        _ => _mensajeError,
      });
    }
  }

  @override
  Future<List<EventoAuditoria>> auditoria({
    DateTime? desde,
    DateTime? hasta,
    String? usuaria,
    TipoEventoAuditoria? tipo,
    String? rutAlumna,
    int limite = 500,
    int offset = 0,
  }) async {
    final filas =
        await _client.rpc(
              'consultar_auditoria',
              params: {
                'p_desde': MapeoReportes.fecha(desde),
                'p_hasta': MapeoReportes.fecha(hasta),
                'p_usuaria': usuaria?.trim().isEmpty ?? true ? null : usuaria!.trim(),
                'p_tipo': tipo?.valorDb,
                'p_rut': rutAlumna?.trim().isEmpty ?? true ? null : rutAlumna!.trim(),
                'p_limite': limite,
                'p_offset': offset,
              },
            )
            as List<dynamic>;
    return [for (final f in filas.cast<Map<String, dynamic>>()) MapeoReportes.evento(f)];
  }
}
