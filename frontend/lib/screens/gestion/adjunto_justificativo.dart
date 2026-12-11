import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../repositories/alumnas_repository.dart' show ArchivoAdjunto;
import '../../repositories/justificativos_repository.dart';
import '../../services/selector_archivos.dart';

/// Confirma un envío deliberado sin archivo. Cerrar o cancelar no guarda nada.
Future<bool> confirmarJustificativoSinRespaldo(
  BuildContext context, {
  required bool registroGestion,
}) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Continuar sin respaldo adjunto?'),
      content: Text(
        registroGestion
            ? 'No agregaste ningún archivo. El justificativo se registrará y aprobará solo con el texto.'
            : 'No agregaste ningún archivo. El justificativo se enviará a Gestión solo con el texto.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Volver al formulario'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(registroGestion ? 'Registrar sin respaldo' : 'Enviar sin respaldo'),
        ),
      ],
    ),
  );
  return confirmado == true;
}

/// Se reutiliza en el portal de la alumna y en el ingreso de Gestión.
class SelectorAdjuntoJustificativo extends StatefulWidget {
  final ArchivoAdjunto? adjunto;
  final bool ocupado;
  final ValueChanged<ArchivoAdjunto?> onCambiar;
  final ValueChanged<bool> onSeleccionando;

  /// Opcional: el portal bloquea un envío sin respaldo si se intentó
  /// seleccionar uno pero el selector no devolvió un archivo válido.
  final ValueChanged<bool>? onSeleccionFallida;

  const SelectorAdjuntoJustificativo({
    super.key,
    required this.adjunto,
    required this.ocupado,
    required this.onCambiar,
    required this.onSeleccionando,
    this.onSeleccionFallida,
  });

  @override
  State<SelectorAdjuntoJustificativo> createState() => _SelectorAdjuntoJustificativoState();
}

class _SelectorAdjuntoJustificativoState extends State<SelectorAdjuntoJustificativo> {
  String? _error;
  bool _seleccionando = false;

  void _informarFallo(String mensaje) {
    final conservaArchivo = widget.adjunto != null;
    setState(() {
      _error = conservaArchivo ? '$mensaje Se conserva el respaldo anterior.' : mensaje;
    });
    widget.onSeleccionFallida?.call(!conservaArchivo);
  }

  Future<void> _elegir() async {
    setState(() {
      _seleccionando = true;
      _error = null;
    });
    widget.onSeleccionando(true);
    try {
      final archivo = await elegirArchivo(ArchivoAdjunto.extensiones);
      if (!mounted) return;
      if (archivo == null) {
        debugPrint('[RF8] Selector: no devolvió un archivo.');
        _informarFallo('No se seleccionó ningún archivo. Intenta adjuntarlo nuevamente.');
        return;
      }
      final error = errorAdjuntoJustificativo(archivo);
      if (error != null) {
        debugPrint('[RF8] Selector: archivo no válido.');
        _informarFallo(error);
        return;
      }
      debugPrint('[RF8] Selector: archivo válido seleccionado.');
      widget.onCambiar(archivo);
      widget.onSeleccionFallida?.call(false);
    } catch (_) {
      if (mounted) {
        debugPrint('[RF8] Selector: no pudo abrir o leer el archivo.');
        _informarFallo('No se pudo abrir o leer el archivo.');
      }
    } finally {
      if (mounted) {
        setState(() => _seleccionando = false);
        widget.onSeleccionando(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deshabilitado = widget.ocupado || _seleccionando;
    final archivo = widget.adjunto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Respaldo opcional: PDF, JPG o PNG (máx. 5 MB).', style: TextStyle(fontSize: 12)),
        const Text('Incluye solo lo necesario; evita diagnósticos y otros datos sensibles.', style: TextStyle(fontSize: 12)),
        if (archivo != null) ...[
          const Text('Archivo seleccionado: se guardará al enviar.', style: TextStyle(fontSize: 12)),
          Row(
            children: [
              Expanded(child: Text(archivo.nombre, overflow: TextOverflow.ellipsis)),
              IconButton(
                tooltip: 'Quitar respaldo',
                onPressed: deshabilitado ? null : () {
                  setState(() => _error = null);
                  widget.onCambiar(null);
                  widget.onSeleccionFallida?.call(false);
                },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ],
        OutlinedButton.icon(
          onPressed: deshabilitado ? null : _elegir,
          icon: const Icon(Icons.attach_file),
          label: Text(archivo == null ? 'Adjuntar respaldo' : 'Cambiar respaldo'),
        ),
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (archivo == null && widget.onSeleccionFallida != null)
            TextButton(
              onPressed: deshabilitado ? null : () {
                setState(() => _error = null);
                widget.onSeleccionFallida?.call(false);
              },
              child: const Text('Continuar sin respaldo'),
            ),
        ],
      ],
    );
  }
}

/// No genera URL al renderizar la bandeja: solo cuando la usuaria la solicita.
class BotonAbrirAdjuntoJustificativo extends StatefulWidget {
  final JustificativosRepository repository;
  final String ruta;

  const BotonAbrirAdjuntoJustificativo({super.key, required this.repository, required this.ruta});

  @override
  State<BotonAbrirAdjuntoJustificativo> createState() => _BotonAbrirAdjuntoJustificativoState();
}

class _BotonAbrirAdjuntoJustificativoState extends State<BotonAbrirAdjuntoJustificativo> {
  bool _abriendo = false;

  Future<void> _abrir() async {
    setState(() => _abriendo = true);
    try {
      final resultado = await widget.repository.urlAdjunto(widget.ruta);
      if (!mounted) return;
      if (!resultado.ok || resultado.valor == null) {
        throw StateError(resultado.error ?? 'No pudimos abrir el respaldo.');
      }
      // La URL llega de una petición asíncrona. Una segunda pulsación
      // explícita permite abrir una pestaña sin que el navegador la bloquee.
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Respaldo adjunto'),
          content: const Text('El enlace es privado y temporal. Se abrirá en otra pestaña o aplicación.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final abierto = await launchUrl(Uri.parse(resultado.valor!), webOnlyWindowName: '_blank');
                  if (!abierto) throw StateError('No se pudo abrir.');
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (_) {
                  if (ctx.mounted && mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('No se pudo abrir el respaldo. Inténtalo nuevamente.')),
                    );
                  }
                }
              },
              child: const Text('Abrir respaldo'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pudimos abrir el respaldo. Revisa tus permisos o el bloqueo de ventanas.')),
        );
      }
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _abriendo ? null : _abrir,
    icon: const Icon(Icons.attach_file),
    label: Text(_abriendo ? 'Abriendo…' : 'Ver respaldo adjunto'),
  );
}
