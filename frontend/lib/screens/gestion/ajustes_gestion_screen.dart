import 'package:flutter/material.dart';
import '../../models/sesion_usuario.dart';
import '../../repositories/clase_repository.dart';
import '../../repositories/voluntariado_repository.dart';
import '../ajustes/accesos_rol.dart';
import '../tutora/ajustes_tutora_screen.dart';

/// Ajustes del Equipo de Gestión: los mismos de la Tutora (perfil, apariencia y
/// cuenta), con la etiqueta de Gestión. Sus acciones (la clase de hoy, alumnas,
/// equipo de tutoras, y sede y reportes) están en el menú ☰ que llena
/// [GestionMobileScreen].
class AjustesGestionScreen extends StatelessWidget {
  final SesionUsuario sesion;
  final VoluntariadoRepository? voluntariado;
  final ClaseRepository? clase;
  final ValueNotifier<ThemeMode>? themeNotifier;
  final VoidCallback? onCerrarSesion;
  final RegistroAccesos? accesos;

  const AjustesGestionScreen({
    super.key,
    required this.sesion,
    this.voluntariado,
    this.clase,
    this.themeNotifier,
    this.onCerrarSesion,
    this.accesos,
  });

  @override
  Widget build(BuildContext context) {
    return AjustesTutoraScreen(
      sesion: sesion,
      voluntariado: voluntariado,
      clase: clase,
      themeNotifier: themeNotifier,
      onCerrarSesion: onCerrarSesion,
      rolEtiqueta: 'Gestión',
      rolEmoji: '📋',
      accesos: accesos,
    );
  }
}
