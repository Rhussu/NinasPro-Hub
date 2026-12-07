import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/models/hub_models.dart';
import 'package:ninas_pro_hub/screens/alumna/portal_alumna_screen.dart';
import 'package:ninas_pro_hub/screens/tutora/inicio_tutora_widgets.dart';
import 'package:ninas_pro_hub/widgets/ninaspro_planificacion_hoy.dart';

import 'fakes/fake_portal_repository.dart';

/// Banner de inicio de Tutora y Gestión con la próxima clase, y clases suspendidas
/// destacadas en el cronograma del portal de la alumna.
void main() {
  SesionClase sesion(int n, DateTime fecha, {bool suspendida = false}) => SesionClase(
    id: 'clase-$n',
    cursoId: 'curso',
    numeroSesion: n,
    fecha: fecha,
    tema: 'Tema $n',
    estado: suspendida ? 'suspendida' : (n < 7 ? 'realizada' : 'programada'),
    motivoSuspension: suspendida ? 'Feriado' : null,
  );

  // Sábados del curso: la 7 fue el 5/12, la 8 es el 12/12 y la 9 el 19/12
  final sesiones = [
    sesion(9, DateTime(2026, 12, 19)),
    sesion(7, DateTime(2026, 12, 5)),
    sesion(8, DateTime(2026, 12, 12), suspendida: true),
  ];

  group('claseDelBanner', () {
    test('el día de la clase anuncia esa clase', () {
      expect(claseDelBanner(sesiones, DateTime(2026, 12, 5, 18))?.numeroSesion, 7);
    });

    test('desde el día siguiente anuncia la próxima, aunque esté suspendida', () {
      expect(claseDelBanner(sesiones, DateTime(2026, 12, 6))?.numeroSesion, 8);
      expect(claseDelBanner(sesiones, DateTime(2026, 12, 7))?.numeroSesion, 8);
      expect(claseDelBanner(sesiones, DateTime(2026, 12, 13))?.numeroSesion, 9);
    });

    test('con el curso terminado anuncia la última; sin clases, nada', () {
      expect(claseDelBanner(sesiones, DateTime(2027, 1, 10))?.numeroSesion, 9);
      expect(claseDelBanner(const [], DateTime(2026, 12, 7)), isNull);
    });
  });

  Future<void> mostrar(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(theme: NinasProTheme.light, home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  group('Banner de inicio', () {
    testWidgets('la próxima clase suspendida lleva la etiqueta, el tema tachado y el motivo', (tester) async {
      await mostrar(
        tester,
        BannerBienvenidaTutora(nombre: 'Daniela', sesion: sesiones[2], hoy: DateTime(2026, 12, 7)),
      );

      expect(find.byKey(const Key('planificacion_hoy_suspendida')), findsOneWidget);
      expect(find.text('Suspendida'), findsOneWidget);
      final tema = tester.widget<Text>(find.text('Tema: Tema 8'));
      expect(tema.style?.decoration, TextDecoration.lineThrough);
      expect(find.text('Motivo: Feriado'), findsOneWidget);
    });

    testWidgets('dice «Hoy toca» solo el día de la clase', (tester) async {
      await mostrar(tester, BannerBienvenidaTutora(nombre: 'Daniela', sesion: sesiones[0], hoy: DateTime(2026, 12, 19)));
      expect(find.text('Hoy toca: Tema 9'), findsOneWidget);
      expect(find.byKey(const Key('planificacion_hoy_suspendida')), findsNothing);

      await mostrar(tester, BannerBienvenidaTutora(nombre: 'Daniela', sesion: sesiones[0], hoy: DateTime(2026, 12, 14)));
      expect(find.text('Tema: Tema 9'), findsOneWidget);
    });

    testWidgets('el portal de la alumna sigue diciendo «Hoy toca»', (tester) async {
      await mostrar(tester, NinasProPlanificacionHoy(sesion: sesiones[0]));
      expect(find.text('Hoy toca: Tema 9'), findsOneWidget);
    });
  });

  testWidgets('en el cronograma del portal, la clase suspendida se atenúa y su tema se tacha', (tester) async {
    tester.view.physicalSize = const Size(420, 9000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await mostrar(tester, PortalAlumnaScreen(repository: FakePortalRepository()));

    // En los datos de prueba la clase 6 está suspendida por feriado
    expect(tester.widget<Opacity>(find.byKey(const Key('cronograma_sesion_6'))).opacity, 0.6);
    expect(tester.widget<Opacity>(find.byKey(const Key('cronograma_sesion_5'))).opacity, 1);
    final temas = tester
        .widgetList<Text>(find.descendant(of: find.byKey(const Key('cronograma_sesion_6')), matching: find.byType(Text)))
        .where((t) => t.style?.decoration == TextDecoration.lineThrough);
    expect(temas, hasLength(1));
    expect(find.textContaining('Suspendida: Feriado'), findsOneWidget);
  });
}
