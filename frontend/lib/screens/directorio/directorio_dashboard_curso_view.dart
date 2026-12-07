import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../repositories/justificativos_repository.dart' show Resultado;
import '../../repositories/reportes_repository.dart';
import '../../widgets/ninaspro_stat_card.dart';
import 'directorio_grafico_asistencia.dart';
import 'directorio_widgets.dart';

/// «25 de Octubre»: la fecha de la clase sin el día de la semana
String _fechaSinDia(DateTime f) {
  const meses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];
  return '${f.day} de ${meses[f.month - 1]}';
}

/// Abre el dashboard de un curso en una pantalla propia (RF-10)
Future<void> abrirDashboardCurso(BuildContext context, ReportesRepository repository, String instanciaId) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Dashboard del curso')),
        body: DirectorioDashboardCursoView(repository: repository, instanciaId: instanciaId),
      ),
    ),
  );
}

/// Dashboard por curso de la Directiva (RF-10): alumnas, sesiones realizadas,
/// asistencia clase a clase, alumnas bajo la meta y fotos pendientes.
class DirectorioDashboardCursoView extends StatefulWidget {
  final ReportesRepository repository;
  final String instanciaId;

  const DirectorioDashboardCursoView({super.key, required this.repository, required this.instanciaId});

  @override
  State<DirectorioDashboardCursoView> createState() => _DirectorioDashboardCursoViewState();
}

class _DirectorioDashboardCursoViewState extends State<DirectorioDashboardCursoView> {
  bool _cargando = true;
  String? _error;
  DashboardCurso? _curso;

