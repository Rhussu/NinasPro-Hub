import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/models/hub_models.dart' show Curso;
import 'package:ninas_pro_hub/repositories/encuestas_repository.dart';
import 'package:ninas_pro_hub/screens/alumna/encuesta_mensual_view.dart';
import 'package:ninas_pro_hub/screens/alumna/portal_alumna_screen.dart';
import 'package:ninas_pro_hub/screens/gestion/encuestas_resultados_view.dart';

import 'fakes/fake_encuestas_repository.dart';
import 'fakes/fake_portal_repository.dart';

/// Encuesta mensual de satisfacción (RF-21)
void main() {
  group('MapeoEncuestas', () {
    test('lee la encuesta vigente con sus preguntas en orden', () {
      final e = MapeoEncuestas.encuesta({
        'encuesta_id': 'e1',
        'periodo': '2026-11',
        'titulo': 'Encuesta mensual de satisfacción',
        'descripcion': 'Queremos conocer cómo ha sido tu experiencia.',
        'abre_el': '2026-11-25',
        'cierra_el': '2026-12-09',
        'respondida': false,
        'preguntas': [
          {'id': 'q9', 'orden': 9, 'enunciado': '¿Qué te gustó?', 'tipo': 'texto_libre', 'es_obligatoria': false,
           'etiquetas': null, 'texto_ayuda': 'Cuéntanos...', 'permite_no_aplica': false},
          {'id': 'q4', 'orden': 4, 'enunciado': '¿Te sentiste acompañada?', 'tipo': 'escala_1_a_5',
           'es_obligatoria': true, 'etiquetas': ['Nunca', 'Pocas veces', 'A veces', 'Casi siempre', 'Siempre'],
           'texto_ayuda': null, 'permite_no_aplica': true},
        ],
      })!;
      expect(e.ultimoDia, DateTime(2026, 12, 8));
      expect(e.preguntas.map((p) => p.orden), [4, 9]);
      expect(e.preguntas.first.permiteNoAplica, isTrue);
      expect(e.preguntas.first.etiquetas, hasLength(5));
      expect(e.preguntas.last.esEscala, isFalse);
      expect(MapeoEncuestas.encuesta(null), isNull);
    });

    test('lee los resultados y reconoce el rechazo', () {
      final r = MapeoEncuestas.resultados({
        'encuesta_id': 'e1',
        'periodo': '2026-11',
        'titulo': 'Encuesta',
        'abre_el': '2026-11-25',
        'cierra_el': '2026-12-09',
        'abierta_ahora': false,
        'respuestas': 2,
        'inscritas': 3,
        'participacion': 66.7,
        'muestra_reducida': true,
        'preguntas': [
          {'id': 'q1', 'orden': 1, 'enunciado': '¿Cómo te sentiste?', 'tipo': 'escala_1_a_5', 'etiquetas': null,
           'permite_no_aplica': false, 'promedio': 4.5, 'distribucion': [0, 0, 0, 1, 1], 'no_aplica': 0,
           'comentarios': ['Muy entretenido']},
        ],
      });
      expect(r.ok, isTrue);
      expect(r.valor!.participacion, 66.7);
      expect(r.valor!.preguntas.single.distribucion, [0, 0, 0, 1, 1]);
      expect(r.valor!.preguntas.single.totalEscala, 2);
      expect(r.valor!.preguntas.single.comentarios, ['Muy entretenido']);

      final rechazo = MapeoEncuestas.resultados({'code': '42501', 'message': 'Solo el Equipo de Gestión de la sede.'});
      expect(rechazo.error, 'Solo el Equipo de Gestión de la sede.');
    });

    test('la respuesta limpia el comentario vacío y el mes se nombra en español', () {
      expect(const RespuestaEncuesta(preguntaId: 'q', valorEscala: 4, valorTexto: '   ').toJson(),
          {'pregunta_id': 'q', 'valor_escala': 4, 'valor_texto': null});
      expect(const RespuestaEncuesta(preguntaId: 'q', valorTexto: ' Hola ').toJson()['valor_texto'], 'Hola');
      expect(mesDePeriodo('2026-11'), 'noviembre');
      expect(mesAnioDePeriodo('2026-03'), 'marzo 2026');
    });
  });

  Future<void> abrir(WidgetTester tester, Widget pantalla) async {
    tester.view.physicalSize = const Size(420, 9000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: NinasProTheme.light, home: Scaffold(body: pantalla)));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Responde de 1 a 8 con 4, y la 4 con «no aplica»
  Future<void> responderEscalas(WidgetTester tester) async {
    for (var n = 1; n <= 8; n++) {
      await tocar(tester, find.byKey(Key(n == 4 ? 'encuesta_p4_na' : 'encuesta_p${n}_4')));
    }
  }

  group('EncuestaMensualView', () {
    late FakeEncuestasRepository repo;

    setUp(() => repo = FakeEncuestasRepository(vigente: FakeEncuestasRepository.encuestaDemo()));

    testWidgets('muestra la bienvenida, la escala con sus etiquetas y el texto guía de los comentarios', (tester) async {
      await abrir(tester, EncuestaMensualView(repository: repo, encuesta: repo.vigente!));

      expect(find.textContaining('Queremos conocer cómo ha sido tu experiencia'), findsOneWidget);
      expect(find.text('Es voluntaria · puedes responderla hasta el 08/12/2026.'), findsOneWidget);
      // La pregunta 1 lleva emojis; las demás, el número
      expect(find.text('😞  Muy mal'), findsOneWidget);
      expect(find.text('😄  Muy bien'), findsOneWidget);
      expect(find.text('1  Nada claro'), findsOneWidget);
      // Solo la 4 ofrece «no aplica»
      expect(find.text('No necesité ayuda (no aplica)'), findsOneWidget);
      // El texto guía es el hint del campo, no un texto escrito
      final campo = tester.widget<TextField>(find.byKey(const Key('encuesta_comentario_1')));
      expect(campo.controller!.text, isEmpty);
      expect(campo.decoration!.hintText, '¿Hay algo que te haya hecho sentir especialmente bien o mal durante las clases?');
      expect(campo.maxLength, 500);
      final abierta = tester.widget<TextField>(find.byKey(const Key('encuesta_comentario_10')));
      expect(abierta.decoration!.hintText, '¡Nos encantaría conocer tus ideas y sugerencias!');
    });

    testWidgets('no se envía sin responder las preguntas de escala', (tester) async {
      await abrir(tester, EncuestaMensualView(repository: repo, encuesta: repo.vigente!));

      await tocar(tester, find.byKey(const Key('encuesta_enviar')));
      expect(find.text('Te faltan 8 preguntas; la primera es la 1.'), findsOneWidget);
      expect(find.text('Elige una opción.'), findsNWidgets(8));
      expect(repo.enviadas, isEmpty);

      await tocar(tester, find.byKey(const Key('encuesta_p1_5')));
      expect(find.text('Elige una opción.'), findsNWidgets(7));
    });

    testWidgets('al enviar incompleta sube a la primera que falta, y el aviso se va al responderla', (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: NinasProTheme.light,
        home: Scaffold(body: EncuestaMensualView(repository: repo, encuesta: repo.vigente!)),
      ));
      await tester.pumpAndSettle();

      // Faltan la 6 y la 7
      for (final n in [1, 2, 3, 5, 8]) {
        await tocar(tester, find.byKey(Key('encuesta_p${n}_4')));
      }
      await tocar(tester, find.byKey(const Key('encuesta_p4_na')));
      await tocar(tester, find.byKey(const Key('encuesta_enviar')));
      expect(find.text('Te faltan 2 preguntas; la primera es la 6.'), findsOneWidget);

      // La pantalla quedó en la pregunta 6, no abajo en el botón
      final opcion = tester.getRect(find.byKey(const Key('encuesta_p6_1')));
      expect(opcion.top, inInclusiveRange(0, 800));
      expect(repo.enviadas, isEmpty);

      await tester.tap(find.byKey(const Key('encuesta_p6_3')));
      await tester.pumpAndSettle();
      expect(find.text('Te falta responder la pregunta 7.'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('encuesta_p7_3')));
      expect(find.byKey(const Key('encuesta_error')), findsNothing);
    });

    testWidgets('salir con respuestas sin enviar pide confirmación; sin respuestas, sale directo', (tester) async {
      tester.view.physicalSize = const Size(420, 9000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: NinasProTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Encuesta')),
                    body: EncuestaMensualView(repository: repo, encuesta: repo.vigente!),
                  ),
                )),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ));
      Future<void> abrirEncuesta() async {
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
      }

      // Sin nada respondido no hay aviso
      await abrirEncuesta();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin enviar la encuesta?'), findsNothing);
      expect(find.byType(EncuestaMensualView), findsNothing);

      // Con algo respondido: «No» se queda; «Sí» sale sin enviar
      await abrirEncuesta();
      await tocar(tester, find.byKey(const Key('encuesta_p1_4')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin enviar la encuesta?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('encuesta_seguir')));
      await tester.pumpAndSettle();
      expect(find.byType(EncuestaMensualView), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('encuesta_salir')));
      await tester.pumpAndSettle();
      expect(find.byType(EncuestaMensualView), findsNothing);
      expect(repo.enviadas, isEmpty);

      // Lo respondido no se guardó: al volver a abrirla, sale sin aviso
      await abrirEncuesta();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin enviar la encuesta?'), findsNothing);
      expect(find.byType(EncuestaMensualView), findsNothing);

      // Un comentario escrito también cuenta
      await abrirEncuesta();
      await tester.enterText(find.byKey(const Key('encuesta_comentario_9')), 'Una idea');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin enviar la encuesta?'), findsOneWidget);
    });

    testWidgets('envía las respuestas con «no aplica» y los comentarios opcionales', (tester) async {
      var enviada = false;
      await abrir(
        tester,
        EncuestaMensualView(repository: repo, encuesta: repo.vigente!, onEnviada: () => enviada = true),
      );

      await responderEscalas(tester);
      await tester.enterText(find.byKey(const Key('encuesta_comentario_1')), 'Me encantó el Kahoot');
      await tester.enterText(find.byKey(const Key('encuesta_comentario_9')), 'Trabajar en parejas');
      await tocar(tester, find.byKey(const Key('encuesta_enviar')));

      expect(enviada, isTrue);
      final respuestas = repo.enviadas['enc-nov']!;
      expect(respuestas, hasLength(10));
      RespuestaEncuesta de(String id) => respuestas.firstWhere((r) => r.preguntaId == id);
      expect(de('p1').valorEscala, 4);
      expect(de('p1').valorTexto, 'Me encantó el Kahoot');
      expect(de('p4').valorEscala, isNull);
      expect(de('p9').valorTexto, 'Trabajar en parejas');
      expect(de('p10').toJson()['valor_texto'], isNull);
      expect(find.text('¡Gracias por responder la encuesta! 💜'), findsOneWidget);
    });

    testWidgets('un rechazo de la base se muestra y no cierra la encuesta', (tester) async {
      var enviada = false;
      repo.rechazo = 'La encuesta de este mes ya está cerrada.';
      await abrir(
        tester,
        EncuestaMensualView(repository: repo, encuesta: repo.vigente!, onEnviada: () => enviada = true),
      );
      await responderEscalas(tester);
      await tocar(tester, find.byKey(const Key('encuesta_enviar')));
      expect(find.text('La encuesta de este mes ya está cerrada.'), findsOneWidget);
      expect(enviada, isFalse);
    });
  });

  group('Portal de la alumna', () {
    Future<void> abrirPortal(WidgetTester tester, FakeEncuestasRepository encuestas) async {
      tester.view.physicalSize = const Size(420, 9000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: NinasProTheme.light,
        home: PortalAlumnaScreen(key: UniqueKey(), repository: FakePortalRepository(), encuestas: encuestas),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('el banner abre la encuesta y desaparece al enviarla', (tester) async {
      final encuestas = FakeEncuestasRepository(vigente: FakeEncuestasRepository.encuestaDemo());
      await abrirPortal(tester, encuestas);

      expect(find.text('La encuesta de noviembre ya está disponible'), findsOneWidget);
      expect(find.text('Es voluntaria · responde hasta el 08/12/2026'), findsOneWidget);

      await tocar(tester, find.byKey(const Key('portal_encuesta_banner')));
      expect(find.text('Encuesta de noviembre'), findsOneWidget);

      await responderEscalas(tester);
      await tocar(tester, find.byKey(const Key('encuesta_enviar')));

      expect(encuestas.enviadas, contains('enc-nov'));
      expect(find.byKey(const Key('portal_encuesta_banner')), findsNothing);
      expect(find.textContaining('¡Hola, '), findsOneWidget);
    });

    testWidgets('sin encuesta abierta, o ya respondida, no hay banner', (tester) async {
      await abrirPortal(tester, FakeEncuestasRepository());
      expect(find.byKey(const Key('portal_encuesta_banner')), findsNothing);

      await abrirPortal(
        tester,
        FakeEncuestasRepository(vigente: FakeEncuestasRepository.encuestaDemo(respondida: true)),
      );
      expect(find.byKey(const Key('portal_encuesta_banner')), findsNothing);
    });

    testWidgets('si la encuesta no carga, el portal sigue igual', (tester) async {
      await abrirPortal(tester, FakeEncuestasRepository()..sinConexion = true);
      expect(find.textContaining('¡Hola, '), findsOneWidget);
      expect(find.byKey(const Key('portal_encuesta_banner')), findsNothing);
    });
  });

  group('Resultados para Gestión', () {
    const curso = Curso(
      id: 'curso-1',
      codigo: 'PCB',
      nombre: 'Programación Competitiva Básica',
      sedeId: 'sede-1',
      sedeNombre: 'Beauchef',
      anio: 2026,
      semestre: 2,
      totalSesiones: 10,
    );

    testWidgets('muestra la participación, la distribución y los comentarios sin nombre', (tester) async {
      await abrir(
        tester,
        EncuestasResultadosView(repository: FakeEncuestasRepository(), cursos: const [curso], cursoInicialId: curso.id),
      );

      expect(find.text('3 de 8 alumnas respondieron'), findsOneWidget);
      expect(find.textContaining('de participación'), findsOneWidget);
      expect(find.textContaining('Abierta hasta el 08/12/2026'), findsOneWidget);
      // Sin aviso de pocas respuestas
      expect(find.textContaining('menos de 5 respuestas'), findsNothing);
      // El mes elegido es el más reciente
      expect(find.text('noviembre 2026 · 3 de 8 · abierta'), findsOneWidget);

      // En el ritmo lo ideal es el centro: se informa cuántas lo sintieron adecuado
      expect(find.text('67% lo sintió adecuado (lo ideal es 3)'), findsOneWidget);
      expect(find.text('3 · Adecuado ★'), findsOneWidget);
      expect(find.text('Promedio 4.3 de 5'), findsWidgets);
      expect(find.text('No aplica (no necesitó ayuda): 1'), findsOneWidget);

      await tocar(tester, find.text('Comentarios (1)'));
      expect(find.text('“Me gustó trabajar en grupo.”'), findsOneWidget);
      await tocar(tester, find.text('Respuestas (2)'));
      expect(find.text('“El Kahoot del final.”'), findsOneWidget);
    });

    testWidgets('un curso sin encuestas lo explica', (tester) async {
      await abrir(
        tester,
        EncuestasResultadosView(
          repository: FakeEncuestasRepository(periodos: {}),
          cursos: const [curso],
          cursoInicialId: curso.id,
        ),
      );
      expect(find.textContaining('Este curso aún no tiene encuestas'), findsOneWidget);
    });

    testWidgets('un rechazo de la base se muestra con reintentar', (tester) async {
      final repo = FakeEncuestasRepository()..rechazo = 'Solo el Equipo de Gestión de la sede ve los resultados.';
      await abrir(tester, EncuestasResultadosView(repository: repo, cursos: const [curso], cursoInicialId: curso.id));
      expect(find.text('Solo el Equipo de Gestión de la sede ve los resultados.'), findsOneWidget);

      repo.rechazo = null;
      await tocar(tester, find.text('Reintentar'));
      expect(find.text('3 de 8 alumnas respondieron'), findsOneWidget);
    });
  });
}
