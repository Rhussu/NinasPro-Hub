import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/repositories/reportes_repository.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_dashboard_curso_view.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_dashboard_view.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_grafico_asistencia.dart';

import 'fakes/fake_reportes_repository.dart';

/// Dashboard por curso de la Directiva (RF-10)
void main() {
  group('MapeoReportes', () {
    test('lee los indicadores de un curso', () {
      final c = MapeoReportes.resumenCurso({
        'instancia_id': 'i1',
        'sede_id': 's1',
        'sede_nombre': 'Sede Beauchef',
        'curso_codigo': 'PCB',
        'curso_nombre': 'Programación Competitiva Básica',
        'periodo': '2026-2',
        'seccion': 2,
        'vigente': true,
        'alumnas_activas': 8,
        'asistencia_promedio': 66.7,
        'sesiones_realizadas': 4,
        'sesiones_totales': 5,
        'alumnas_bajo_meta': 1,
        'fotos_pendientes': 4,
      });
      expect(c.nombreCorto, 'PCB · Sección B');
      expect(c.asistenciaPromedio, 66.7);
      expect(c.alumnasBajoMeta, 1);
      expect(c.fotosPendientes, 4);
    });

    test('lee el detalle del curso que entrega dashboard_curso', () {
      final r = MapeoReportes.dashboardCurso({
        'curso': {
          'instancia_id': 'i1',
          'codigo': 'DSH',
          'nombre': 'Curso Dashboard',
          'sede_nombre': 'Sede Dashboard A',
          'periodo': '2026-2',
          'seccion': 1,
          'dia_semana': 'Sábado',
          'hora_inicio': '10:00',
          'hora_fin': '13:00',
          'porcentaje_minimo': 80,
          'tutoras': ['Tutora A'],
        },
        'alumnas': {'activas': 3, 'preinscritas': 0, 'retiradas': 0, 'egresadas': 0},
        'sesiones': {'total': 5, 'realizadas': 4, 'programadas': 1, 'suspendidas': 1, 'sin_registro': 0},
        'asistencia_promedio': 66.7,
        'clases': [
          {'clase_id': 'c1', 'numero_sesion': 1, 'fecha': '2026-10-03', 'estado': 'realizada', 'tema': null,
           'presentes': 3, 'ausentes': 0, 'justificadas': 0, 'total': 3},
          {'clase_id': 'c5', 'numero_sesion': 5, 'fecha': '2026-10-31', 'estado': 'suspendida', 'tema': null,
           'presentes': 0, 'ausentes': 0, 'justificadas': 0, 'total': 0},
        ],
        'bajo_meta': [
          {'inscripcion_id': 'b', 'nombre': 'Berta Dashboard', 'porcentaje': 25.0, 'asistidas': 1,
           'realizadas': 4, 'umbral': 80, 'alerta_activa': true},
        ],
        'fotos_pendientes': [
          {'clase_id': 'c1', 'numero_sesion': 1, 'fecha': '2026-10-03', 'tema': null, 'horas_sin_foto': 700,
           'tutoras': 'Tutora A'},
        ],
      });
      expect(r.ok, isTrue);
      final d = r.valor!;
      expect(d.tutoras, ['Tutora A']);
      expect(d.alumnasActivas, 3);
      expect(d.sesionesRealizadas, 4);
      expect(d.sesionesSuspendidas, 1);
      expect(d.bajoMeta.single.alertaActiva, isTrue);
      expect(d.fotosPendientes.single.horasSinFoto, 700);
      // La serie del gráfico lleva solo las clases realizadas con registros
      expect(d.serie.puntos, hasLength(1));
      expect(d.serie.puntos.single.porcentaje, 100);
    });

    test('un {code, message} es un rechazo', () {
      final r = MapeoReportes.dashboardCurso({'code': '42501', 'message': 'Solo la Directiva ve el dashboard por curso.'});
      expect(r.ok, isFalse);
      expect(r.error, 'Solo la Directiva ve el dashboard por curso.');
    });
  });

  group('Pantallas', () {
    late FakeReportesRepository reportes;

    setUp(() => reportes = FakeReportesRepository());

    Future<void> abrir(WidgetTester tester, Widget pantalla) async {
      tester.view.physicalSize = const Size(1440, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: NinasProTheme.light, home: Scaffold(body: pantalla)));
      await tester.pumpAndSettle();
    }

    testWidgets('el dashboard nacional lista los cursos y filtra por sede al tocarla', (tester) async {
      await abrir(tester, DirectorioDashboardView(repository: reportes, onNavegar: (_) {}));

      expect(find.text('Indicadores por curso'), findsOneWidget);
      expect(find.text('PCB'), findsOneWidget);
      expect(find.text('PCB · Sección B'), findsOneWidget);
      expect(find.text('77.5%'), findsOneWidget);
      expect(find.text('4 de 10'), findsOneWidget);

      // Tocar la sede en la tabla por sede deja solo sus cursos
      await tester.tap(find.text('Sede San Joaquín').first);
      await tester.pumpAndSettle();
      expect(find.text('PCB · Sección B'), findsOneWidget);
      expect(find.text('77.5%'), findsNothing);
    });

    testWidgets('el gráfico «Por curso» deja elegir cursos por nombre y sede', (tester) async {
      await abrir(tester, DirectorioDashboardView(repository: reportes, onNavegar: (_) {}));
      Iterable<String> textosGrafico() => tester
          .widgetList<Text>(find.descendant(of: find.byType(GraficoAsistencia), matching: find.byType(Text)))
          .map((t) => t.data ?? '');

      // El selector de cursos solo aparece en «Por curso»
      expect(find.byKey(const Key('grafico_agregar_curso')), findsNothing);
      await tester.tap(find.text('Por curso'));
      await tester.pumpAndSettle();

      // Parte con el primer curso, con su sede a la vista
      expect(find.byKey(const Key('grafico_curso_inst-pcb')), findsOneWidget);
      expect(textosGrafico(), contains('PCB · Sede Beauchef'));

      // Se agregan cursos de cualquier sede, uno por uno
      await tester.tap(find.byKey(const Key('grafico_agregar_curso')));
      await tester.pumpAndSettle();
      // Con el filtro «Activos» no se ofrece el curso del semestre anterior
      expect(find.textContaining('(2026-1)'), findsNothing);
      await tester.tap(find.text('PCB · Sede San Joaquín (2026-2)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grafico_curso_inst-pcb-sj')), findsOneWidget);
      expect(textosGrafico(), containsAll(['PCB · Sede Beauchef', 'PCB · Sede San Joaquín']));
      expect(textosGrafico(), isNot(contains('PCB · Sección B · Sede Beauchef')));

      // La ✕ quita solo ese curso
      await tester.tap(find.descendant(
        of: find.byKey(const Key('grafico_curso_inst-pcb')),
        matching: find.byIcon(Icons.close_rounded),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grafico_curso_inst-pcb')), findsNothing);
      expect(textosGrafico(), contains('PCB · Sede San Joaquín'));

      await tester.tap(find.descendant(
        of: find.byKey(const Key('grafico_curso_inst-pcb-sj')),
        matching: find.byIcon(Icons.close_rounded),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Agrega uno o más cursos para ver su asistencia.'), findsOneWidget);
    });

    testWidgets('el filtro Activos / Inactivos / Todos aplica al gráfico y a las tablas', (tester) async {
      await abrir(tester, DirectorioDashboardView(repository: reportes, onNavegar: (_) {}));
      Iterable<String> textosGrafico() => tester
          .widgetList<Text>(find.descendant(of: find.byType(GraficoAsistencia), matching: find.byType(Text)))
          .map((t) => t.data ?? '');

      // Activos: los cursos en período y las sedes activas
      expect(find.text('91.2%'), findsNothing);
      expect(find.text('Sede Valparaíso'), findsNothing);
      expect(find.byIcon(Icons.arrow_outward_rounded), findsNWidgets(2));

      // Inactivos: el curso del semestre anterior, la sede inactiva y solo sus clases en el gráfico
      await tester.tap(find.text('Inactivos'));
      await tester.pumpAndSettle();
      expect(find.text('91.2%'), findsOneWidget);
      expect(find.text('Fuera de período'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_outward_rounded), findsOneWidget);
      expect(find.text('Sede Valparaíso'), findsOneWidget);
      expect(find.text('Sede San Joaquín'), findsNothing);
      await tester.tap(find.text('Por curso'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grafico_curso_inst-pcb-1')), findsOneWidget);
      expect(textosGrafico(), contains('PCB · Sede Beauchef'));

      // Todos: aparece todo; dos PCB de Beauchef se distinguen por su período
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.arrow_outward_rounded), findsNWidgets(3));
      expect(find.text('Sede Valparaíso'), findsOneWidget);
      expect(textosGrafico(), contains('PCB · Sede Beauchef · 2026-1'));
    });

    testWidgets('tocar un curso abre su dashboard', (tester) async {
      await abrir(tester, DirectorioDashboardView(repository: reportes, onNavegar: (_) {}));

      await tester.tap(find.text('PCB'));
      await tester.pumpAndSettle();

      expect(reportes.cursosAbiertos, ['inst-pcb']);
      expect(find.text('Dashboard del curso'), findsOneWidget);
      expect(find.text('Programación Competitiva Básica (Python) (PCB)'), findsOneWidget);
      expect(find.textContaining('Tutoras: Daniela Valenzuela Castro'), findsOneWidget);
    });

    testWidgets('el dashboard del curso muestra alumnas, sesiones, asistencia, bajo la meta y fotos', (tester) async {
      await abrir(tester, DirectorioDashboardCursoView(repository: reportes, instanciaId: 'inst-pcb'));

      // Indicadores
      expect(find.text('Alumnas activas'), findsOneWidget);
      expect(find.text('1 preinscritas · 1 retiradas'), findsOneWidget);
      expect(find.text('77.5%'), findsOneWidget);
      expect(find.text('Meta del curso: 80%'), findsOneWidget);
      expect(find.text('4 de 10'), findsOneWidget);
      expect(find.text('Fotos pendientes'), findsOneWidget);

      // Gráfico de una sola línea, sin el selector por sede
      final grafico = tester.widget<GraficoAsistencia>(find.byType(GraficoAsistencia));
      expect(grafico.conSelector, isFalse);
      expect(grafico.series.single.puntos, hasLength(4));
      expect(find.text('Por sede'), findsNothing);

      // Sesiones
      expect(find.text('Suspendida'), findsOneWidget);
      expect(find.text('Tema 3'), findsOneWidget);

      // Bajo la meta, con la alerta sin atender
      expect(find.text('Florencia Muñoz Tapia'), findsOneWidget);
      expect(find.text('50.0%'), findsOneWidget);
      expect(find.text('Sin atender'), findsOneWidget);
      expect(find.text('70%'), findsOneWidget);

      // Fotos pendientes
      expect(find.text('3 días'), findsOneWidget);
    });

    testWidgets('las sesiones parten por la más reciente y el botón invierte el orden', (tester) async {
      await abrir(tester, DirectorioDashboardCursoView(repository: reportes, instanciaId: 'inst-pcb'));
      double y(String texto) => tester.getTopLeft(find.text(texto).first).dy;

      expect(y('Tema 4'), lessThan(y('Tema 1')));
      expect(y('Suspendida'), lessThan(y('Tema 4')));

      await tester.tap(find.byKey(const Key('dashboard_curso_orden_sesiones')));
      await tester.pumpAndSettle();
      expect(y('Tema 1'), lessThan(y('Tema 4')));
    });

    testWidgets('las fechas no llevan el día de la semana y las fotos pendientes no listan tutoras', (tester) async {
      await abrir(tester, DirectorioDashboardCursoView(repository: reportes, instanciaId: 'inst-pcb'));
      expect(find.text('3 de Octubre'), findsOneWidget);
      // La clase 4 está en las sesiones y en las fotos pendientes
      expect(find.text('24 de Octubre'), findsNWidgets(2));
      expect(find.textContaining(RegExp(r'^Sábado \d')), findsNothing);
      expect(find.text('Tutoras'), findsNothing);
    });

    testWidgets('un rechazo se explica y ofrece reintentar', (tester) async {
      reportes.rechazo = 'Solo la Directiva ve el dashboard por curso. El intento quedó registrado.';
      await abrir(tester, DirectorioDashboardCursoView(repository: reportes, instanciaId: 'inst-pcb'));
      expect(find.text('Solo la Directiva ve el dashboard por curso. El intento quedó registrado.'), findsOneWidget);

      reportes.rechazo = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Florencia Muñoz Tapia'), findsOneWidget);
    });
  });
}
