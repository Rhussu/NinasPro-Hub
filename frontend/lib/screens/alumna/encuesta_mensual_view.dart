import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../repositories/encuestas_repository.dart';
import '../../repositories/justificativos_repository.dart' show fechaCorta;
import '../tutora/inicio_tutora_widgets.dart' show abrirPantallaSecundaria;

/// Abre la encuesta del mes; completa con true si la alumna la envió
Future<bool> abrirEncuestaMensual(
  BuildContext context,
  EncuestasRepository repository,
  EncuestaMensual encuesta,
) async {
  var enviada = false;
  await abrirPantallaSecundaria(
    context,
    'Encuesta de ${mesDePeriodo(encuesta.periodo)}',
    Builder(
      builder: (ctx) => EncuestaMensualView(
        repository: repository,
        encuesta: encuesta,
        onEnviada: () {
          enviada = true;
          Navigator.of(ctx).pop();
        },
      ),
    ),
  );
  return enviada;
}

/// Emojis de la escala de la pregunta de bienestar (la primera de la plantilla)
const _emojisBienestar = ['😞', '🙁', '😐', '🙂', '😄'];

/// Encuesta mensual de satisfacción de la alumna (RF-21): una escala del 1 al 5
/// con su etiqueta en cada pregunta, comentarios opcionales cuyo texto guía
/// desaparece al escribir, y dos preguntas abiertas al final.
/// Al enviar con preguntas sin responder, sube a la primera. Las respuestas no se
/// guardan a medias: salir con algo respondido pide confirmación.
class EncuestaMensualView extends StatefulWidget {
  final EncuestasRepository repository;
  final EncuestaMensual encuesta;

  /// Se llama cuando la encuesta quedó enviada
  final VoidCallback? onEnviada;

  const EncuestaMensualView({super.key, required this.repository, required this.encuesta, this.onEnviada});

  @override
  State<EncuestaMensualView> createState() => _EncuestaMensualViewState();
}

/// Valor elegido en una pregunta de escala: 1..5, o «no aplica»
sealed class _Eleccion {
  const _Eleccion();
}

class _Valor extends _Eleccion {
  final int valor;
  const _Valor(this.valor);
}

class _NoAplica extends _Eleccion {
  const _NoAplica();
}

class _EncuestaMensualViewState extends State<EncuestaMensualView> {
  static const _maxComentario = 500;

  final _elecciones = <String, _Eleccion>{};
  late final Map<String, TextEditingController> _comentarios = {
    for (final p in widget.encuesta.preguntas) p.id: TextEditingController(),
  };

  /// Para subir a una pregunta
  late final Map<String, GlobalKey> _claves = {for (final p in widget.encuesta.preguntas) p.id: GlobalKey()};

  /// Preguntas obligatorias sin responder, marcadas al intentar enviar
  final _faltantes = <String>{};
  bool _enviando = false;
  bool _enviada = false;
  String? _error;

  /// Algo respondido o escrito que se perdería al salir
  bool get _hayAvance => _elecciones.isNotEmpty || _comentarios.values.any((c) => c.text.trim().isNotEmpty);

  /// Aviso de abajo según lo que falta; null si ya no falta nada
  String? _mensajeFaltantes() {
    if (_faltantes.isEmpty) return null;
    final primera = widget.encuesta.preguntas.firstWhere((p) => _faltantes.contains(p.id));
    return _faltantes.length == 1
        ? 'Te falta responder la pregunta ${primera.orden}.'
        : 'Te faltan ${_faltantes.length} preguntas; la primera es la ${primera.orden}.';
  }

  void _elegir(PreguntaEncuesta p, _Eleccion eleccion) => setState(() {
    _elecciones[p.id] = eleccion;
    final faltaba = _faltantes.remove(p.id);
    // El aviso de abajo se actualiza al responder lo que faltaba, y se va al completar
    if (faltaba) _error = _mensajeFaltantes();
  });

