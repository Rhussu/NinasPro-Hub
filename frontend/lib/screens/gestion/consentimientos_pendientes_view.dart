import 'package:flutter/material.dart';

import '../../config/ninaspro_colors.dart';
import '../../repositories/alertas_repository.dart';
import '../../repositories/justificativos_repository.dart' show fechaCorta;

/// Pendientes de consentimiento del Equipo de Gestión (RF-4 E1, migración 26).
///
/// Alumnas preinscritas que llevan 2 o más sesiones sin la autorización de
/// tratamiento de datos de su apoderado. Mientras no la tengan no entran al
/// pase de lista (RB-1). Gestión contacta a la apoderada; la autorización la
/// registra la Directiva en la ficha de la alumna (US-10).

/// Aviso fijo: quién registra la autorización
class NotaConsentimientosPendientes extends StatelessWidget {
  const NotaConsentimientosPendientes({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: NinasProColors.warning100, borderRadius: BorderRadius.circular(12)),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: NinasProColors.warning900),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sin la autorización de datos estas alumnas no entran al pase de lista. Contacta a su apoderada '
              'para que firme; la Directiva registra la autorización en la ficha.',
              style: TextStyle(fontSize: 12, color: NinasProColors.warning900),
            ),
          ),
        ],
      ),
    );
  }
}

/// Una alumna pendiente, con el contacto de su apoderada
class TarjetaConsentimientoPendiente extends StatelessWidget {
  final ConsentimientoPendiente pendiente;

  const TarjetaConsentimientoPendiente({super.key, required this.pendiente});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secundario = isDark ? NinasProColors.neutral300 : NinasProColors.neutral500;
    final p = pendiente;
    final contacto = [p.apoderadoNombre, p.apoderadoTelefono, p.apoderadoCorreo].whereType<String>().join(' · ');
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isDark ? NinasProColors.dark800 : NinasProColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.noOtorgada ? NinasProColors.error700 : NinasProColors.warning700, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.alumnaNombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              '${p.cursoCodigo} · ${p.cursoNombre} · ${p.sedeNombre}',
              style: TextStyle(fontSize: 11.5, color: secundario),
            ),
            const SizedBox(height: 6),
            Text(
              p.resumen,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.noOtorgada ? NinasProColors.error700 : NinasProColors.warning900,
              ),
            ),
            Text('Preinscrita el ${fechaCorta(p.fechaInscripcion)}', style: TextStyle(fontSize: 11.5, color: secundario)),
            if (contacto.isNotEmpty) ...[
              const SizedBox(height: 6),
              SelectableText('Apoderada/o: $contacto', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Todas las pendientes de la sede, en una pantalla propia
class ConsentimientosPendientesView extends StatefulWidget {
  final AlertasRepository repository;

  const ConsentimientosPendientesView({super.key, required this.repository});

  @override
  State<ConsentimientosPendientesView> createState() => _ConsentimientosPendientesViewState();
}

class _ConsentimientosPendientesViewState extends State<ConsentimientosPendientesView> {
  late Future<List<ConsentimientoPendiente>> _pendientes = widget.repository.consentimientosPendientes();

  Future<void> _recargar() async {
    final nuevos = widget.repository.consentimientosPendientes();
    setState(() => _pendientes = nuevos);
    await nuevos.catchError((_) => <ConsentimientoPendiente>[]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ConsentimientoPendiente>>(
      future: _pendientes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No pudimos cargar los pendientes. Revisa tu conexión.', textAlign: TextAlign.center),
            ),
          );
        }
        final pendientes = snapshot.data ?? const <ConsentimientoPendiente>[];
        return RefreshIndicator(
          onRefresh: _recargar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (pendientes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text(
                    'Todas las alumnas de tu sede tienen la autorización de datos al día.',
                    textAlign: TextAlign.center,
                  ),
                )
              else ...[
                const NotaConsentimientosPendientes(),
                const SizedBox(height: 12),
                for (final p in pendientes) ...[
                  TarjetaConsentimientoPendiente(pendiente: p),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}
