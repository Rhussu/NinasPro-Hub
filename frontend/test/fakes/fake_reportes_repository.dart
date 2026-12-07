import 'package:ninas_pro_hub/repositories/justificativos_repository.dart' show Resultado;
import 'package:ninas_pro_hub/repositories/reportes_repository.dart';

/// [ReportesRepository] en memoria: tres sedes con su asistencia, un reporte
/// con dos alumnas y la bitácora. Cada exportación queda en [exportaciones] y
/// en la auditoría, como en `exportar_reporte`.
class FakeReportesRepository implements ReportesRepository {
  final List<ResumenSedeReporte> resumen;
  final List<SerieAsistencia> series;
  final List<EventoAuditoria> eventos;
  final List<ResumenCursoReporte> cursos;

  /// Asistencia por curso para el gráfico «Por curso»
  final List<SerieAsistenciaCurso> seriesCurso;

  /// Detalle de cada curso (RF-10); un curso sin detalle responde que no existe
  final Map<String, DashboardCurso> dashboards;

  /// Cursos cuyo detalle se pidió
  final cursosAbiertos = <String>[];

  /// Exportaciones registradas (la vista previa no cuenta)
  final exportaciones = <(FiltroReporte, FormatoExportacion)>[];

  /// Filtros de cada vista previa pedida
  final vistasPrevias = <FiltroReporte>[];

  /// Si no es null, la base rechaza los reportes con este mensaje
  String? rechazo;

  /// Si es true, falla la conexión al leer
  bool sinConexion = false;

  /// Si es true, los reportes no tienen filas
  bool vacio = false;

  @override
  Future<Resultado<ReportePatrocinadores>> reportePatrocinadores({
    required String cursoId,
    required String periodo,
  }) async {
    if (rechazo != null) return Resultado.error(rechazo);
    return Resultado.ok(
      ReportePatrocinadores(
        cursoCodigo: 'PCB',
        cursoNombre: 'Programación Competitiva Básica',
        periodo: periodo,
        sedes: 2,
        sesionesRealizadas: 8,
        presentes: 64,
        registrosAsistencia: 80,
        porcentajeAsistencia: 80.0,
        fotosAptas: 6,
      ),
    );
  }

  FakeReportesRepository({
    List<ResumenSedeReporte>? resumen,
    List<SerieAsistencia>? series,
    List<EventoAuditoria>? eventos,
    List<ResumenCursoReporte>? cursos,
    List<SerieAsistenciaCurso>? seriesCurso,
    Map<String, DashboardCurso>? dashboards,
  }) : resumen = resumen ?? _resumenDemo,
       series = series ?? seriesDemo(),
       eventos = eventos ?? eventosDemo(),
       cursos = cursos ?? _cursosDemo,
       seriesCurso = seriesCurso ?? seriesCursoDemo(),
       dashboards = dashboards ?? {'inst-pcb': dashboardDemo()};

  static const _cursosDemo = [
    ResumenCursoReporte(
      instanciaId: 'inst-pcb',
      sedeId: 'sede-beauchef',
      sedeNombre: 'Sede Beauchef',
      cursoCodigo: 'PCB',
      cursoNombre: 'Programación Competitiva Básica (Python)',
      periodo: '2026-2',
      alumnasActivas: 8,
      asistenciaPromedio: 77.5,
      sesionesRealizadas: 4,
      sesionesTotales: 10,
      alumnasBajoMeta: 2,
      fotosPendientes: 1,
    ),
    ResumenCursoReporte(
      instanciaId: 'inst-pcb-sj',
      sedeId: 'sede-sj',
      sedeNombre: 'Sede San Joaquín',
      cursoCodigo: 'PCB',
      cursoNombre: 'Programación Competitiva Básica (Python)',
      periodo: '2026-2',
      seccion: 2,
      alumnasActivas: 3,
      asistenciaPromedio: 86.0,
      sesionesRealizadas: 4,
      sesionesTotales: 9,
    ),
    ResumenCursoReporte(
      instanciaId: 'inst-pcb-1',
      sedeId: 'sede-beauchef',
      sedeNombre: 'Sede Beauchef',
      cursoCodigo: 'PCB',
      cursoNombre: 'Programación Competitiva Básica (Python)',
      periodo: '2026-1',
      vigente: false,
      alumnasActivas: 0,
      asistenciaPromedio: 91.2,
      sesionesRealizadas: 12,
      sesionesTotales: 12,
    ),
  ];

