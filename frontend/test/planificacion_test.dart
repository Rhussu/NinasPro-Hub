import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/models/hub_models.dart' show Curso;
import 'package:ninas_pro_hub/repositories/planificacion_repository.dart';
import 'package:ninas_pro_hub/screens/planificacion/planificacion_curso_view.dart';

import 'fakes/fake_planificacion_repository.dart';

/// Editor de planificación (RF-13)
void main() {
  const curso = Curso(
    id: 'curso-1',
    codigo: 'PCB',
    nombre: 'Programación Competitiva Básica',
    sedeId: 'sede-1',
    sedeNombre: 'Beauchef',
    anio: 2026,
    semestre: 1,
    totalSesiones: 3,
  );

  group('MapeoPlanificacion', () {
    test('lee la clase con su planificación y sus recursos', () {
      final c = MapeoPlanificacion.clase({
        'clase_id': 'c1',
        'numero_sesion': 4,
        'fecha': '2026-04-25',
        'estado': 'programada',
        'es_especial': false,
        'tema': 'Funciones',
        'descripcion': 'Parámetros y retorno',
        'publicado': true,
        'actualizado_en': '2026-04-20T15:00:00Z',
        'recursos': [
          {'id': 'r1', 'titulo': 'Diapositivas', 'tipo': 'slides', 'url': 'https://slides.ninaspro.cl/4'},
        ],
      });
      expect(c.numeroSesion, 4);
      expect(c.fecha, DateTime(2026, 4, 25));
      expect(c.tienePlanificacion, isTrue);
      expect(c.publicado, isTrue);
      expect(c.recursos.single.titulo, 'Diapositivas');
      expect(TipoRecurso.desdeDb(c.recursos.single.tipo), TipoRecurso.slides);
    });

    test('una clase sin planificación no tiene tema ni recursos', () {
      final c = MapeoPlanificacion.clase({
        'clase_id': 'c2',
        'numero_sesion': 5,
        'fecha': '2026-05-02',
        'estado': 'suspendida',
        'tema': null,
        'publicado': false,
        'recursos': [],
      });
      expect(c.tienePlanificacion, isFalse);
      expect(c.suspendida, isTrue);
      expect(c.recursos, isEmpty);
    });

    test('el recurso se envía con el valor del tipo que guarda la base', () {
      const r = RecursoPlanificado(titulo: ' Guía ', tipo: TipoRecurso.guia, url: ' https://x.cl/g.pdf ');
      expect(r.toJson(), {'titulo': 'Guía', 'tipo': 'guia', 'url': 'https://x.cl/g.pdf'});
    });
  });

  group('validarUrlRecurso', () {
    test('acepta solo enlaces https con dominio', () {
      expect(validarUrlRecurso('https://colab.research.google.com/drive/x'), isNull);
      expect(validarUrlRecurso('http://slides.ninaspro.cl/1'), contains('https://'));
      expect(validarUrlRecurso(''), 'Pega el enlace del recurso.');
      expect(validarUrlRecurso('https://localhost'), 'El enlace no es válido.');
      expect(validarUrlRecurso('https://mi enlace.cl'), 'El enlace no es válido.');
    });
  });

  group('PlanificacionCursoView', () {
    late FakePlanificacionRepository repo;

    setUp(() => repo = FakePlanificacionRepository());

    Future<void> abrir(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: NinasProTheme.light,
          home: Scaffold(
            body: PlanificacionCursoView(repository: repo, cursos: const [curso], cursoInicialId: curso.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tocarVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('muestra cada clase con su estado de planificación', (tester) async {
      await abrir(tester);
      expect(find.text('1 de 2 clases planificadas · 1 visibles para las alumnas'), findsOneWidget);
      expect(find.text('Variables en Python'), findsOneWidget);
      expect(find.text('Visible'), findsOneWidget);
      expect(find.text('Sin planificar'), findsOneWidget);
      expect(find.text('Suspendida'), findsOneWidget);
      expect(find.text('1 recurso'), findsOneWidget);
    });

    testWidgets('la clase suspendida no abre el editor', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Clase suspendida'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar planificación'), findsNothing);
    });

    testWidgets('planifica una clase con un recurso y la deja como borrador', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Sin tema todavía'));
      await tester.pumpAndSettle();
      expect(find.text('Planificación · Clase 2'), findsOneWidget);

      // Sin tema no se guarda
      await tocarVisible(tester, find.byKey(const Key('planificacion_guardar')));
      expect(find.text('Escribe el tema de la clase.'), findsOneWidget);
      expect(repo.guardadas, isEmpty);

      await tester.enterText(find.byKey(const Key('planificacion_tema')), 'Condicionales');
      await tocarVisible(tester, find.byKey(const Key('planificacion_agregar_recurso')));
      await tester.enterText(find.byKey(const Key('recurso_titulo_0')), 'Guía de condicionales');
      await tester.enterText(find.byKey(const Key('recurso_url_0')), 'http://recursos.ninaspro.cl/2.pdf');

      // Un enlace http no se acepta
      await tocarVisible(tester, find.byKey(const Key('planificacion_guardar')));
      expect(find.text('Solo enlaces seguros: debe empezar con https://'), findsOneWidget);
      expect(repo.guardadas, isEmpty);

      await tester.enterText(find.byKey(const Key('recurso_url_0')), 'https://recursos.ninaspro.cl/2.pdf');
      await tocarVisible(tester, find.byKey(const Key('planificacion_guardar')));

      expect(repo.guardadas, ['clase-2']);
      expect(find.text('Planificación actualizada.'), findsOneWidget);
      expect(find.text('Condicionales'), findsOneWidget);
      expect(find.text('Borrador'), findsOneWidget);
      final guardada = repo.clases['curso-1']![1];
      expect(guardada.publicado, isFalse);
      expect(guardada.recursos.single.url, 'https://recursos.ninaspro.cl/2.pdf');
    });

    testWidgets('publica una clase para las alumnas', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Sin tema todavía'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('planificacion_tema')), 'Bucles');
      await tocarVisible(tester, find.byKey(const Key('planificacion_publicar')));
      expect(find.text('El tema aparece en su portal y en su cronograma.'), findsOneWidget);
      await tocarVisible(tester, find.byKey(const Key('planificacion_guardar')));
      expect(repo.clases['curso-1']![1].publicado, isTrue);
      expect(find.text('2 de 2 clases planificadas · 2 visibles para las alumnas'), findsOneWidget);
    });

    testWidgets('quita la planificación de una clase', (tester) async {
      await abrir(tester);
      await tester.tap(find.text('Variables en Python'));
      await tester.pumpAndSettle();
      await tocarVisible(tester, find.text('Quitar planificación'));
      await tester.tap(find.widgetWithText(FilledButton, 'Quitar'));
      await tester.pumpAndSettle();
      expect(repo.clases['curso-1']![0].tienePlanificacion, isFalse);
      expect(find.text('0 de 2 clases planificadas · 0 visibles para las alumnas'), findsOneWidget);
    });

    testWidgets('sin conexión ofrece reintentar', (tester) async {
      repo.sinConexion = true;
      await abrir(tester);
      expect(find.textContaining('No pudimos cargar la planificación'), findsOneWidget);
      repo.sinConexion = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Variables en Python'), findsOneWidget);
    });
  });
}