  /// Orden de la tabla de sesiones: por defecto, la más reciente primero
  bool _sesionesRecientesPrimero = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    Resultado<DashboardCurso> r;
    try {
      r = await widget.repository.dashboardCurso(widget.instanciaId);
    } catch (_) {
      r = const Resultado.error('No pudimos cargar el curso. Revisa la conexión e inténtalo nuevamente.');
    }
    if (!mounted) return;
    setState(() {
      _curso = r.valor;
      _error = r.error;
      _cargando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    final curso = _curso;
    if (_error != null || curso == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? 'No pudimos cargar el curso.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _cargar,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    final seccion = curso.seccion > 1 ? ' · Sección ${String.fromCharCode(64 + curso.seccion)}' : '';
    final horario = [
      if (curso.diaSemana != null) curso.diaSemana!,
      if (curso.horaInicio != null && curso.horaFin != null) '${curso.horaInicio}–${curso.horaFin}',
    ].join(' ');

    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        DirectorioEncabezado(
          titulo: '${curso.nombre} (${curso.codigo})',
          subtitulo: [
            '${curso.sedeNombre} · ${curso.periodo}$seccion',
            if (horario.isNotEmpty) horario,
            curso.tutoras.isEmpty ? 'Sin tutoras asignadas' : 'Tutoras: ${curso.tutoras.join(', ')}',
          ].join(' · '),
        ),
        _buildKpis(curso),
        const SizedBox(height: 20),
        DirectorioPanel(
          titulo: 'Asistencia clase a clase',
          child: curso.serie.puntos.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Aún no hay clases realizadas con asistencia registrada.'),
                )
              : GraficoAsistencia(
                  series: [curso.serie],
                  meta: curso.porcentajeMinimo.toDouble(),
                  etiquetaTotal: 'Curso',
                  conSelector: false,
                ),
        ),
        const SizedBox(height: 20),
        DirectorioPanel(
          titulo: 'Sesiones',
          accion: IconButton(
            key: const Key('dashboard_curso_orden_sesiones'),
            icon: const Icon(Icons.swap_vert_rounded),
            tooltip: _sesionesRecientesPrimero
                ? 'Más recientes primero · toca para invertir'
                : 'Más antiguas primero · toca para invertir',
            onPressed: () => setState(() => _sesionesRecientesPrimero = !_sesionesRecientesPrimero),
          ),
          child: _buildTablaClases(curso),
        ),
        const SizedBox(height: 20),
        DirectorioPanel(titulo: 'Alumnas bajo la meta', child: _buildBajoMeta(curso)),
        const SizedBox(height: 20),
        DirectorioPanel(titulo: 'Fotografías pendientes (> 48 h)', child: _buildFotosPendientes(curso)),
      ],
    );
  }

  Widget _buildKpis(DashboardCurso c) {
    final tarjetas = [
      NinasProStatCard(
        title: 'Alumnas activas',
        value: '${c.alumnasActivas}',
        subtitle: '${c.alumnasPreinscritas} preinscritas · ${c.alumnasRetiradas} retiradas',
        icon: Icons.school_rounded,
      ),
      NinasProStatCard(
        title: 'Asistencia promedio',
        value: c.asistenciaPromedio == null ? '—' : '${c.asistenciaPromedio!.toStringAsFixed(1)}%',
        subtitle: 'Meta del curso: ${c.porcentajeMinimo}%',
        icon: Icons.fact_check_rounded,
        accentColor: NinasProColors.info700,
      ),
      NinasProStatCard(
        title: 'Sesiones realizadas',
        value: '${c.sesionesRealizadas} de ${c.sesionesTotales}',
        subtitle: [
          '${c.sesionesSuspendidas} suspendidas',
          if (c.sesionesSinRegistro > 0) '${c.sesionesSinRegistro} sin pase de lista',
        ].join(' · '),
        icon: Icons.event_available_rounded,
        accentColor: NinasProColors.success700,
      ),
      NinasProStatCard(
        title: 'Fotos pendientes',
        value: '${c.fotosPendientes.length}',
        subtitle: 'Clases sin foto tras 48 h',
        icon: Icons.no_photography_rounded,
        accentColor: NinasProColors.accent700,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columnas = constraints.maxWidth >= 1000 ? 4 : (constraints.maxWidth >= 600 ? 2 : 1);
        final ancho = (constraints.maxWidth - 12 * (columnas - 1)) / columnas;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final t in tarjetas) SizedBox(width: ancho, child: t)],
        );
      },
    );
  }

  /// Clases por fecha (y número de sesión si coinciden)
  static List<ClaseDashboard> _ordenadas(List<ClaseDashboard> clases, {required bool recientesPrimero}) {
    final lista = List.of(clases)
      ..sort((a, b) {
        final f = a.fecha.compareTo(b.fecha);
        return f != 0 ? f : a.numeroSesion.compareTo(b.numeroSesion);
      });
    return recientesPrimero ? lista.reversed.toList() : lista;
  }

  Widget _buildTablaClases(DashboardCurso c) {
    String estado(ClaseDashboard clase) => switch (clase.estado) {
      'realizada' => 'Realizada',
      'suspendida' => 'Suspendida',
      _ => 'Programada',
    };
    TonoChip tono(ClaseDashboard clase) => switch (clase.estado) {
      'realizada' => TonoChip.exito,
      'suspendida' => TonoChip.neutro,
      _ => TonoChip.info,
    };
    return DirectorioTabla(
      columnas: const ['Clase', 'Fecha', 'Tema', 'Estado', 'Presentes', 'Ausentes', 'Justificadas', 'Asistencia'],
      mensajeVacio: 'El curso aún no tiene sesiones.',
      filas: [
        for (final clase in _ordenadas(c.clases, recientesPrimero: _sesionesRecientesPrimero))
          DataRow(cells: [
            DataCell(Text('${clase.numeroSesion}')),
            DataCell(Text(_fechaSinDia(clase.fecha))),
            DataCell(Text(clase.tema ?? '—', overflow: TextOverflow.ellipsis)),
            DataCell(DirectorioChip(estado(clase), tono: tono(clase))),
            DataCell(Text(clase.total == 0 ? '—' : '${clase.presentes}')),
            DataCell(Text(clase.total == 0 ? '—' : '${clase.ausentes}')),
            DataCell(Text(clase.total == 0 ? '—' : '${clase.justificadas}')),
            DataCell(
              clase.total == 0
                  ? const Text('—')
                  : DirectorioChip(
                      '${(clase.presentes * 100 / clase.total).toStringAsFixed(0)}%',
                      tono: clase.presentes * 100 / clase.total >= c.porcentajeMinimo
                          ? TonoChip.exito
                          : TonoChip.advertencia,
                    ),
            ),
          ]),
      ],
    );
  }

  Widget _buildBajoMeta(DashboardCurso c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Asistencia con las reglas del portal de la alumna: la clase justificada cuenta como ausente '
          'salvo que la recupere con ejercicios, y un justificativo aceptado baja la meta al 70 %.',
          style: TextStyle(fontSize: 12, color: NinasProColors.neutral500),
        ),
        const SizedBox(height: 8),
        DirectorioTabla(
          columnas: const ['Alumna', 'Asistencia', 'Clases asistidas', 'Meta', 'Alerta de deserción'],
          mensajeVacio: 'Todas las alumnas con clases registradas están en la meta.',
          filas: [
            for (final a in c.bajoMeta)
              DataRow(cells: [
                DataCell(Text(a.nombre, style: const TextStyle(fontWeight: FontWeight.w700))),
                DataCell(DirectorioChip('${a.porcentaje.toStringAsFixed(1)}%', tono: TonoChip.advertencia)),
                DataCell(Text('${a.asistidas} de ${a.realizadas}')),
                DataCell(Text('${a.umbral}%')),
                DataCell(
                  a.alertaActiva
                      ? const DirectorioChip('Sin atender', tono: TonoChip.error, icono: Icons.notifications_active_rounded)
                      : const Text('—'),
                ),
              ]),
          ],
        ),
      ],
    );
  }

  Widget _buildFotosPendientes(DashboardCurso c) {
    // La clase más reciente primero
    final pendientes = List.of(c.fotosPendientes)..sort((a, b) => b.fecha.compareTo(a.fecha));
    return DirectorioTabla(
      columnas: const ['Clase', 'Fecha', 'Tema', 'Sin foto hace'],
      mensajeVacio: 'Todas las clases realizadas tienen su foto de evidencia.',
      filas: [
        for (final f in pendientes)
          DataRow(cells: [
            DataCell(Text('${f.numeroSesion}')),
            DataCell(Text(_fechaSinDia(f.fecha))),
            DataCell(Text(f.tema ?? '—', overflow: TextOverflow.ellipsis)),
            DataCell(Text(f.horasSinFoto >= 48 ? '${f.horasSinFoto ~/ 24} días' : '${f.horasSinFoto} h')),
          ]),
      ],
    );
  }
}