  void _subirA(String preguntaId) {
    final contexto = _claves[preguntaId]?.currentContext;
    if (contexto == null) return;
    Scrollable.ensureVisible(
      contexto,
      alignment: 0.05,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  /// Salir sin enviar: «No» se queda respondiendo; «Sí» sale y no se guarda nada
  Future<void> _confirmarSalida() async {
    final salir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Salir sin enviar la encuesta?'),
        content: Text(
          'Tus respuestas no se guardan hasta que la envíes. Si sales, tendrás que responderla '
          'de nuevo (puedes hacerlo hasta el ${fechaCorta(widget.encuesta.ultimoDia)}).',
        ),
        actions: [
          TextButton(
            key: const Key('encuesta_seguir'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('No, seguir respondiendo'),
          ),
          FilledButton(
            key: const Key('encuesta_salir'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sí, salir'),
          ),
        ],
      ),
    );
    if (salir == true && mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    for (final c in _comentarios.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    final faltantes = {
      for (final p in widget.encuesta.preguntas)
        if (p.esEscala && p.esObligatoria && !_elecciones.containsKey(p.id)) p.id,
    };
    setState(() {
      _faltantes
        ..clear()
        ..addAll(faltantes);
      _error = null;
    });
    if (faltantes.isNotEmpty) {
      final primera = widget.encuesta.preguntas.firstWhere((p) => faltantes.contains(p.id));
      setState(() => _error = _mensajeFaltantes());
      _subirA(primera.id);
      return;
    }

    setState(() => _enviando = true);
    final r = await widget.repository.responder(widget.encuesta.id, [
      for (final p in widget.encuesta.preguntas)
        RespuestaEncuesta(
          preguntaId: p.id,
          valorEscala: switch (_elecciones[p.id]) {
            _Valor(:final valor) => valor,
            _ => null,
          },
          valorTexto: _comentarios[p.id]!.text,
        ),
    ]);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _error = r.error;
    });
    if (r.ok) {
      _enviada = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: NinasProColors.success700,
          content: Text('¡Gracias por responder la encuesta! 💜'),
        ),
      );
      widget.onEnviada?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.encuesta;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (e.respondida) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Ya respondiste la encuesta de este mes. ¡Gracias!', textAlign: TextAlign.center),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_enviada || !_hayAvance) {
          Navigator.of(context).pop();
        } else {
          _confirmarSalida();
        }
      },
      // Columna (no lista perezosa): así se puede subir a cualquier pregunta
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? NinasProColors.primary900 : NinasProColors.primary100,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.titulo,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: isDark ? NinasProColors.white : NinasProColors.primary900,
                    ),
                  ),
                  if (e.descripcion != null) ...[
                    const SizedBox(height: 8),
                    Text(e.descripcion!, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Es voluntaria · puedes responderla hasta el ${fechaCorta(e.ultimoDia)}.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark ? NinasProColors.primary300 : NinasProColors.primary700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final p in e.preguntas) ...[_buildPregunta(p, isDark), const SizedBox(height: 14)],
            if (_error != null) ...[
              Text(
                _error!,
                key: const Key('encuesta_error'),
                style: const TextStyle(color: NinasProColors.error700, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              key: const Key('encuesta_enviar'),
              onPressed: _enviando ? null : _enviar,
              icon: _enviando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_rounded),
              label: const Text('Enviar encuesta'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPregunta(PreguntaEncuesta p, bool isDark) {
    final falta = _faltantes.contains(p.id);
    final eleccion = _elecciones[p.id];

    return Card(
      key: _claves[p.id],
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: falta ? NinasProColors.error700 : (isDark ? NinasProColors.dark600 : NinasProColors.neutral300),
          width: falta ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${p.orden}. ${p.enunciado}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
            if (!p.esEscala)
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text('Opcional', style: TextStyle(fontSize: 11.5, color: NinasProColors.neutral500)),
              ),
            const SizedBox(height: 10),
            if (p.esEscala) ...[
              for (var v = 1; v <= 5; v++)
                _Opcion(
                  key: Key('encuesta_p${p.orden}_$v'),
                  texto: [
                    p.orden == 1 ? _emojisBienestar[v - 1] : '$v',
                    if (p.etiquetas.length == 5) p.etiquetas[v - 1],
                  ].join('  '),
                  seleccionada: eleccion is _Valor && eleccion.valor == v,
                  onTap: () => _elegir(p, _Valor(v)),
                ),
              if (p.permiteNoAplica)
                _Opcion(
                  key: Key('encuesta_p${p.orden}_na'),
                  texto: 'No necesité ayuda (no aplica)',
                  seleccionada: eleccion is _NoAplica,
                  onTap: () => _elegir(p, const _NoAplica()),
                ),
              if (falta)
                const Padding(
                  padding: EdgeInsets.only(top: 2, bottom: 6),
                  child: Text('Elige una opción.', style: TextStyle(fontSize: 12, color: NinasProColors.error700)),
                ),
              const SizedBox(height: 6),
            ],
            // El texto guía es el hint: se ve tenue, se va al escribir y vuelve si se borra
            TextField(
              key: Key('encuesta_comentario_${p.orden}'),
              controller: _comentarios[p.id],
              maxLength: _maxComentario,
              minLines: p.esEscala ? 1 : 3,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: p.esEscala ? 'Comentario (opcional)' : null,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: p.textoAyuda,
                hintMaxLines: 3,
                hintStyle: TextStyle(
                  color: (isDark ? NinasProColors.neutral300 : NinasProColors.neutral500).withValues(alpha: 0.7),
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opción de la escala: tarjeta que se marca al tocarla
class _Opcion extends StatelessWidget {
  final String texto;
  final bool seleccionada;
  final VoidCallback onTap;

  const _Opcion({super.key, required this.texto, required this.seleccionada, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borde = seleccionada
        ? (isDark ? NinasProColors.primary300 : NinasProColors.primary700)
        : (isDark ? NinasProColors.dark600 : NinasProColors.neutral300);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: seleccionada,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: seleccionada ? (isDark ? NinasProColors.primary900 : NinasProColors.primary100) : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borde, width: seleccionada ? 1.5 : 1),
            ),
            child: Row(
              children: [
                Icon(
                  seleccionada ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 20,
                  color: borde,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    texto,
                    style: TextStyle(fontSize: 14, fontWeight: seleccionada ? FontWeight.w700 : FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
