import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/screens/ajustes/accesos_rol.dart';

/// Ayudas para las pruebas que abren las pantallas de Gestión y Tutora sin el
/// [HubShellScreen] (que es quien dibuja el menú ☰): las acciones se toman del
/// mismo [RegistroAccesos] que llena la pantalla y que el menú dibuja.

/// Los títulos de todas las acciones del menú ☰, en orden
List<String> accionesDelMenu(RegistroAccesos menu) => [
  for (final seccion in menu.secciones)
    for (final acceso in seccion.accesos) acceso.titulo,
];

/// Abre una acción como lo hace el menú ☰ al tocarla y espera su vista
Future<void> abrirDelMenu(WidgetTester tester, RegistroAccesos menu, String titulo) async {
  final acceso = menu.secciones
      .expand((s) => s.accesos)
      .where((a) => a.titulo == titulo)
      .firstOrNull;
  if (acceso == null) throw TestFailure('El menú ☰ no tiene la acción "$titulo"');
  final abrir = acceso.abrir;
  if (abrir == null) throw TestFailure('La acción "$titulo" está sin conexión');
  // La vista se abre encima; su Future termina al volver, así que no se espera
  final abierta = abrir();
  if (abierta is Future<void>) abierta.ignore();
  await tester.pumpAndSettle();
}