  /// Cuatro cursos: en período, dos secciones de PCB en Beauchef y PCB en San Joaquín;
  /// fuera de período, el PCB del semestre anterior en Beauchef
  static List<SerieAsistenciaCurso> seriesCursoDemo() => [
    for (final (id, sede, sedeNombre, seccion, periodo, vigente, mes, total) in [
      ('inst-pcb', 'sede-beauchef', 'Sede Beauchef', 1, '2026-2', true, 10, 8),
      ('inst-pcb-b', 'sede-beauchef', 'Sede Beauchef', 2, '2026-2', true, 10, 6),
      ('inst-pcb-sj', 'sede-sj', 'Sede San Joaquín', 1, '2026-2', true, 10, 3),
      ('inst-pcb-1', 'sede-beauchef', 'Sede Beauchef', 1, '2026-1', false, 4, 10),
    ])
      SerieAsistenciaCurso(
        instanciaId: id,
        sedeId: sede,
        sedeNombre: sedeNombre,
        cursoCodigo: 'PCB',
        cursoNombre: 'Programación Competitiva Básica (Python)',
        seccion: seccion,
        periodo: periodo,
        vigente: vigente,
        puntos: [
          for (var i = 0; i < 4; i++)
            PuntoAsistencia(fecha: DateTime(2026, mes, 3 + 7 * i), presentes: total - 1 - i % 2, total: total),
        ],
      ),
  ];

  /// Curso de Beauchef: 4 clases realizadas, una suspendida, dos alumnas bajo la meta y una foto pendiente
  static DashboardCurso dashboardDemo() => DashboardCurso(
    instanciaId: 'inst-pcb',
    codigo: 'PCB',
    nombre: 'Programación Competitiva Básica (Python)',
    sedeNombre: 'Sede Beauchef',
    periodo: '2026-2',
    diaSemana: 'Sábado',
    horaInicio: '10:00',
    horaFin: '13:00',
    tutoras: const ['Daniela Valenzuela Castro', 'Camila Sepúlveda Rivas'],
    alumnasActivas: 8,
    alumnasPreinscritas: 1,
    alumnasRetiradas: 1,
    sesionesTotales: 10,
    sesionesRealizadas: 4,
    sesionesProgramadas: 6,
    sesionesSuspendidas: 1,
    asistenciaPromedio: 77.5,
    clases: [
      for (var i = 0; i < 4; i++)
        ClaseDashboard(
          claseId: 'clase-${i + 1}',
          numeroSesion: i + 1,
          fecha: DateTime(2026, 10, 3 + 7 * i),
          estado: 'realizada',
          tema: 'Tema ${i + 1}',
          presentes: 6 + i % 2,
          ausentes: 2 - i % 2,
          total: 8,
        ),
      ClaseDashboard(claseId: 'clase-5', numeroSesion: 5, fecha: DateTime(2026, 10, 31), estado: 'suspendida'),
      ClaseDashboard(claseId: 'clase-6', numeroSesion: 6, fecha: DateTime(2026, 11, 7), estado: 'programada'),
    ],
    bajoMeta: const [
      AlumnaBajoMeta(
        inscripcionId: 'insc-1',
        nombre: 'Florencia Muñoz Tapia',
        porcentaje: 50,
        asistidas: 2,
        realizadas: 4,
        umbral: 80,
        alertaActiva: true,
      ),
      AlumnaBajoMeta(
        inscripcionId: 'insc-2',
        nombre: 'Josefa Rojas Pérez',
        porcentaje: 66.7,
        asistidas: 2,
        realizadas: 3,
        umbral: 70,
      ),
    ],
    fotosPendientes: [
      FotoPendienteCurso(
        claseId: 'clase-4',
        numeroSesion: 4,
        fecha: DateTime(2026, 10, 24),
        tema: 'Tema 4',
        horasSinFoto: 72,
        tutoras: 'Daniela Valenzuela Castro',
      ),
    ],
  );

