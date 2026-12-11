import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../config/ninaspro_theme.dart';
import '../../repositories/justificativos_repository.dart';
import '../../repositories/alumnas_repository.dart' show ArchivoAdjunto;
import '../gestion/adjunto_justificativo.dart';
import '../gestion/justificativos_gestion.dart'
    show AvisoPrivacidadJustificativo, EtiquetaEstadoJustificativo, SelectorMotivoJustificativo;

/// La alumna justifica una inasistencia desde su portal (US-35): elige la
/// clase, el motivo tipificado, explica y puede adjuntar un respaldo. Queda pendiente para el Equipo de Gestión de su sede.
/// Devuelve true si se envió.
Future<bool> mostrarModalJustificarFalta(BuildContext context, JustificativosRepository repository) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final messenger = ScaffoldMessenger.of(context);

  List<ClaseJustificable> clases;
  try {
    clases = (await repository.clasesParaJustificar()).where((c) => c.disponible).toList();
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        backgroundColor: NinasProColors.error700,
        content: Text('No pudimos cargar tus clases. Revisa tu conexión.'),
      ),
    );
    return false;
  }
  if (!context.mounted) return false;
  if (clases.isEmpty) {
    messenger.showSnackBar(const SnackBar(content: Text('No tienes clases por justificar.')));
    return false;
  }

  // Por defecto, la próxima clase (o la última si el curso ya terminó)
  final hoy = DateUtils.dateOnly(DateTime.now());
  var clase = clases.where((c) => !c.fecha.isBefore(hoy)).firstOrNull ?? clases.last;
  MotivoJustificativo? motivo;
  final detalleCtrl = TextEditingController();
  String? error;
  var enviando = false;
  var seleccionando = false;
  var seleccionFallida = false;
  ArchivoAdjunto? adjunto;

  final enviado = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? NinasProColors.dark800 : NinasProColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModal) {
        Future<void> enviar() async {
          if (enviando || seleccionando || seleccionFallida) return;
          if (motivo == null) return setModal(() => error = 'Elige el motivo de tu inasistencia.');
          if (detalleCtrl.text.trim().isEmpty) {
            return setModal(() => error = 'Cuéntanos brevemente qué pasó.');
          }
          setModal(() {
            enviando = true;
            error = null;
          });
          if (adjunto == null) {
            final confirmado = await confirmarJustificativoSinRespaldo(ctx, registroGestion: false);
            if (!ctx.mounted) return;
            if (!confirmado) {
              setModal(() => enviando = false);
              return;
            }
          }
          debugPrint('[RF8] Envío alumna con respaldo: ${adjunto != null}.');
          final r = await repository.enviar(
            clase: clase, motivo: motivo!, explicacion: detalleCtrl.text, adjunto: adjunto,
          );
          if (!ctx.mounted) return;
          if (!r.ok) {
            return setModal(() {
              enviando = false;
              error = r.error;
            });
          }
          Navigator.pop(ctx, true);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? NinasProColors.dark600 : NinasProColors.neutral300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Justificar Inasistencia', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'Elige la clase a la que faltarás o faltaste. El Equipo de Gestión de tu sede revisará tu solicitud.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? NinasProColors.neutral300 : NinasProColors.neutral500,
                  ),
                ),
                const SizedBox(height: 18),
                const Text('¿A qué clase?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: clase.claseId,
                      dropdownColor: isDark ? NinasProColors.dark800 : NinasProColors.white,
                      items: [
                        for (final c in clases)
                          DropdownMenuItem(
                            value: c.claseId,
                            child: Text(
                              c.etiqueta,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: enviando || seleccionando ? null : (v) {
                        if (v == null || v == clase.claseId) return;
                        setModal(() {
                          final habiaAdjunto = adjunto != null;
                          clase = clases.firstWhere((c) => c.claseId == v);
                          adjunto = null;
                          seleccionFallida = false;
                          error = habiaAdjunto
                              ? 'Cambiaste de clase; vuelve a seleccionar el respaldo si corresponde.'
                              : null;
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Motivo:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SelectorMotivoJustificativo(motivo: motivo, onCambiar: (m) => setModal(() => motivo = m)),
                const SizedBox(height: 16),
                const Text('Cuéntanos qué pasó:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                const AvisoPrivacidadJustificativo(),
                const SizedBox(height: 8),
                TextField(
                  controller: detalleCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(hintText: 'Explica brevemente la razón de tu ausencia...'),
                ),
                SelectorAdjuntoJustificativo(
                  key: ValueKey(clase.claseId),
                  adjunto: adjunto,
                  ocupado: enviando,
                  onCambiar: (a) => setModal(() {
                    adjunto = a;
                    seleccionFallida = false;
                    error = null;
                  }),
                  onSeleccionando: (v) => setModal(() => seleccionando = v),
                  onSeleccionFallida: (v) => setModal(() => seleccionFallida = v),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    error!,
                    style: const TextStyle(color: NinasProColors.error700, fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    style: NinasProTheme.brandButton,
                    onPressed: enviando || seleccionando || seleccionFallida ? null : enviar,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Enviar Justificativo'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  if (enviado == true) {
    messenger.showSnackBar(
      const SnackBar(
        backgroundColor: NinasProColors.success700,
        content: Text('✅ Justificativo enviado al Equipo de Gestión de tu sede.'),
      ),
    );
    return true;
  }
  return false;
}

/// Los justificativos de la alumna con su estado y la observación de Gestión (US-17 escenario 2, US-37 escenario 3)
class MisJustificativosCard extends StatefulWidget {
  final JustificativosRepository repository;

  const MisJustificativosCard({super.key, required this.repository});

  @override
  State<MisJustificativosCard> createState() => _MisJustificativosCardState();
}

class _MisJustificativosCardState extends State<MisJustificativosCard> {
  List<JustificativoDetalle>? _lista;
  bool _error = false;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    if (!_cargando || _error) {
      setState(() {
        _cargando = true;
        _error = false;
      });
    }
    try {
      final lista = await widget.repository.justificativos();
      if (!mounted) return;
      setState(() => _lista = lista);
    } catch (_) {
      if (!mounted) return;
      debugPrint('[RF8] No se pudo consultar justificativos_detalle.');
      setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lista = _lista;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;

    return Card(
      elevation: 0,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: isDark ? NinasProColors.dark700 : NinasProColors.neutral100),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Mis Justificativos', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'Actualizar justificativos',
                  onPressed: _cargando ? null : _cargar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_cargando)
              const LinearProgressIndicator()
            else if (_error)
              Text('No pudimos cargar tus justificativos. Presiona actualizar para reintentar.', style: TextStyle(fontSize: 12, color: secundario))
            else if (lista == null)
              const LinearProgressIndicator()
            else if (lista.isEmpty)
              Text(
                'Aún no has enviado justificativos. Si vas a faltar, toca "Justificar Falta".',
                style: TextStyle(fontSize: 12, color: secundario),
              )
            else
              for (final j in lista)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? NinasProColors.dark700 : NinasProColors.neutral50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? NinasProColors.dark600 : NinasProColors.neutral100,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${j.claseEtiqueta} · ${j.motivo.label}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          EtiquetaEstadoJustificativo(estado: j.estado),
                        ],
                      ),
                      const Divider(height: 24),
                      const Text(
                        'Mensaje de justificación',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        j.explicacion?.trim().isNotEmpty == true
                            ? j.explicacion!
                            : 'No hay un mensaje de justificación disponible.',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (j.archivoAdjunto != null)
                        BotonAbrirAdjuntoJustificativo(repository: widget.repository, ruta: j.archivoAdjunto!)
                      else
                        Text(
                          j.tieneAdjunto ? 'Respaldo no disponible. Actualiza para reintentar.' : 'Sin respaldo adjunto.',
                          style: TextStyle(fontSize: 12, color: secundario),
                        ),
                      if (j.observacion != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Equipo de Gestión: ${j.observacion}',
                            style: TextStyle(fontSize: 12, color: secundario),
                          ),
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
