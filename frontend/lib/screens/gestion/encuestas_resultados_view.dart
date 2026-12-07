import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../models/hub_models.dart' show Curso;
import '../../repositories/encuestas_repository.dart';
import '../../repositories/justificativos_repository.dart' show fechaCorta;

/// Resultados de la encuesta mensual para el Equipo de Gestión de la sede (RF-21):
/// participación, promedio y distribución de cada pregunta, y los comentarios
/// sin nombre ni RUT. Se elige el curso y el mes.
class EncuestasResultadosView extends StatefulWidget {
  final EncuestasRepository repository;

  /// Cursos de la sede; si hay más de uno se elige arriba
  final List<Curso> cursos;
  final String? cursoInicialId;

  const EncuestasResultadosView({super.key, required this.repository, required this.cursos, this.cursoInicialId});

  @override
  State<EncuestasResultadosView> createState() => _EncuestasResultadosViewState();
}

class _EncuestasResultadosViewState extends State<EncuestasResultadosView> {
  String? _cursoId;
  List<PeriodoEncuesta> _periodos = const [];
  String? _encuestaId;
  ResultadosEncuesta? _resultados;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cursoId = widget.cursos.where((c) => c.id == widget.cursoInicialId).firstOrNull?.id ?? widget.cursos.firstOrNull?.id;
    _cargarPeriodos();
  }

  Future<void> _cargarPeriodos() async {
    final id = _cursoId;
    if (id == null) {
      setState(() => _cargando = false);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
      _resultados = null;
    });
    try {
      final periodos = await widget.repository.periodos(id);
      if (!mounted) return;
      setState(() {
        _periodos = periodos;
        _encuestaId = periodos.firstOrNull?.encuestaId;
      });
      await _cargarResultados();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No pudimos cargar las encuestas. Revisa la conexión e inténtalo nuevamente.';
        _cargando = false;
      });
    }
  }

  Future<void> _cargarResultados() async {
    final id = _encuestaId;
    if (id == null) {
      setState(() => _cargando = false);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    final r = await widget.repository.resultados(id);
    if (!mounted) return;
    setState(() {
      _resultados = r.valor;
      _error = r.error;
      _cargando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cursos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('La sede no tiene cursos con encuestas.', textAlign: TextAlign.center),
        ),
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resultados = _resultados;

    return RefreshIndicator(
      onRefresh: _cargarPeriodos,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.cursos.length > 1) ...[
            DropdownButtonFormField<String>(
              key: const Key('encuestas_curso'),
              initialValue: _cursoId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Curso', border: OutlineInputBorder()),
              items: [
                for (final c in widget.cursos)
                  DropdownMenuItem(value: c.id, child: Text('${c.nombre} · ${c.sedeNombre}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) {
                if (id == null || id == _cursoId) return;
                setState(() => _cursoId = id);
                _cargarPeriodos();
              },
            ),
            const SizedBox(height: 12),
          ],
          if (_periodos.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('encuestas_periodo_$_cursoId'),
              initialValue: _encuestaId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Mes', border: OutlineInputBorder()),
              items: [
                for (final p in _periodos)
                  DropdownMenuItem(
                    value: p.encuestaId,
                    child: Text(
                      '${mesAnioDePeriodo(p.periodo)} · ${p.respuestas} de ${p.inscritas}'
                      '${p.abiertaAhora ? ' · abierta' : ''}',
                    ),
                  ),
              ],
              onChanged: (id) {
                if (id == null || id == _encuestaId) return;
                setState(() => _encuestaId = id);
                _cargarResultados();
              },
            ),
            const SizedBox(height: 12),
          ],
          if (_cargando)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Column(
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _cargarPeriodos,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reintentar'),
                ),
              ],
            )
          else if (_periodos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Este curso aún no tiene encuestas. Cada mes se abre una el día 25 y queda abierta 14 días.',
                textAlign: TextAlign.center,
              ),
            )
          else if (resultados != null) ...[
            _buildResumen(resultados, isDark),
            const SizedBox(height: 12),
            for (final p in resultados.preguntas) ...[
              _TarjetaResultado(pregunta: p),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildResumen(ResultadosEncuesta r, bool isDark) {
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? NinasProColors.dark800 : NinasProColors.primary100,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.respuestas} de ${r.inscritas} alumnas respondieron',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (r.participacion != null) '${r.participacion!.toStringAsFixed(0)}% de participación',
                  r.abiertaAhora
                      ? 'Abierta hasta el ${fechaCorta(r.cierraEl.subtract(const Duration(days: 1)))}'
                      : 'Cerrada el ${fechaCorta(r.cierraEl)}',
                ].join(' · '),
                style: TextStyle(fontSize: 12.5, color: secundario),
              ),
              const SizedBox(height: 4),
              Text(
                'Los comentarios se muestran sin nombre, RUT ni fecha.',
                style: TextStyle(fontSize: 12, color: secundario),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Resultado de una pregunta: promedio, distribución en barras con su cantidad y comentarios
class _TarjetaResultado extends StatelessWidget {
  final ResultadoPregunta pregunta;

  const _TarjetaResultado({required this.pregunta});

  /// En la escala del ritmo lo ideal es el centro («Adecuado»): el promedio no dice si está bien
  bool get _centroIdeal => pregunta.etiquetas.length == 5 && pregunta.etiquetas[2] == 'Adecuado';

  @override
  Widget build(BuildContext context) {
    final p = pregunta;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral700;
    final total = p.totalEscala;
    final maximo = p.distribucion.fold(0, (m, n) => n > m ? n : m);

    String resumen() {
      if (total == 0) return 'Sin respuestas en la escala';
      if (_centroIdeal) {
        final ideal = p.distribucion[2];
        return '${(ideal * 100 / total).toStringAsFixed(0)}% lo sintió adecuado (lo ideal es 3)';
      }
      return 'Promedio ${p.promedio?.toStringAsFixed(1) ?? '—'} de 5';
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isDark ? NinasProColors.dark600 : NinasProColors.neutral300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${p.orden}. ${p.enunciado}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            if (p.esEscala) ...[
              const SizedBox(height: 4),
              Text(resumen(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: secundario)),
              const SizedBox(height: 10),
              for (var v = 1; v <= 5; v++)
                _BarraDistribucion(
                  etiqueta: p.etiquetas.length == 5 ? '$v · ${p.etiquetas[v - 1]}' : '$v',
                  cantidad: p.distribucion[v - 1],
                  maximo: maximo,
                  ideal: _centroIdeal && v == 3,
                ),
              if (p.permiteNoAplica)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'No aplica (no necesitó ayuda): ${p.noAplica}',
                    style: TextStyle(fontSize: 12, color: secundario),
                  ),
                ),
            ],
            const SizedBox(height: 6),
            if (p.comentarios.isEmpty)
              Text(
                p.esEscala ? 'Sin comentarios.' : 'Sin respuestas.',
                style: TextStyle(fontSize: 12, color: secundario),
              )
            else
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: Text(
                    p.esEscala ? 'Comentarios (${p.comentarios.length})' : 'Respuestas (${p.comentarios.length})',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  children: [
                    for (final c in p.comentarios)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? NinasProColors.dark700 : NinasProColors.neutral50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('“$c”', style: const TextStyle(fontSize: 13, height: 1.35)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fila de la distribución: etiqueta, barra proporcional a la mayor y la cantidad escrita
class _BarraDistribucion extends StatelessWidget {
  final String etiqueta;
  final int cantidad;
  final int maximo;

  /// Valor ideal de la escala: se marca con texto, no solo con el color
  final bool ideal;

  const _BarraDistribucion({required this.etiqueta, required this.cantidad, required this.maximo, this.ideal = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? NinasProColors.primary300 : NinasProColors.primary700;
    final pista = isDark ? NinasProColors.dark700 : NinasProColors.neutral100;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Text(
              ideal ? '$etiqueta ★' : etiqueta,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: ideal ? FontWeight.w800 : FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 12,
              decoration: BoxDecoration(color: pista, borderRadius: BorderRadius.circular(4)),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: maximo == 0 ? 0 : cantidad / maximo,
                child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 24, child: Text('$cantidad', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }
}