  static const _resumenDemo = [
    ResumenSedeReporte(
      sedeId: 'sede-beauchef',
      nombre: 'Sede Beauchef',
      institucion: 'Universidad de Chile (FCFM)',
      cursos: 1,
      alumnasActivas: 8,
      asistenciaPromedio: 78.6,
      voluntariasActivas: 9,
    ),
    ResumenSedeReporte(
      sedeId: 'sede-sj',
      nombre: 'Sede San Joaquín',
      institucion: 'Pontificia Universidad Católica de Chile',
      cursos: 1,
      alumnasActivas: 3,
      asistenciaPromedio: 85.0,
      voluntariasActivas: 3,
    ),
    ResumenSedeReporte(
      sedeId: 'sede-valpo',
      nombre: 'Sede Valparaíso',
      activa: false,
      cursos: 0,
      alumnasActivas: 0,
      voluntariasActivas: 0,
    ),
  ];

  static List<SerieAsistencia> seriesDemo() => [
    SerieAsistencia(
      sedeId: 'sede-beauchef',
      sedeNombre: 'Sede Beauchef',
      puntos: [
        for (var i = 0; i < 4; i++)
          PuntoAsistencia(fecha: DateTime(2026, 10, 3 + 7 * i), presentes: 6 + i % 2, total: 8),
      ],
    ),
    SerieAsistencia(
      sedeId: 'sede-sj',
      sedeNombre: 'Sede San Joaquín',
      puntos: [
        for (var i = 0; i < 4; i++)
          PuntoAsistencia(fecha: DateTime(2026, 10, 3 + 7 * i), presentes: 2 + i % 2, total: 3),
      ],
    ),
  ];

  static List<EventoAuditoria> eventosDemo() => [
    EventoAuditoria(
      id: 'ev-1',
      fecha: DateTime(2026, 11, 14, 12, 30),
      tipo: TipoEventoAuditoria.modificacion,
      usuariaNombre: 'Daniela Valenzuela Castro',
      usuariaCorreo: 'daniela.valenzuela@ninaspro.cl',
      sedeNombre: 'Sede Beauchef',
      descripcion: 'Asistencia de alumna: estado: ausente → presente',
      alumnaRut: '22.341.890-2',
      alumnaNombre: 'Valentina Soto Morales',
      detalle: const {
        'tabla': 'asistencia_alumnas',
        'anterior': {'estado': 'ausente'},
        'nuevo': {'estado': 'presente'},
      },
    ),
    EventoAuditoria(
      id: 'ev-2',
      fecha: DateTime(2026, 11, 13, 9),
      tipo: TipoEventoAuditoria.accesoDenegado,
      usuariaNombre: 'Fernanda Pizarro León',
      usuariaCorreo: 'fernanda.pizarro@ninaspro.cl',
      descripcion: 'Acceso denegado: pase de lista de otra sede',
      detalle: const {'recurso': 'lista_asistencia_clase'},
    ),
    EventoAuditoria(
      id: 'ev-3',
      fecha: DateTime(2026, 11, 12, 18),
      tipo: TipoEventoAuditoria.seguridad,
      usuariaNombre: 'intruso@correo.cl',
      descripcion: 'Registro rechazado: el correo no estaba autorizado',
    ),
  ];

