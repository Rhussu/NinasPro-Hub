import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../repositories/planificacion_repository.dart';
import '../../widgets/ninaspro_planificacion_hoy.dart' show formatearFechaClase;

/// Abre el editor de la planificación de una clase (RF-13).
/// Devuelve true si se guardó o se quitó la planificación.
Future<bool> mostrarEditorPlanificacion(
  BuildContext context,
  PlanificacionRepository repository,
  PlanificacionClase clase,
) async {
  final guardado = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => EditorPlanificacionSheet(repository: repository, clase: clase),
  );
  return guardado ?? false;
}

/// Un recurso mientras se edita
class _RecursoEditable {
  final TextEditingController titulo;
  final TextEditingController url;
  TipoRecurso tipo;

  _RecursoEditable({String titulo = '', String url = '', this.tipo = TipoRecurso.slides})
    : titulo = TextEditingController(text: titulo),
      url = TextEditingController(text: url);

  void dispose() {
    titulo.dispose();
    url.dispose();
  }
}

/// Formulario de la planificación: tema, descripción, recursos y si la ven las alumnas
class EditorPlanificacionSheet extends StatefulWidget {
  final PlanificacionRepository repository;
  final PlanificacionClase clase;

  const EditorPlanificacionSheet({super.key, required this.repository, required this.clase});

  @override
  State<EditorPlanificacionSheet> createState() => _EditorPlanificacionSheetState();
}

class _EditorPlanificacionSheetState extends State<EditorPlanificacionSheet> {
  static const maximoRecursos = 10;

  late final TextEditingController _tema;
  late final TextEditingController _descripcion;
  late bool _publicado;
  late final List<_RecursoEditable> _recursos;

  bool _guardando = false;
  bool _validar = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.clase;
    _tema = TextEditingController(text: c.tema ?? '');
    _descripcion = TextEditingController(text: c.descripcion ?? '');
    _publicado = c.publicado;
    _recursos = [
      for (final r in c.recursos) _RecursoEditable(titulo: r.titulo, url: r.url, tipo: TipoRecurso.desdeDb(r.tipo)),
    ];
  }

  @override
  void dispose() {
    _tema.dispose();
    _descripcion.dispose();
    for (final r in _recursos) {
      r.dispose();
    }
    super.dispose();
  }

  String? get _errorTema => _validar && _tema.text.trim().isEmpty ? 'Escribe el tema de la clase.' : null;

  String? _errorTitulo(_RecursoEditable r) =>
      _validar && r.titulo.text.trim().isEmpty ? 'Escribe el título del recurso.' : null;

  String? _errorUrl(_RecursoEditable r) => _validar ? validarUrlRecurso(r.url.text) : null;

  bool get _formularioValido =>
      _tema.text.trim().isNotEmpty &&
      _recursos.every((r) => r.titulo.text.trim().isNotEmpty && validarUrlRecurso(r.url.text) == null);

  void _agregarRecurso() => setState(() => _recursos.add(_RecursoEditable()));

  void _quitarRecurso(int i) {
    final quitado = _recursos[i];
    setState(() => _recursos.removeAt(i));
    // Los campos se desmontan en este cuadro; sus controladores se liberan después
    WidgetsBinding.instance.addPostFrameCallback((_) => quitado.dispose());
  }

  void _mover(int i, int destino) => setState(() => _recursos.insert(destino, _recursos.removeAt(i)));

  Future<void> _guardar() async {
    setState(() {
      _validar = true;
      _error = null;
    });
    if (!_formularioValido) return;
    setState(() => _guardando = true);
    final resultado = await widget.repository.guardar(
      claseId: widget.clase.claseId,
      tema: _tema.text,
      descripcion: _descripcion.text,
      publicado: _publicado,
      recursos: [
        for (final r in _recursos) RecursoPlanificado(titulo: r.titulo.text, tipo: r.tipo, url: r.url.text),
      ],
    );
    if (!mounted) return;
    if (resultado.ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _guardando = false;
      _error = resultado.error;
    });
  }

  Future<void> _quitarPlanificacion() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Quitar la planificación?'),
        content: Text('La clase ${widget.clase.numeroSesion} quedará sin tema ni recursos.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Quitar')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final resultado = await widget.repository.eliminar(widget.clase.claseId);
    if (!mounted) return;
    if (resultado.ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _guardando = false;
      _error = resultado.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.clase;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Planificación · Clase ${c.numeroSesion}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(formatearFechaClase(c.fecha), style: TextStyle(fontSize: 12, color: secundario)),
            const SizedBox(height: 14),
            TextField(
              key: const Key('planificacion_tema'),
              controller: _tema,
              maxLength: 200,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Tema de la clase',
                hintText: 'Ej.: Bucles for y while',
                border: const OutlineInputBorder(),
                errorText: _errorTema,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const Key('planificacion_descripcion'),
              controller: _descripcion,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Descripción de los contenidos (opcional)',
                hintText: 'Qué se verá, actividades, materiales...',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              key: const Key('planificacion_publicar'),
              contentPadding: EdgeInsets.zero,
              value: _publicado,
              onChanged: (v) => setState(() => _publicado = v),
              title: const Text('Visible para las alumnas', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                _publicado ? 'El tema aparece en su portal y en su cronograma.' : 'Borrador: solo lo ve el equipo.',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(
                  child: Text('Recursos (enlaces https)', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                Text('${_recursos.length}/$maximoRecursos', style: TextStyle(fontSize: 12, color: secundario)),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _recursos.length; i++) _buildRecurso(i, isDark),
            if (_recursos.length < maximoRecursos)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('planificacion_agregar_recurso'),
                  onPressed: _guardando ? null : _agregarRecurso,
                  icon: const Icon(Icons.add_link_rounded),
                  label: const Text('Agregar recurso'),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: NinasProColors.error700, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('planificacion_guardar'),
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_rounded),
              label: const Text('Guardar planificación'),
            ),
            if (c.tienePlanificacion) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _guardando ? null : _quitarPlanificacion,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Quitar planificación'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecurso(int i, bool isDark) {
    final r = _recursos[i];
    return Card(
      key: ValueKey(r),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: isDark ? NinasProColors.dark800 : NinasProColors.neutral50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: isDark ? NinasProColors.dark600 : NinasProColors.neutral300),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: Key('recurso_titulo_$i'),
                    controller: r.titulo,
                    maxLength: 120,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Título',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      errorText: _errorTitulo(r),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<TipoRecurso>(
                    key: Key('recurso_tipo_$i'),
                    initialValue: r.tipo,
                    isDense: true,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder(), isDense: true),
                    items: [
                      for (final t in TipoRecurso.values) DropdownMenuItem(value: t, child: Text(t.etiqueta, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (t) => setState(() => r.tipo = t ?? r.tipo),
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: Key('recurso_url_$i'),
                    controller: r.url,
                    keyboardType: TextInputType.url,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Enlace',
                      hintText: 'https://...',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      errorText: _errorUrl(r),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Subir',
                  onPressed: i == 0 ? null : () => _mover(i, i - 1),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Bajar',
                  onPressed: i == _recursos.length - 1 ? null : () => _mover(i, i + 1),
                  icon: const Icon(Icons.arrow_downward_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Quitar recurso',
                  onPressed: () => _quitarRecurso(i),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
