import 'package:flutter/material.dart';
import '../config/ninaspro_colors.dart';
import '../models/hub_models.dart';

/// Fecha larga de una clase, p. ej. «Sábado 25 de Abril».
String formatearFechaClase(DateTime fecha) {
  const dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
  const meses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];
  return '${dias[fecha.weekday - 1]} ${fecha.day} de ${meses[fecha.month - 1]}';
}

/// Planificación de la clase de hoy: número, fecha, tema y materiales.
/// Se muestra dentro del banner de bienvenida de Alumna, Tutora y Gestión.
/// Una clase suspendida lleva la etiqueta «Suspendida», el tema tachado y el motivo.
class NinasProPlanificacionHoy extends StatelessWidget {
  final SesionClase sesion;

  /// La clase es hoy («Hoy toca»); si no, es la próxima («Tema»)
  final bool esHoy;

  const NinasProPlanificacionHoy({super.key, required this.sesion, this.esHoy = true});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (isDark ? NinasProColors.dark900 : NinasProColors.white).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Clase ${sesion.numeroSesion} · ${formatearFechaClase(sesion.fecha)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: NinasProColors.brandPink,
                  ),
                ),
              ),
              if (sesion.suspendida)
                Container(
                  key: const Key('planificacion_hoy_suspendida'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? NinasProColors.error900 : NinasProColors.error100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Suspendida',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isDark ? NinasProColors.error300 : NinasProColors.error700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${esHoy ? 'Hoy toca' : 'Tema'}: ${sesion.tema}',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              decoration: sesion.suspendida ? TextDecoration.lineThrough : null,
            ),
          ),
          if (sesion.suspendida && (sesion.motivoSuspension?.trim().isNotEmpty ?? false)) ...[
            const SizedBox(height: 4),
            Text(
              'Motivo: ${sesion.motivoSuspension!.trim()}',
              style: TextStyle(fontSize: 12, color: isDark ? NinasProColors.neutral300 : NinasProColors.neutral700),
            ),
          ],
          if (sesion.recursos.isNotEmpty && !sesion.suspendida) ...[
            const SizedBox(height: 6),
            for (final recurso in sesion.recursos)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 14,
                      color: isDark ? NinasProColors.neutral300 : NinasProColors.neutral500,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        recurso.titulo,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? NinasProColors.neutral300 : NinasProColors.neutral700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