  Reporte _reporte(FiltroReporte f, {required bool completo}) {
    const identificables = ['RUT', 'Nombres', 'Apellidos'];
    final encabezados = [
      'Sede',
      'Curso',
      if (f.disociado) 'Alumna' else ...identificables,
      f.tipo == TipoReporte.participacion ? 'Ejercicios' : 'Estado',
    ];
    final alumnas = [('22.341.890-2', 'Valentina', 'Soto Morales'), ('21.904.331-7', 'Florencia', 'Muñoz Tapia')];
    final sinFilas = vacio;
    final filas = sinFilas
        ? <List<String>>[]
        : [
            for (var i = 0; i < 12; i++)
              [
                'Sede Beauchef',
                'PCB',
                if (f.disociado)
                  'ALUMNA-00${i % 2 + 1}'
                else ...[
                  alumnas[i % 2].$1,
                  alumnas[i % 2].$2,
                  alumnas[i % 2].$3,
                ],
                f.tipo == TipoReporte.participacion ? '${i + 1}' : (i % 3 == 0 ? 'Ausente' : 'Presente'),
              ],
          ];
    return Reporte(encabezados: encabezados, filas: completo ? filas : filas.take(10).toList(), total: filas.length);
  }

  @override
  Future<List<ResumenSedeReporte>> resumenSedes() async {
    if (sinConexion) throw Exception('sin conexión');
    return List.of(resumen);
  }

  @override
  Future<List<SerieAsistencia>> asistenciaPorClase() async => List.of(series);

  @override
  Future<List<SerieAsistenciaCurso>> asistenciaPorCurso() async => List.of(seriesCurso);

  @override
  Future<List<ResumenCursoReporte>> resumenCursos({String? sedeId}) async {
    if (sinConexion) throw Exception('sin conexión');
    return [for (final c in cursos) if (sedeId == null || c.sedeId == sedeId) c];
  }

  @override
  Future<Resultado<DashboardCurso>> dashboardCurso(String instanciaId) async {
    cursosAbiertos.add(instanciaId);
    if (rechazo != null) return Resultado.error(rechazo);
    final d = dashboards[instanciaId];
    return d == null ? const Resultado.error('El curso no existe.') : Resultado.ok(d);
  }

  @override
  Future<Resultado<Reporte>> vistaPrevia(FiltroReporte filtro) async {
    vistasPrevias.add(filtro);
    if (rechazo != null) return Resultado.error(rechazo);
    return Resultado.ok(_reporte(filtro, completo: false));
  }

  @override
  Future<Resultado<Reporte>> exportar(FiltroReporte filtro, FormatoExportacion formato) async {
    if (rechazo != null) return Resultado.error(rechazo);
    final reporte = _reporte(filtro, completo: true);
    exportaciones.add((filtro, formato));
    eventos.insert(
      0,
      EventoAuditoria(
        id: 'ev-exp-${exportaciones.length}',
        fecha: DateTime.now(),
        tipo: TipoEventoAuditoria.exportacion,
        usuariaNombre: 'Directiva Nacional',
        usuariaCorreo: 'directiva@ninaspro.cl',
        descripcion:
            'Exportó ${filtro.tipo.name} en ${formato.extension.toUpperCase()}: ${reporte.total} filas'
            '${filtro.disociado ? ', disociado' : ''}',
      ),
    );
    return Resultado.ok(reporte);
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
    if (sinConexion) throw Exception('sin conexión');
    String limpio(String s) => s.replaceAll(RegExp(r'[^0-9kK]'), '').toUpperCase();
    final u = usuaria?.trim().toLowerCase() ?? '';
    final rut = limpio(rutAlumna ?? '');
    final filtrados = [
      for (final e in eventos)
        if ((tipo == null || e.tipo == tipo) &&
            (u.isEmpty ||
                e.usuariaNombre.toLowerCase().contains(u) ||
                (e.usuariaCorreo ?? '').toLowerCase().contains(u)) &&
            (rut.isEmpty || limpio(e.alumnaRut ?? '') == rut) &&
            (desde == null || !e.fecha.isBefore(desde)) &&
            (hasta == null || e.fecha.isBefore(hasta.add(const Duration(days: 1)))))
          e,
    ];
    filtrados.sort((a, b) {
      final porFecha = b.fecha.compareTo(a.fecha);
      if (porFecha != 0) return porFecha;
      return b.id.compareTo(a.id);
    });
    return filtrados.skip(offset).take(limite).toList();
  }
}
