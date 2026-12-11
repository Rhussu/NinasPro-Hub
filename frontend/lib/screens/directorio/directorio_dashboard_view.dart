import 'package:flutter/material.dart';
import '../../config/ninaspro_colors.dart';
import '../../repositories/reportes_repository.dart';
import '../../widgets/ninaspro_planificacion_hoy.dart' show formatearFechaClase;
import '../../widgets/ninaspro_stat_card.dart';
import 'directorio_dashboard_curso_view.dart';
import 'directorio_desktop_screen.dart';
import 'directorio_grafico_asistencia.dart';
import 'directorio_widgets.dart';

/// Filtro del dashboard: Activos (por defecto), Inactivos o Todos.
/// Un curso está activo si hoy está en su período; una sede, si está marcada como activa.
enum FiltroEstadoDashboard {
  activos('Activos'),
  inactivos('Inactivos'),
  todos('Todos');

  final String etiqueta;
  const FiltroEstadoDashboard(this.etiqueta);

  bool deja(bool activo) => switch (this) {
    activos => activo,
    inactivos => !activo,
    todos => true,
  };
}

/// Dashboard nacional de la Directiva: indicadores totales, gráfico de asistencia clase a clase,
/// tabla por sede, tabla por curso (RF-10) y accesos rápidos. Al tocar una sede se filtran sus
/// cursos, y al tocar un curso se abre su dashboard. El filtro Activos / Inactivos / Todos del
/// encabezado aplica al gráfico y a las dos tablas.
/// Las alertas de deserción y los justificativos los ve el Equipo de Gestión de cada sede.
class DirectorioDashboardView extends StatefulWidget {
  final ReportesRepository repository;
  final ValueChanged<SeccionDirectorio> onNavegar;

  const DirectorioDashboardView({super.key, required this.repository, required this.onNavegar});

  @override
  State<DirectorioDashboardView> createState() => _DirectorioDashboardViewState();
}

class _DirectorioDashboardViewState extends State<DirectorioDashboardView> {
  bool _cargando = true;
  String? _error;
  List<ResumenSedeReporte> _resumen = [];
  List<SerieAsistenciaCurso> _asistenciaCursos = [];
  List<ResumenCursoReporte> _cursos = [];

  /// Sede elegida en la tabla por curso; null = todas
  String? _sedeCursos;

  FiltroEstadoDashboard _estado = FiltroEstadoDashboard.activos;

