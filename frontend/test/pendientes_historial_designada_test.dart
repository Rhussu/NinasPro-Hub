import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/repositories/alertas_repository.dart';
import 'package:ninas_pro_hub/repositories/portal_repository.dart';
import 'package:ninas_pro_hub/repositories/roles_repository.dart';
import 'package:ninas_pro_hub/screens/ajustes/accesos_rol.dart';
import 'package:ninas_pro_hub/screens/alumna/portal_alumna_screen.dart';
import 'package:ninas_pro_hub/screens/gestion/consentimientos_pendientes_view.dart';
import 'package:ninas_pro_hub/screens/gestion/gestion_mobile_screen.dart';
import 'package:ninas_pro_hub/screens/tutora/tutora_mobile_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fakes/fake_alertas_repository.dart';
import 'fakes/fake_auth_service.dart';
import 'fakes/fake_clase_repository.dart';
import 'fakes/fake_evidencias_repository.dart';
import 'fakes/fake_justificativos_repository.dart';
import 'fakes/fake_portal_repository.dart';
import 'fakes/fake_roles_repository.dart';
import 'menu_acciones_helpers.dart';

/// Migración 26: pendientes de consentimiento para Gestión (RF-4 E1), historial
/// del portal de la alumna (RF-14 A4, E2, E3) y tutora designada para la
/// asistencia del equipo (RF-24).
void main() {
  const json = {'content-type': 'application/json'};
  http.Response ok(Object? cuerpo) => http.Response(jsonEncode(cuerpo), 200, headers: json);

  late List<http.Request> pedidos;
  SupabaseClient cliente(http.Response Function(http.Request r) responder) {
    pedidos = [];
    return SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((r) async {
        pedidos.add(r);
        final resp = responder(r);
        return http.Response(resp.body, resp.statusCode, headers: resp.headers, request: r);
      }),
    );
  }

  Future<void> abrir(WidgetTester tester, Widget pantalla, {Size tamano = const Size(420, 1800)}) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: NinasProTheme.light, home: pantalla));
    await tester.pumpAndSettle();
  }

  group('RF-4 E1 · Consentimientos pendientes para Gestión', () {
    test('la RPC se traduce con el contacto de la apoderada y el resumen', () async {
      final repo = SupabaseAlertasRepository(
        cliente(
          (_) => ok([
            {
              'inscripcion_id': 'i1',
              'alumna_id': 'a1',
              'nombres': 'Josefa',
              'apellidos': 'Pérez Rojas',
              'instancia_id': 'inst-1',
              'sede_id': 's1',
              'sede_nombre': 'Sede Beauchef',
              'curso_codigo': 'PCB',
              'curso_nombre': 'Programación Competitiva Básica',
              'seccion': 1,
              'fecha_inscripcion': '2026-11-14',
              'sesiones_transcurridas': 3,
              'tratamiento_datos': 'pendiente',
              'apoderado_nombre': 'Rodrigo Pérez Lillo',
              'apoderado_telefono': '+56 9 5555 0101',
              'apoderado_correo': 'rodrigo.perez@correo.cl',
            },
            {
              'inscripcion_id': 'i2',
              'alumna_id': 'a2',
              'nombres': 'Elena',
              'apellidos': 'Otra',
              'instancia_id': 'inst-1',
              'sede_id': 's1',
              'fecha_inscripcion': '2026-11-21',
              'sesiones_transcurridas': 2,
              'tratamiento_datos': 'no_otorgada',
            },
          ]),
        ),
      );
      final lista = await repo.consentimientosPendientes();
      expect(pedidos.single.url.path, endsWith('/rpc/consentimientos_pendientes'));
      final josefa = lista.first;
      expect(
        (josefa.alumnaNombre, josefa.sesionesTranscurridas, josefa.noOtorgada, josefa.apoderadoTelefono),
        ('Josefa Pérez Rojas', 3, false, '+56 9 5555 0101'),
      );
      expect(josefa.resumen, 'Sin respuesta del apoderado · 3 sesiones desde su inscripción');
      expect(lista.last.noOtorgada, isTrue);
      expect(lista.last.resumen, startsWith('Autorización no otorgada'));
      expect(lista.last.seccion, 1);
    });

    testWidgets('la vista lista las pendientes con la nota de quién registra la autorización', (tester) async {
      final repo = FakeAlertasRepository(
        consentimientos: [
          FakeAlertasRepository.consentimientoDemo(alumnaNombre: 'Elena Otra', sesiones: 2, tratamientoDatos: 'no_otorgada'),
          FakeAlertasRepository.consentimientoDemo(),
        ],
      );
      await abrir(tester, Scaffold(body: ConsentimientosPendientesView(repository: repo)));
      expect(find.byType(NotaConsentimientosPendientes), findsOneWidget);
      expect(find.byType(TarjetaConsentimientoPendiente), findsNWidgets(2));
      // La que lleva más sesiones va primero
      expect(
        tester.getTopLeft(find.text('Josefa Pérez Rojas')).dy,
        lessThan(tester.getTopLeft(find.text('Elena Otra')).dy),
      );
      expect(find.textContaining('Rodrigo Pérez Lillo · +56 9 5555 0101'), findsNWidgets(2));
      expect(find.textContaining('Autorización no otorgada'), findsOneWidget);
    });

    testWidgets('sin pendientes lo celebra y sin conexión lo explica', (tester) async {
      final repo = FakeAlertasRepository();
      await abrir(tester, Scaffold(body: ConsentimientosPendientesView(repository: repo)));
      expect(find.text('Todas las alumnas de tu sede tienen la autorización de datos al día.'), findsOneWidget);

      repo.sinConexion = true;
      await abrir(tester, Scaffold(body: ConsentimientosPendientesView(key: UniqueKey(), repository: repo)));
      expect(find.text('No pudimos cargar los pendientes. Revisa tu conexión.'), findsOneWidget);
    });

    testWidgets('Gestión las ve en su inicio y abre la lista completa', (tester) async {
      final clase = FakeClaseRepository(perfilId: 'perfil-camila');
      addTearDown(clase.cerrar);
      final alertas = FakeAlertasRepository(consentimientos: [FakeAlertasRepository.consentimientoDemo()]);
      final menu = RegistroAccesos();
      await abrir(
        tester,
        GestionMobileScreen(
          clase: clase,
          sesion: SesionesDemo.gestion,
          justificativos: FakeJustificativosRepository(clase: clase),
          evidencias: FakeEvidenciasRepository(),
          roles: FakeRolesRepository(perfilId: 'perfil-camila'),
          alertas: alertas,
          accesos: menu,
        ),
        tamano: const Size(420, 3200),
      );
      expect(find.text('Consentimientos pendientes'), findsOneWidget);
      // El menú ☰ también la cuenta, en la familia Alumnas
      final alumnas = menu.secciones.firstWhere((s) => s.titulo == 'Alumnas');
      expect(alumnas.accesos.firstWhere((a) => a.titulo == 'Consentimientos pendientes').pendientes, 1);
      expect(find.text('Josefa Pérez Rojas'), findsOneWidget);

      await tester.tap(find.text('Ver los pendientes'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Consentimientos pendientes'), findsOneWidget);
      expect(find.byType(TarjetaConsentimientoPendiente), findsOneWidget);
    });

    testWidgets('sin pendientes la sección no aparece en el inicio', (tester) async {
      final clase = FakeClaseRepository(perfilId: 'perfil-camila');
      addTearDown(clase.cerrar);
      await abrir(
        tester,
        GestionMobileScreen(clase: clase, sesion: SesionesDemo.gestion, alertas: FakeAlertasRepository()),
        tamano: const Size(420, 3200),
      );
      expect(find.text('Consentimientos pendientes'), findsNothing);
    });
  });

  group('RF-14 · Historial del portal de la alumna', () {
    Map<String, dynamic> seccion(String id, String estado, {bool soloLectura = true}) => {
      'inscripcion': {
        'id': 'insc-$id',
        'estado': estado,
        'fecha_retiro': estado == 'retirada' ? '2026-10-01' : null,
        'periodo_cerrado': soloLectura,
        'solo_lectura': soloLectura,
      },
      'curso': {
        'instancia_id': id,
        'codigo': 'WEB',
        'nombre': 'Desarrollo Web Inicial',
        'periodo': '2025-2',
        'seccion': 1,
        'sede_nombre': 'Sede Beauchef',
      },
      'sesiones': [
        {'id': '$id-1', 'numero_sesion': 1, 'fecha': '2025-09-06', 'estado': 'realizada', 'asistencia': 'presente'},
        {'id': '$id-2', 'numero_sesion': 2, 'fecha': '2025-09-13', 'estado': 'realizada', 'asistencia': null},
        {'id': '$id-3', 'numero_sesion': 3, 'fecha': '2025-09-20', 'estado': 'suspendida'},
      ],
      'asistencia': {'realizadas': 2, 'presentes': 1, 'asistidas': 1, 'porcentaje': 50.0, 'umbral': 80, 'total_clases': 2},
      'ejercicios': {'total': 12, 'hitos': 0},
      'podios': {'primero': 0, 'segundo': 1, 'tercero': 0},
    };

    test('el portal trae el historial en solo lectura con su porcentaje final (A4)', () {
      final p = MapeoPortal.portal({
        'alumna': {'id': 'a1', 'nombres': 'Valentina', 'apellidos': 'Soto', 'rut': '1-9'},
        'apoderado': {'nombre': 'Marcela', 'telefono': '1'},
        'hoy': '2026-12-05',
        ...seccion('inst-actual', 'activa', soloLectura: false),
        'historial': [seccion('inst-web', 'egresada'), seccion('inst-retirada', 'retirada')],
      });
      expect(p.soloLectura, isFalse);
      expect(p.historial, hasLength(2));
      expect(p.historial.last.fechaRetiro, DateTime(2026, 10, 1));
      final h = p.historial.first;
      expect(
        (h.curso.id, h.inscripcionEstado, h.soloLectura, h.periodoCerrado, h.periodo),
        ('inst-web', 'egresada', true, true, '2025-2 · Sede Beauchef'),
      );
      expect((h.asistencia.porcentaje, h.asistencia.realizadas, h.ejercicios, h.podiosSegundo), (50.0, 2, 12, 1));
      expect(h.estadoDe(h.sesiones[0]), EstadoAsistencia.presente);
      expect(h.estadoDe(h.sesiones[1]), EstadoAsistencia.ausente, reason: 'realizada sin registro cuenta como ausente');
      expect(h.estadoDe(h.sesiones[2]), EstadoAsistencia.pendiente);
    });

    test('la retirada abre en solo lectura y sin cursos anteriores no hay historial (E2, E3)', () {
      final p = MapeoPortal.portal({
        'alumna': {'id': 'a2', 'nombres': 'Berta', 'apellidos': 'Retirada', 'rut': '2-7'},
        'apoderado': {'nombre': 'Rosa', 'telefono': '2'},
        ...seccion('inst-actual', 'retirada'),
        'historial': [],
      });
      expect((p.inscripcionEstado, p.soloLectura), ('retirada', true));
      expect(p.historial, isEmpty);
      // El portal de antes de la migración 26 (sin historial) sigue funcionando
      final antiguo = MapeoPortal.portal({
        'alumna': {'id': 'a3', 'nombres': 'Ana', 'apellidos': 'Sin Curso', 'rut': '1-9'},
        'apoderado': {'nombre': 'Apoderada', 'telefono': '1'},
        'inscripcion': null,
      });
      expect(antiguo.historial, isEmpty);
      expect(antiguo.soloLectura, isFalse);
    });

    testWidgets('sin cursos anteriores el portal no muestra el historial (E3)', (tester) async {
      await abrir(tester, PortalAlumnaScreen(repository: FakePortalRepository()));
      expect(find.text('Mis cursos anteriores'), findsNothing);
      expect(find.text('Justificar Falta'), findsOneWidget);
    });

    testWidgets('el historial abre cada curso anterior con su asistencia y su participación (A4)', (tester) async {
      final repo = FakePortalRepository(
        valor: FakePortalRepository.portalDemo(historial: [FakePortalRepository.cursoAnteriorDemo()]),
      );
      await abrir(tester, PortalAlumnaScreen(repository: repo), tamano: const Size(420, 3000));
      expect(find.text('Mis cursos anteriores'), findsOneWidget);
      expect(find.text('2025-2 · Sede Beauchef · Egresada'), findsOneWidget);
      expect(find.text('75.0%'), findsOneWidget);

      await tester.tap(find.text('Desarrollo Web Inicial'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Desarrollo Web Inicial'), findsOneWidget);
      expect(find.textContaining('en solo lectura'), findsOneWidget);
      expect(find.text('Asistencia final'), findsOneWidget);
      expect(find.text('3 de 4 clases · meta 80%'), findsOneWidget);
      expect(find.textContaining('12 ejercicios'), findsOneWidget);
      expect(find.text('Clases del curso'), findsOneWidget);
      expect(find.text('Clase web 3'), findsOneWidget);
      // Solo lectura: no se justifica una falta de un curso anterior
      expect(find.text('Justificar Falta'), findsNothing);
    });

    testWidgets('con la matrícula retirada el portal es de solo lectura (E2)', (tester) async {
      final repo = FakePortalRepository(
        valor: FakePortalRepository.portalDemo(inscripcionEstado: 'retirada', soloLectura: true),
      );
      await abrir(tester, PortalAlumnaScreen(repository: repo));
      expect(find.textContaining('Tu inscripción en este curso está retirada'), findsOneWidget);
      expect(find.text('Justificar Falta'), findsNothing);
      expect(find.text('Mi Asistencia Acumulada'), findsOneWidget);
    });
  });

  group('RF-24 · Tutora designada para la asistencia del equipo', () {
    test('el rol del catálogo lleva si pasa la lista de tutoras', () {
      final rol = MapeoRoles.rol({'id': 'r1', 'nombre': 'Foto y Asistencia', 'pasa_lista_tutoras': true});
      expect(rol.pasaListaTutoras, isTrue);
      expect(MapeoRoles.filaRol(rol)['pasa_lista_tutoras'], isTrue);
      expect(rol.copyWith(pasaListaTutoras: false).pasaListaTutoras, isFalse);
      expect(MapeoRoles.rol({'id': 'r2', 'nombre': 'Recepción'}).pasaListaTutoras, isFalse);
    });

    testWidgets('designada en la clase de hoy, pasa la lista del equipo desde su inicio', (tester) async {
      final clase = FakeClaseRepository();
      addTearDown(clase.cerrar);
      final roles = FakeRolesRepository()..asignar('clase-4', 'perfil-daniela', ['rol-foto']);
      final menu = RegistroAccesos();
      await abrir(tester, TutoraMobileScreen(clase: clase, sesion: SesionesDemo.tutora, roles: roles, accesos: menu));

      expect(find.byKey(const ValueKey('tarjeta-lista-tutoras')), findsOneWidget);
      // En el menú ☰, dentro de la clase de hoy
      final claseDeHoy = menu.secciones.firstWhere((s) => s.titulo == 'La clase de hoy');
      expect(claseDeHoy.accesos.map((a) => a.titulo), contains('Asistencia de tutoras'));

      await tester.tap(find.text('Hoy pasas la lista de tutoras'));
      await tester.pumpAndSettle();
      expect(find.text('Clase actual'), findsOneWidget);
      expect(find.text('3 Presentes'), findsOneWidget);
      await tester.tap(find.text('Presente').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar Asistencia de Tutoras'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Asistencia de tutoras guardada: 2 de 3 presentes'), findsOneWidget);

      // En una clase en que no está designada, la lista es de solo lectura
      await tester.pump(const Duration(seconds: 8));
      await tester.tap(find.byTooltip('Semana anterior'));
      await tester.pumpAndSettle();
      expect(find.text('Historial · solo lectura'), findsOneWidget);
      expect(find.textContaining('no estás designada'), findsOneWidget);
      expect(find.text('Corregir lista'), findsNothing);
    });

    testWidgets('sin el rol designado no ve la lista de tutoras', (tester) async {
      final clase = FakeClaseRepository();
      addTearDown(clase.cerrar);
      final roles = FakeRolesRepository()..asignar('clase-4', 'perfil-daniela', ['rol-presentar']);
      final menu = RegistroAccesos();
      await abrir(tester, TutoraMobileScreen(clase: clase, sesion: SesionesDemo.tutora, roles: roles, accesos: menu));

      expect(find.byKey(const ValueKey('tarjeta-lista-tutoras')), findsNothing);
      expect(accionesDelMenu(menu), isNot(contains('Asistencia de tutoras')));
    });

    test('un rol nuevo conserva si pasa la lista de tutoras', () async {
      final roles = FakeRolesRepository();
      final creado = await roles.crearRol(const RolTarea(id: '', nombre: 'Lista del equipo', pasaListaTutoras: true));
      expect(creado.valor?.pasaListaTutoras, isTrue);
    });
  });
}
