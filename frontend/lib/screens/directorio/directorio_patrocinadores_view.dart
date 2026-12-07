import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../models/hub_models.dart' show CursoCatalogo;
import '../../repositories/catalogo_repository.dart';
import '../../repositories/reportes_repository.dart';
import '../../utils/exportacion.dart';
import '../../widgets/ninaspro_stat_card.dart';
import 'directorio_widgets.dart';

/// Reporte agregado por curso y período para rendición a patrocinadores (RF-15).
///
/// Muestra solo métricas consolidadas (sedes, sesiones realizadas, asistencia
/// agregada y fotos aptas para evidencia) sin datos personales (RB-5, RB-9).
class DirectorioPatrocinadoresView extends StatefulWidget {
  final ReportesRepository repository;
  final CatalogoRepository catalogo;

  const DirectorioPatrocinadoresView({
    super.key,
    required this.repository,
    required this.catalogo,
  });

  @override
  State<DirectorioPatrocinadoresView> createState() => _DirectorioPatrocinadoresViewState();
}

class _DirectorioPatrocinadoresViewState extends State<DirectorioPatrocinadoresView> {
  List<CursoCatalogo> _cursos = [];
  List<String> _periodos = [];
  String? _cursoId;
  String? _periodo;

  bool _cargandoCatalogo = true;
  bool _generando = false;
  String? _error;
  ReportePatrocinadores? _reporte;

  @override
  void initState() {
    super.initState();
    _cargarFiltros();
  }

  Future<void> _cargarFiltros() async {
    try {
      final cursos = await widget.catalogo.cursos();
      final instancias = await widget.catalogo.instancias();
      final periodos = <String>{
        for (final i in instancias) '${i.anio}-${i.semestre}',
      }.toList()
        ..sort((a, b) => b.compareTo(a));

      if (!mounted) return;
      setState(() {
        _cursos = cursos;
        _periodos = periodos;
        _cursoId = cursos.firstOrNull?.id;
        _periodo = periodos.firstOrNull;
        _cargandoCatalogo = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargandoCatalogo = false;
        _error = 'No pudimos cargar los cursos y períodos. Revisa tu conexión.';
      });
    }
  }

  Future<void> _generar() async {
    final cursoId = _cursoId;
    final periodo = _periodo;
    if (cursoId == null || periodo == null || periodo.isEmpty) return;

    setState(() {
      _generando = true;
      _error = null;
    });

    final resultado = await widget.repository.reportePatrocinadores(
      cursoId: cursoId,
      periodo: periodo,
    );

    if (!mounted) return;
    setState(() {
      _generando = false;
      if (resultado.ok) {
        _reporte = resultado.valor;
      } else {
        _error = resultado.error;
      }
    });
  }

  void _exportar(FormatoExportacion formato) {
    final r = _reporte;
    if (r == null) return;
    final asistenciaPct = r.porcentajeAsistencia == null ? 'Sin registros' : '${r.porcentajeAsistencia}%';
    exportarTabla(
      nombreBase: 'patrocinadores_${r.cursoCodigo}_${r.periodo}',
      hoja: 'Patrocinadores',
      formato: formato,
      encabezados: const [
        'curso_codigo',
        'curso_nombre',
        'periodo',
        'sedes_activas',
        'sesiones_realizadas',
        'asistencias_presentes',
        'registros_asistencia',
        'porcentaje_asistencia',
        'fotos_aptas_evidencia',
      ],
      filas: [
        [
          r.cursoCodigo,
          r.cursoNombre,
          r.periodo,
          '${r.sedes}',
          '${r.sesionesRealizadas}',
          '${r.presentes}',
          '${r.registrosAsistencia}',
          asistenciaPct,
          '${r.fotosAptas}',
        ],
      ],
    );
    mostrarAviso(context, '📄 patrocinadores_${r.cursoCodigo}_${r.periodo}.${formato.extension} descargado.');
  }

  @override
  Widget build(BuildContext context) {
    if (_cargandoCatalogo) return const Center(child: CircularProgressIndicator());

    final r = _reporte;

    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        const DirectorioEncabezado(
          titulo: 'Reporte para patrocinadores',
          subtitulo: 'Cifras consolidadas de impacto y evidencias aptas por curso y período, sin datos personales.',
        ),
        DirectorioPanel(
          titulo: 'Parámetros del reporte',
          child: Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: DropdownButtonFormField<String>(
                  initialValue: _cursoId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Curso', border: OutlineInputBorder()),
                  items: [
                    for (final c in _cursos)
                      DropdownMenuItem(value: c.id, child: Text('${c.codigo} · ${c.nombre}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _cursoId = v),
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  initialValue: _periodo,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Período', border: OutlineInputBorder()),
                  items: [
                    for (final p in _periodos) DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: (v) => setState(() => _periodo = v),
                ),
              ),
              FilledButton.icon(
                onPressed: (_generando || _cursoId == null || _periodo == null) ? null : _generar,
                icon: _generando
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.analytics_rounded, size: 18),
                label: const Text('Generar reporte'),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: NinasProColors.error700, fontWeight: FontWeight.w600)),
        ],
        if (r != null) ...[
          const SizedBox(height: 20),
          DirectorioPanel(
            titulo: '${r.cursoCodigo} · ${r.cursoNombre} (${r.periodo})',
            accion: PopupMenuButton<FormatoExportacion>(
              tooltip: 'Descargar resumen',
              onSelected: _exportar,
              itemBuilder: (_) => [
                for (final f in FormatoExportacion.values) PopupMenuItem(value: f, child: Text('Descargar ${f.etiqueta}')),
              ],
              child: const IgnorePointer(
                child: OutlinedButton(
                  onPressed: null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Icon(Icons.file_download_rounded, size: 18), SizedBox(width: 8), Text('Exportar resumen')],
                  ),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 220,
                      child: NinasProStatCard(
                        icon: Icons.location_city_rounded,
                        title: 'Sedes participantes',
                        value: '${r.sedes}',
                        accentColor: NinasProColors.primary700,
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: NinasProStatCard(
                        icon: Icons.event_available_rounded,
                        title: 'Sesiones realizadas',
                        value: '${r.sesionesRealizadas}',
                        accentColor: NinasProColors.secondary700,
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: NinasProStatCard(
                        icon: Icons.how_to_reg_rounded,
                        title: 'Asistencia',
                        subtitle: '${r.presentes} de ${r.registrosAsistencia} registros',
                        value: r.porcentajeAsistencia == null ? '—' : '${r.porcentajeAsistencia}%',
                        accentColor: NinasProColors.success700,
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: NinasProStatCard(
                        icon: Icons.photo_library_rounded,
                        title: 'Fotos aptas (evidencia)',
                        value: '${r.fotosAptas}',
                        accentColor: NinasProColors.accent700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'Galería de evidencias aptas recientes',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                if (r.fotosUrls.isEmpty)
                  const Text(
                    'No hay fotografías marcadas como aptas para evidencia en este curso y período.',
                    style: TextStyle(color: NinasProColors.neutral500),
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final url in r.fotosUrls)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 180,
                            height: 120,
                            color: NinasProColors.neutral100,
                            child: Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(Icons.broken_image_outlined, color: NinasProColors.neutral500),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}