  /// Palabra para los mensajes vacíos: «activos», «inactivos» o nada
  String get _calificativo => switch (_estado) {
    FiltroEstadoDashboard.activos => ' activos',
    FiltroEstadoDashboard.inactivos => ' inactivos',
    FiltroEstadoDashboard.todos => '',
  };

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    try {
      final resumen = await widget.repository.resumenSedes();
      final cursos = await widget.repository.resumenCursos();
      final asistenciaCursos = await widget.repository.asistenciaPorCurso();
      if (!mounted) return;
      setState(() {
        _resumen = resumen;
        _asistenciaCursos = asistenciaCursos;
        _cursos = cursos;
        _error = null;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No pudimos cargar los indicadores. Revisa la conexión e inténtalo nuevamente.';
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _cargando = true);
                _cargarDatos();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    final alumnas = _resumen.fold(0, (t, r) => t + r.alumnasActivas);
    final voluntarias = _resumen.fold(0, (t, r) => t + r.voluntariasActivas);
    final sedesActivas = _resumen.where((r) => r.activa).length;

    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        DirectorioEncabezado(
          titulo: 'Dashboard nacional',
          subtitulo: '$sedesActivas ${sedesActivas == 1 ? 'sede activa' : 'sedes activas'} · '
              '${formatearFechaClase(DateTime.now())}',
          acciones: [
            SegmentedButton<FiltroEstadoDashboard>(
              key: const Key('dashboard_filtro_estado'),
              showSelectedIcon: false,
              segments: [
                for (final e in FiltroEstadoDashboard.values) ButtonSegment(value: e, label: Text(e.etiqueta)),
              ],
              selected: {_estado},
              onSelectionChanged: (s) => setState(() => _estado = s.first),
            ),
          ],
        ),
        _buildKpis(alumnas, voluntarias),
        const SizedBox(height: 20),
        DirectorioPanel(
          titulo: 'Asistencia por clase',
          child: _buildGrafico(),
        ),
        const SizedBox(height: 20),
        DirectorioPanel(
          titulo: 'Indicadores por sede',
          child: _buildTablaSedes(),
        ),
        const SizedBox(height: 20),
        DirectorioPanel(
          titulo: 'Indicadores por curso',
          accion: FiltroDesplegable<String>(
            key: const Key('dashboard_sede_cursos'),
            etiqueta: 'Sede',
            valor: _sedeCursos,
            opciones: {for (final r in _resumen) r.sedeId: r.nombre},
            onChanged: (id) => setState(() => _sedeCursos = id),
          ),
          child: _buildTablaCursos(),
        ),
        const SizedBox(height: 20),
        _buildAccesosRapidos(),
      ],
    );
  }

  Widget _buildKpis(int alumnas, int voluntarias) {
    final tarjetas = [
      NinasProStatCard(
        title: 'Alumnas activas',
        value: '$alumnas',
        subtitle: 'En ${_resumen.fold(0, (t, r) => t + r.cursos)} cursos activos',
        icon: Icons.school_rounded,
        onTap: () => widget.onNavegar(SeccionDirectorio.alumnas),
      ),
      NinasProStatCard(
        title: 'Voluntarias activas',
        value: '$voluntarias',
        subtitle: 'Tutoras y Equipo de Gestión',
        icon: Icons.volunteer_activism_rounded,
        accentColor: NinasProColors.accent700,
        onTap: () => widget.onNavegar(SeccionDirectorio.voluntariado),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columnas = constraints.maxWidth >= 600 ? 2 : 1;
        final ancho = (constraints.maxWidth - 12 * (columnas - 1)) / columnas;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final t in tarjetas) SizedBox(width: ancho, child: t)],
        );
      },
    );
  }

  /// Las líneas Nacional y Por sede suman los mismos cursos que la vista Por curso
  Widget _buildGrafico() {
    final cursos = [
      for (final c in _asistenciaCursos)
        if (_estado.deja(c.vigente)) c,
    ];
    if (cursos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Aún no hay clases realizadas con asistencia registrada en cursos$_calificativo.'),
      );
    }
    return GraficoAsistencia(series: MapeoReportes.seriesPorSede(cursos), seriesCurso: cursos);
  }

  Widget _buildTablaSedes() {
    return DirectorioTabla(
      columnas: const ['Sede', 'Institución', 'Cursos', 'Alumnas', 'Asistencia', 'Voluntarias'],
      mensajeVacio: switch (_estado) {
        FiltroEstadoDashboard.activos => 'No hay sedes activas.',
        FiltroEstadoDashboard.inactivos => 'No hay sedes inactivas.',
        FiltroEstadoDashboard.todos => 'No hay sedes registradas.',
      },
      filas: [
        for (final r in _resumen.where((r) => _estado.deja(r.activa)))
          // Tocar una sede filtra la tabla por curso
          DataRow(onSelectChanged: (_) => setState(() => _sedeCursos = r.sedeId), cells: [
            DataCell(Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(r.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (!r.activa) ...[
                  const SizedBox(width: 8),
                  DirectorioChip(etiquetaEstado('inactiva'), tono: tonoEstado('inactiva')),
                ],
              ],
            )),
            DataCell(Text(r.institucion ?? '—')),
            DataCell(Text('${r.cursos}')),
            DataCell(Text('${r.alumnasActivas}')),
            DataCell(switch (r.asistenciaPromedio) {
              null => const DirectorioChip('—', tono: TonoChip.neutro),
              final p => DirectorioChip(
                  '${p.toStringAsFixed(1)}%',
                  tono: p >= 80 ? TonoChip.exito : TonoChip.advertencia,
                ),
            }),
            DataCell(Text('${r.voluntariasActivas}')),
          ]),
      ],
    );
  }

  Widget _buildTablaCursos() {
    final cursos = _cursos
        .where((c) => _estado.deja(c.vigente) && (_sedeCursos == null || c.sedeId == _sedeCursos))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Toca un curso para ver su asistencia clase a clase, las alumnas bajo la meta y las fotos pendientes.',
          style: TextStyle(fontSize: 12, color: NinasProColors.neutral500),
        ),
        const SizedBox(height: 8),
        DirectorioTabla(
          columnas: const ['Curso', 'Sede', 'Período', 'Alumnas', 'Asistencia', 'Sesiones', 'Bajo la meta', 'Fotos pendientes'],
          mensajeVacio: _sedeCursos == null ? 'No hay cursos$_calificativo.' : 'No hay cursos$_calificativo en esta sede.',
          filas: [
            for (final c in cursos)
              DataRow(
                onSelectChanged: (_) => abrirDashboardCurso(context, widget.repository, c.instanciaId),
                cells: [
                  DataCell(Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Indica que la fila abre el dashboard del curso
                      Icon(
                        Icons.arrow_outward_rounded,
                        size: 16,
                        semanticLabel: 'Abrir dashboard del curso',
                        color: Theme.of(context).brightness == Brightness.dark
                            ? NinasProColors.primary300
                            : NinasProColors.primary700,
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: c.cursoNombre,
                        child: Text(c.nombreCorto, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      if (!c.vigente) ...[
                        const SizedBox(width: 8),
                        const DirectorioChip('Fuera de período', tono: TonoChip.neutro),
                      ],
                    ],
                  )),
                  DataCell(Text(c.sedeNombre)),
                  DataCell(Text(c.periodo)),
                  DataCell(Text('${c.alumnasActivas}')),
                  DataCell(switch (c.asistenciaPromedio) {
                    null => const DirectorioChip('—', tono: TonoChip.neutro),
                    final p => DirectorioChip(
                        '${p.toStringAsFixed(1)}%',
                        tono: p >= 80 ? TonoChip.exito : TonoChip.advertencia,
                      ),
                  }),
                  DataCell(Text('${c.sesionesRealizadas} de ${c.sesionesTotales}')),
                  DataCell(c.alumnasBajoMeta == 0
                      ? const Text('—')
                      : DirectorioChip('${c.alumnasBajoMeta}', tono: TonoChip.advertencia)),
                  DataCell(c.fotosPendientes == 0
                      ? const Text('—')
                      : DirectorioChip('${c.fotosPendientes}', tono: TonoChip.error)),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildAccesosRapidos() {
    Widget acceso(IconData icono, String texto, SeccionDirectorio seccion) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
            onPressed: () => widget.onNavegar(seccion),
            icon: Icon(icono, size: 18),
            label: Text(texto),
          ),
        );

    return DirectorioPanel(
      titulo: 'Accesos rápidos',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          acceso(Icons.upload_file_rounded, 'Cargar nómina de alumnas', SeccionDirectorio.alumnas),
          acceso(Icons.person_add_alt_1_rounded, 'Registrar voluntarias', SeccionDirectorio.voluntariado),
          acceso(Icons.file_download_rounded, 'Exportar reportes', SeccionDirectorio.exportar),
          acceso(Icons.policy_rounded, 'Revisar la auditoría', SeccionDirectorio.auditoria),
          const SizedBox(height: 4),
          const Text(
            'Las sedes, los cursos, las instancias y los roles de tutoras se administran desde Ajustes (⚙️).',
            style: TextStyle(fontSize: 12, color: NinasProColors.neutral500),
          ),
        ],
      ),
    );
  }
}
