import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../models/hub_models.dart' show Curso;
import '../../repositories/planificacion_repository.dart';
import '../../widgets/ninaspro_planificacion_hoy.dart' show formatearFechaClase;
import 'editor_planificacion_sheet.dart';

/// Planificación del curso (RF-13): las clases con su tema, sus recursos y si
/// ya la ven las alumnas. Al tocar una clase se abre su editor.
/// La usan las tutoras y el Equipo de Gestión de la sede.
class PlanificacionCursoView extends StatefulWidget {
  final PlanificacionRepository repository;

  /// Cursos que opera la usuaria; si hay más de uno se elige arriba
  final List<Curso> cursos;

  /// Curso que se muestra al abrir (el de la pantalla principal)
  final String? cursoInicialId;

  const PlanificacionCursoView({super.key, required this.repository, required this.cursos, this.cursoInicialId});

  @override
  State<PlanificacionCursoView> createState() => _PlanificacionCursoViewState();
}

class _PlanificacionCursoViewState extends State<PlanificacionCursoView> {
  String? _cursoId;
  bool _cargando = true;
  String? _error;
  List<PlanificacionClase> _clases = const [];

  @override
  void initState() {
    super.initState();
    _cursoId = widget.cursos.where((c) => c.id == widget.cursoInicialId).firstOrNull?.id ?? widget.cursos.firstOrNull?.id;
    _cargar();
  }

  Future<void> _cargar() async {
    final id = _cursoId;
    if (id == null) {
      setState(() => _cargando = false);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final clases = await widget.repository.planificacionCurso(id);
      if (!mounted) return;
      setState(() {
        _clases = clases;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No pudimos cargar la planificación. Revisa la conexión e inténtalo nuevamente.';
        _cargando = false;
      });
    }
  }

  Future<void> _editar(PlanificacionClase clase) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await mostrarEditorPlanificacion(context, widget.repository, clase) || !mounted) return;
    messenger.showSnackBar(
      const SnackBar(backgroundColor: NinasProColors.success700, content: Text('Planificación actualizada.')),
    );
    await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cursos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No tienes cursos asignados para planificar.', textAlign: TextAlign.center),
        ),
      );
    }

    final planificadas = _clases.where((c) => c.tienePlanificacion).length;
    final publicadas = _clases.where((c) => c.tienePlanificacion && c.publicado).length;
    final activas = _clases.where((c) => !c.suspendida).length;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.cursos.length > 1) ...[
            DropdownButtonFormField<String>(
              key: const Key('planificacion_curso'),
              initialValue: _cursoId,
              decoration: const InputDecoration(labelText: 'Curso', border: OutlineInputBorder()),
              items: [
                for (final c in widget.cursos)
                  DropdownMenuItem(value: c.id, child: Text('${c.nombre} · ${c.sedeNombre}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) {
                if (id == null || id == _cursoId) return;
                setState(() => _cursoId = id);
                _cargar();
              },
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'Toca una clase para escribir su tema, su descripción y sus recursos. '
            'Las alumnas solo ven las clases marcadas como visibles.',
            style: TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          if (_cargando)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Column(
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _cargar,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reintentar'),
                ),
              ],
            )
          else if (_clases.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Este curso aún no tiene clases programadas.', textAlign: TextAlign.center),
            )
          else ...[
            Text(
              '$planificadas de $activas clases planificadas · $publicadas visibles para las alumnas',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (final c in _clases) ...[
              _TarjetaPlanificacion(clase: c, onTap: c.suspendida ? null : () => _editar(c)),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}

class _TarjetaPlanificacion extends StatelessWidget {
  final PlanificacionClase clase;
  final VoidCallback? onTap;

  const _TarjetaPlanificacion({required this.clase, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;
    final c = clase;

    final (etiqueta, fondo, texto) = c.suspendida
        ? ('Suspendida', NinasProColors.neutral100, NinasProColors.neutral900)
        : !c.tienePlanificacion
        ? ('Sin planificar', NinasProColors.warning100, NinasProColors.warning900)
        : c.publicado
        ? ('Visible', NinasProColors.success100, NinasProColors.success900)
        : ('Borrador', NinasProColors.info100, NinasProColors.info900);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isDark ? NinasProColors.dark600 : NinasProColors.neutral300),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Clase ${c.numeroSesion}${c.esEspecial ? ' · especial' : ''} · ${formatearFechaClase(c.fecha)}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: NinasProColors.primary700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.tienePlanificacion ? c.tema! : (c.suspendida ? 'Clase suspendida' : 'Sin tema todavía'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: c.tienePlanificacion ? null : secundario,
                      ),
                    ),
                    if (c.recursos.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        c.recursos.length == 1 ? '1 recurso' : '${c.recursos.length} recursos',
                        style: TextStyle(fontSize: 12, color: secundario),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
                child: Text(etiqueta, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: texto)),
              ),
              if (onTap != null) Icon(Icons.chevron_right_rounded, color: secundario),
            ],
          ),
        ),
      ),
    );
  }
}
