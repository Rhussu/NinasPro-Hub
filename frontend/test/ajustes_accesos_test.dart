import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/models/hub_models.dart' show Curso;
import 'package:ninas_pro_hub/models/sesion_usuario.dart';
import 'package:ninas_pro_hub/repositories/justificativos_repository.dart';
import 'package:ninas_pro_hub/screens/ajustes/accesos_rol.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_widgets.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_exportar_view.dart';
import 'package:ninas_pro_hub/screens/directorio/directorio_auditoria_view.dart';
import 'package:ninas_pro_hub/screens/hub_shell_screen.dart';
import 'package:ninas_pro_hub/screens/tutora/inicio_tutora_widgets.dart';
import 'package:ninas_pro_hub/widgets/ninaspro_recursos_curso.dart';

import 'fakes/fake_alertas_repository.dart';
import 'fakes/fake_alumnas_repository.dart';
import 'fakes/fake_auth_service.dart';
import 'fakes/fake_catalogo_repository.dart';
import 'fakes/fake_clase_repository.dart';
import 'fakes/fake_evidencias_repository.dart';
import 'fakes/fake_justificativos_repository.dart';
import 'fakes/fake_portal_repository.dart';
import 'fakes/fake_reportes_repository.dart';
import 'fakes/fake_roles_repository.dart';
import 'fakes/fake_voluntariado_repository.dart';

/// Ajustes y el menú ☰ como acceso a todo lo de cada perfil (PR 8): cada
/// entrada abre la misma vista que su tarjeta o su acción del menú, y un rol no
/// ve lo de otro.
void main() {
  late FakeClaseRepository clase;
  late FakeJustificativosRepository justificativos;

  setUp(() {
    clase = FakeClaseRepository();
    justificativos = FakeJustificativosRepository(clase: clase);
  });

  tearDown(() => clase.cerrar());

  Future<void> abrirShell(
    WidgetTester tester,
    SesionUsuario sesion, {
    Size tamano = const Size(420, 2600),
    bool conectado = true,
  }) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final catalogo = FakeCatalogoRepository(instancias: [clase.curso], sesiones: {clase.curso.id: clase.listaSesiones});
    await tester.pumpWidget(
      MaterialApp(
        theme: NinasProTheme.light,
        home: HubShellScreen(
          sesion: sesion,
          themeNotifier: ValueNotifier(ThemeMode.light),
          claseRepository: clase,
          justificativosRepository: justificativos,
          evidenciasRepository: FakeEvidenciasRepository(),
          alertasRepository: FakeAlertasRepository(),
          portalRepository: FakePortalRepository(),
          reportesRepository: FakeReportesRepository(),
          alumnasRepository: FakeAlumnasRepository(),
          rolesRepository: conectado ? FakeRolesRepository(perfilId: sesion.perfilId) : null,
          voluntariadoRepository: conectado ? FakeVoluntariadoRepository() : null,
          catalogoRepository: conectado ? catalogo : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> abrirAjustes(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
  }

  // La lista de Ajustes es la última que se dibuja (la consola de la Directiva tiene su propio menú)
  Finder listaAjustes() => find.byType(Scrollable).last;

  // Una entrada de Ajustes (no el menú lateral ni otra parte de la pantalla)
  Finder entrada(String titulo) => find.descendant(of: find.byType(ListTile), matching: find.text(titulo));

  Future<void> tocar(WidgetTester tester, String titulo) async {
    await tester.scrollUntilVisible(entrada(titulo), 200, scrollable: listaAjustes());
    await tester.tap(entrada(titulo));
    await tester.pumpAndSettle();
  }

  // Abre la entrada, comprueba su vista y vuelve a Ajustes
  Future<void> abrirYVolver(WidgetTester tester, String titulo, Finder vista) async {
    await tocar(tester, titulo);
    expect(vista, findsWidgets, reason: 'la entrada "$titulo" abre su vista');
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  // Cierra una hoja inferior tocando fuera de ella
  Future<void> cerrarHoja(WidgetTester tester) async {
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
  }

  Finder barra(String titulo) => find.widgetWithText(AppBar, titulo);

  /// Las secciones aparecen en este orden
  void enOrden(WidgetTester tester, List<String> titulos) {
    final ys = [for (final t in titulos) tester.getTopLeft(find.text(t)).dy];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: '${titulos[i - 1]} va antes que ${titulos[i]}');
    }
  }

  /// Abre el menú ☰ de la barra superior
  Future<void> abrirMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Menú de acciones'));
    await tester.pumpAndSettle();
  }

  // Una acción del menú ☰ (fila con su nombre dentro del menú)
  // (solo los Text: el buscador también muestra el texto que se escribe)
  Finder accionMenu(String titulo) => find.descendant(
    of: find.byKey(const ValueKey('menu-acciones')),
    matching: find.byWidgetPredicate((w) => w is Text && w.data == titulo),
  );

  Finder buscadorMenu() =>
      find.descendant(of: find.byKey(const ValueKey('menu-acciones')), matching: find.byType(TextField));

  /// Abre el menú ☰ (si está cerrado), busca la acción por su nombre y la toca
  Future<void> tocarMenu(WidgetTester tester, String titulo) async {
    if (find.byKey(const ValueKey('menu-acciones')).evaluate().isEmpty) await abrirMenu(tester);
    await tester.enterText(buscadorMenu(), titulo);
    await tester.pumpAndSettle();
    await tester.tap(accionMenu(titulo));
    await tester.pumpAndSettle();
  }

  // Abre la acción desde el menú, comprueba su vista y vuelve al inicio
  Future<void> abrirYVolverMenu(WidgetTester tester, String titulo, Finder vista) async {
    await tocarMenu(tester, titulo);
    expect(vista, findsWidgets, reason: 'la acción "$titulo" abre su vista');
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  /// Las familias del menú ☰ aparecen en este orden
  void familiasEnOrden(WidgetTester tester, List<String> titulos) {
    final ys = [for (final t in titulos) tester.getTopLeft(accionMenu(t)).dy];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: '${titulos[i - 1]} va antes que ${titulos[i]}');
    }
  }

  /// Ajustes de Gestión y Tutora: el perfil, la apariencia y la cuenta, sin acciones
  void ajustesSinAcciones(WidgetTester tester, List<String> acciones) {
    for (final accion in acciones) {
      expect(find.text(accion), findsNothing, reason: 'Ajustes ya no lista $accion: está en el menú ☰');
    }
  }

  group('RegistroAccesos', () {
    test('entrega las secciones de quien se registró y avisa los cambios', () {
      final registro = RegistroAccesos();
      expect(registro.secciones, isEmpty);
      var avisos = 0;
      registro.addListener(() => avisos++);
      List<SeccionAccesos> construir() => const [
        SeccionAccesos('La clase de hoy', [AccesoRol(icono: Icons.fact_check_rounded, titulo: 'Asistencia')]),
      ];
      registro.registrar(construir);
      expect(registro.secciones.single.accesos.single.titulo, 'Asistencia');
      registro.avisar();
      expect(avisos, 1);
      // Solo retira quien se registró
      registro.retirar(() => const []);
      expect(registro.secciones, hasLength(1));
      registro.retirar(construir);
      expect(registro.secciones, isEmpty);
      registro.dispose();
    });

    test('suma lo pendiente de cada acción, de su familia y del rol (el número del ☰)', () {
      final registro = RegistroAccesos()
        ..registrar(() => const [
          SeccionAccesos('La clase de hoy', [
            AccesoRol(icono: Icons.fact_check_rounded, titulo: 'Pasar lista', pendientes: 1),
            AccesoRol(icono: Icons.code_rounded, titulo: 'Ejercicios'),
          ]),
          SeccionAccesos('Alumnas', icono: Icons.school_rounded, resumen: 'Justificativos y alertas', [
            AccesoRol(icono: Icons.assignment_turned_in_rounded, titulo: 'Justificativos', pendientes: 3),
            AccesoRol(icono: Icons.notifications_active_rounded, titulo: 'Alertas de deserción', pendientes: 1),
          ]),
        ]);
      expect(registro.secciones.map((s) => s.pendientes), [1, 4]);
      expect(registro.pendientes, 5);
      expect(registro.secciones.last.icono, Icons.school_rounded);
      registro.dispose();
    });
  });

  group('Tutora', () {
    testWidgets('el inicio conserva sus tarjetas, Ajustes queda para la cuenta y las acciones están en el menú ☰', (tester) async {
      await abrirShell(tester, SesionesDemo.tutora);

      // La pantalla principal de siempre, sin el ⚡
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(TarjetaPresentesClase), findsOneWidget);
      expect(find.byType(TarjetaMiAsistencia), findsOneWidget);
      expect(find.byType(TarjetaMisRoles), findsOneWidget);
      expect(find.byType(NinasProRecursosCursoCard), findsOneWidget);

      // Ajustes: solo perfil, apariencia y cuenta
      await abrirAjustes(tester);
      enOrden(tester, ['MI PERFIL', 'APARIENCIA', 'CUENTA']);
      ajustesSinAcciones(tester, ['LA CLASE DE HOY', 'MI TRABAJO COMO TUTORA', 'Pasar lista', 'Podio Kahoot', 'Cronograma']);
      expect(find.widgetWithText(ListTile, 'Curso'), findsOneWidget); // el de Mi perfil
      await tester.pageBack();
      await tester.pumpAndSettle();

      // El menú ☰: las acciones del ⚡ y las que estaban en Ajustes, por familia
      await abrirMenu(tester);
      familiasEnOrden(tester, ['La clase de hoy', 'Mi curso', 'Mi trabajo como tutora']);
      for (final familia in ['Mi curso', 'Mi trabajo como tutora']) {
        await tester.tap(accionMenu(familia));
        await tester.pumpAndSettle();
      }
      for (final accion in [
        'Pasar lista',
        'Ejercicios',
        'Fotos',
        'Podio Kahoot',
        'Cronograma',
        'Planificación del curso',
        'Recursos del curso',
        'Mi asistencia',
        'Roles de la clase',
      ]) {
        expect(accionMenu(accion), findsOneWidget, reason: 'falta la acción $accion');
      }
      // Con un solo curso no se elige curso
      expect(accionMenu('Curso'), findsNothing);
      // La tutora no ve lo de Gestión ni de la Directiva
      for (final ajena in [
        'Alumnas',
        'Justificativos',
        'Alertas de deserción',
        'Asistencia de tutoras',
        'Calendario de clases',
        'Exportar reportes',
        'Auditoría',
      ]) {
        expect(accionMenu(ajena), findsNothing, reason: 'la tutora no ve $ajena');
      }
    });

    testWidgets('cada acción del menú ☰ abre la misma vista que su tarjeta', (tester) async {
      await abrirShell(tester, SesionesDemo.tutora);

      await abrirYVolverMenu(tester, 'Pasar lista', find.text('Guardar Asistencia de la Clase'));
      await abrirYVolverMenu(tester, 'Ejercicios', barra('Ejercicios'));
      await abrirYVolverMenu(tester, 'Fotos', barra('Fotos'));
      await abrirYVolverMenu(tester, 'Mi asistencia', barra('Mi Asistencia'));
      await abrirYVolverMenu(tester, 'Roles de la clase', barra('Roles del equipo'));
      await abrirYVolverMenu(tester, 'Recursos del curso', barra('Recursos del curso'));

      // El cronograma, en solo lectura
      await tocarMenu(tester, 'Cronograma');
      expect(barra('Cronograma'), findsOneWidget);
      expect(find.text('Sesión especial'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Podio Kahoot: el mismo aviso de siempre sin pase de lista
      await tocarMenu(tester, 'Podio Kahoot');
      expect(find.textContaining('Guarda primero el pase de lista'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('con más de un curso elige el curso desde el menú ☰ y la acción se actualiza', (tester) async {
      clase = FakeClaseRepository(
        otrosCursos: [
          const Curso(
            id: 'inst-web',
            codigo: 'DWI-2026-S2-VALPO',
            nombre: 'Desarrollo Web Inicial',
            sedeId: 'sede-valpo',
            sedeNombre: 'Sede Valparaíso',
            anio: 2026,
            semestre: 2,
            totalSesiones: 10,
          ),
        ],
      );
      await abrirShell(tester, SesionesDemo.tutora);
      await abrirMenu(tester);

      // El curso con su sede y, al final, su período (año-semestre)
      final pcb = etiquetaCursoClase(clase.curso);
      expect(pcb, startsWith('Programación Competitiva Básica (Python) · Sede Beauchef · 20'));
      expect(accionMenu(pcb), findsOneWidget);
      await tester.tap(accionMenu('Curso'));
      await tester.pumpAndSettle();
      expect(find.text('Elige el curso'), findsOneWidget);
      await tester.tap(find.text('Desarrollo Web Inicial · Sede Valparaíso · 2026-2'));
      await tester.pumpAndSettle();
      // La pantalla principal cambió de curso y el menú lo muestra al volver a abrirse
      await abrirMenu(tester);
      expect(accionMenu('Desarrollo Web Inicial · Sede Valparaíso · 2026-2'), findsOneWidget);
      expect(accionMenu(pcb), findsNothing);
    });

    testWidgets('sin conexión la acción se explica en vez de esconderse', (tester) async {
      await abrirShell(tester, SesionesDemo.tutora, conectado: false);
      await abrirMenu(tester);
      await tester.tap(accionMenu('Mi curso'));
      await tester.pumpAndSettle();

      final cronograma = find.ancestor(of: accionMenu('Cronograma'), matching: find.byType(InkWell)).first;
      expect(
        find.descendant(of: cronograma, matching: find.text('Necesita la conexión con la base de datos.')),
        findsOneWidget,
      );
      await tester.tap(accionMenu('Cronograma'));
      await tester.pumpAndSettle();
      expect(barra('Cronograma'), findsNothing);
      expect(accionMenu('Mi trabajo como tutora'), findsOneWidget, reason: 'el menú sigue abierto');
    });
  });

  group('Equipo de Gestión', () {
    setUp(() {
      clase = FakeClaseRepository(perfilId: 'perfil-camila');
      justificativos = FakeJustificativosRepository(clase: clase);
    });

    testWidgets('el inicio conserva sus secciones, Ajustes queda para la cuenta y las acciones están en el menú ☰', (tester) async {
      await abrirShell(tester, SesionesDemo.gestion);

      // Secciones de siempre en la pantalla principal: justificativos, evidencias y alertas
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Justificativos'), findsOneWidget);
      expect(find.text('Evidencias pendientes (> 48 h)'), findsOneWidget);
      expect(find.text('Alertas de deserción'), findsOneWidget);

      await abrirAjustes(tester);
      enOrden(tester, ['MI PERFIL', 'CUENTA']);
      ajustesSinAcciones(tester, ['LA CLASE DE HOY', 'GESTIÓN DE LA SEDE', 'Calendario de clases', 'Exportar reportes', 'Auditoría']);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await abrirMenu(tester);
      familiasEnOrden(tester, ['La clase de hoy', 'Alumnas', 'Equipo de tutoras', 'Sede y reportes']);
      for (final familia in ['Alumnas', 'Equipo de tutoras', 'Sede y reportes']) {
        await tester.scrollUntilVisible(accionMenu(familia), 150, scrollable: find.descendant(of: find.byKey(const ValueKey('menu-acciones')), matching: find.byType(Scrollable)).first);
        await tester.tap(accionMenu(familia));
        await tester.pumpAndSettle();
      }
      for (final accion in [
        // Las del ⚡
        'Ingresar justificativo',
        'Roles de la clase',
        'Asistencia de tutoras',
        'Podio Kahoot',
        'Fotos',
        'Ejercicios',
        'Pasar lista',
        // Las que estaban en Ajustes
        'Justificativos',
        'Evidencias pendientes (> 48 h)',
        'Alertas de deserción',
        'Calendario de clases',
        'Voluntariado de la sede',
        'Exportar reportes',
        'Auditoría',
        'Mi asistencia',
        'Recursos del curso',
      ]) {
        expect(accionMenu(accion), findsOneWidget, reason: 'falta la acción $accion');
      }
      expect(accionMenu('1 por contactar'), findsOneWidget);
      // RF-11/RF-12: exportar y consultar auditoría de la sede, sin administrar alumnas.
      for (final ajena in ['Accesos', 'Nómina de alumnas', 'Gestión en todas las sedes']) {
        expect(find.text(ajena), findsNothing, reason: 'Gestión no ve $ajena');
      }
    });

    testWidgets('Gestión con varias sedes elige una para exportar', (tester) async {
      const sesion = SesionUsuario(
        perfilId: 'perfil-camila',
        rol: RolUsuario.equipoGestion,
        nombres: 'Camila',
        apellidos: 'Sepúlveda',
        correo: 'camila.sepulveda@ninaspro.cl',
        sedes: [
          SedeAsignada(id: 'sede-beauchef', nombre: 'Sede Beauchef'),
          SedeAsignada(id: 'sede-sj', nombre: 'Sede San Joaquín'),
        ],
      );
      await abrirShell(tester, sesion);
      await tocarMenu(tester, 'Exportar reportes');
      expect(find.text('Elige la sede'), findsOneWidget);
      await tester.tap(find.widgetWithText(SimpleDialogOption, 'Sede San Joaquín'));
      await tester.pumpAndSettle();
      final vista = tester.widget<DirectorioExportarView>(find.byType(DirectorioExportarView));
      expect(vista.sedeFijaId, 'sede-sj');
    });

    testWidgets('cada acción del menú ☰ abre la misma vista de Gestión', (tester) async {
      await abrirShell(tester, SesionesDemo.gestion);

      await abrirYVolverMenu(tester, 'Pasar lista', find.text('Guardar Asistencia de la Clase'));
      await abrirYVolverMenu(tester, 'Asistencia de tutoras', find.text('Guardar Asistencia de Tutoras'));
      await abrirYVolverMenu(tester, 'Roles de la clase', barra('Roles de Tutoras'));
      await abrirYVolverMenu(tester, 'Alertas de deserción', find.text('Florencia Muñoz Tapia'));
      await abrirYVolverMenu(
        tester,
        'Evidencias pendientes (> 48 h)',
        find.text('Todas las clases realizadas tienen su foto de evidencia.'),
      );
      await abrirYVolverMenu(tester, 'Calendario de clases', barra('Calendario de clases'));
      await abrirYVolverMenu(tester, 'Mi asistencia', barra('Mi Asistencia'));

      await tocarMenu(tester, 'Exportar reportes');
      expect(barra('Exportar reportes'), findsOneWidget);
      final vista = tester.widget<DirectorioExportarView>(find.byType(DirectorioExportarView));
      expect(vista.sedeFijaId, SesionesDemo.gestion.sedePrincipal!.id);
      expect(vista.permiteNomina, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tocarMenu(tester, 'Auditoría');
      expect(barra('Auditoría'), findsOneWidget);
      expect(tester.widget<DirectorioAuditoriaView>(find.byType(DirectorioAuditoriaView)).soloSedesAsignadas, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // La bandeja completa, con sus filtros y el botón para ingresar el aviso de una apoderada
      await tocarMenu(tester, 'Justificativos');
      expect(barra('Justificativos'), findsOneWidget);
      expect(find.text('Pendientes (0)'), findsOneWidget);
      expect(find.text('Todas las sedes'), findsNothing, reason: 'Gestión ve una sola sede');
      await tester.tap(find.widgetWithText(FilledButton, 'Ingresar justificativo'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresar Justificativo'), findsOneWidget);
      await cerrarHoja(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // El voluntariado de su sede: puede asignar cursos (RF-1), sin crear/importar/exportar fichas
      await tocarMenu(tester, 'Voluntariado de la sede');
      expect(barra('Voluntariado'), findsOneWidget);
      for (final accion in ['Carga masiva', 'Nueva voluntaria', 'Exportar']) {
        expect(find.text(accion), findsNothing, reason: 'Gestión no ve $accion en el voluntariado');
      }
    });
  });

  group('Alumna', () {
    testWidgets('Ajustes llega a todo su portal y no ve lo de las tutoras', (tester) async {
      justificativos.clases.addAll([claseJustificable(3, asistencia: EstadoAsistencia.ausente), claseJustificable(4)]);
      await abrirShell(tester, SesionesDemo.alumna);
      expect(find.text('Justificar Falta'), findsOneWidget);

      await abrirAjustes(tester);
      enOrden(tester, ['MI ASISTENCIA', 'MI PROGRESO', 'MI CURSO', 'MI PERFIL', 'APODERADO/A', 'CUENTA']);
      expect(find.text('Exportar reportes'), findsNothing);
      expect(find.text('Auditoría'), findsNothing);
      for (final ajena in ['LA CLASE DE HOY', 'Asistencia de tutoras', 'Justificativos', 'Roles de la clase']) {
        expect(find.text(ajena), findsNothing, reason: 'la alumna no ve $ajena');
      }

      await tocar(tester, 'Asistencia y cronograma');
      expect(barra('Mi asistencia'), findsOneWidget);
      expect(find.text('Mi Asistencia Acumulada'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Cronograma de Clases (Sábados)'), 200, scrollable: listaAjustes());
      expect(find.text('Cronograma de Clases (Sábados)'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await abrirYVolver(tester, 'Mis justificativos', find.text('Mis Justificativos'));
      await abrirYVolver(tester, 'Recursos del curso', find.text('Google Classroom'));

      // Las mismas hojas que sus tarjetas y el botón del portal
      await tocar(tester, 'Mis ejercicios');
      expect(find.text('Recuperación por Ejercicios'), findsOneWidget);
      await cerrarHoja(tester);
      await tocar(tester, 'Mis podios Kahoot');
      expect(find.text('Historial de Podios Kahoot'), findsOneWidget);
      await cerrarHoja(tester);
      await tocar(tester, 'Justificar falta');
      expect(find.text('Justificar Inasistencia'), findsOneWidget);
      await cerrarHoja(tester);
      expect(find.text('MI ASISTENCIA'), findsOneWidget);
    });
  });

  group('Directiva', () {
    const tamanoEscritorio = Size(1280, 2200);

    JustificativoDetalle justificativo(String id, String alumna, String sede) => JustificativoDetalle(
      id: id,
      claseId: 'clase-3',
      inscripcionId: 'insc-$id',
      alumnaId: 'alumna-$id',
      alumnaNombre: alumna,
      alumnaRut: '',
      numeroSesion: 3,
      claseFecha: DateTime(2026, 11, 14),
      cursoNombre: 'Programación Competitiva Básica (Python)',
      sedeNombre: sede,
      motivo: MotivoJustificativo.salud,
      explicacion: 'Estuvo con fiebre.',
      estado: EstadoJustificativo.pendiente,
      enviadoPorAlumna: true,
      creadoEn: DateTime(2026, 11, 14),
    );

    testWidgets('Ajustes llega a la consola, al catálogo y, aparte, a lo de Gestión en todas las sedes', (
      tester,
    ) async {
      await abrirShell(tester, SesionesDemo.directiva, tamano: tamanoEscritorio);
      await abrirAjustes(tester);

      enOrden(tester, [
        'CONSOLA',
        'ALUMNAS',
        'VOLUNTARIADO',
        'CATÁLOGO Y EQUIPO',
        'GESTIÓN EN TODAS LAS SEDES',
        'APARIENCIA',
      ]);
      // Cada sección del menú de la consola tiene su entrada
      for (final entrada in ['Dashboard', 'Exportar', 'Auditoría', 'Nómina de alumnas', 'Fichas del voluntariado']) {
        expect(find.widgetWithText(ListTile, entrada), findsOneWidget, reason: 'falta la entrada $entrada');
      }
      // La clase de hoy es de las tutoras
      expect(find.text('LA CLASE DE HOY'), findsNothing);
    });

    testWidgets('las entradas de la consola cierran Ajustes y abren la sección con su acción', (tester) async {
      await abrirShell(tester, SesionesDemo.directiva, tamano: tamanoEscritorio);

      await abrirAjustes(tester);
      await tocar(tester, 'Carga masiva de alumnas');
      expect(barra('Ajustes'), findsNothing);
      expect(find.text('Carga masiva de nómina'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Carga masiva'), findsWidgets, reason: 'queda en la nómina de alumnas');

      await abrirAjustes(tester);
      await tocar(tester, 'Nueva voluntaria');
      expect(find.widgetWithText(AlertDialog, 'Nueva voluntaria'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      await abrirAjustes(tester);
      await tocar(tester, 'Auditoría');
      expect(barra('Ajustes'), findsNothing);
      expect(find.text('Auditoría'), findsWidgets);
      expect(find.textContaining('Cambios, descargas'), findsNothing);

      // El catálogo cambia la sección del menú lateral de Ajustes
      await abrirAjustes(tester);
      await tocar(tester, 'Sedes');
      expect(find.text('Nueva sede'), findsOneWidget);
      final menu = tester.widget<DirectorioMenuLateral>(find.byType(DirectorioMenuLateral));
      expect(menu.opciones[menu.seleccionada].etiqueta, 'Sedes');
    });

    testWidgets('lo de Gestión parte en todas las sedes y se filtra dentro de la vista', (tester) async {
      justificativos.lista.addAll([
        justificativo('j1', 'Valentina Soto Morales', 'Sede Beauchef'),
        justificativo('j2', 'Isidora Fuentes Lagos', 'Sede Valparaíso'),
      ]);
      await abrirShell(tester, SesionesDemo.directiva, tamano: tamanoEscritorio);
      await abrirAjustes(tester);

      await tocar(tester, 'Justificativos');
      expect(barra('Justificativos'), findsOneWidget);
      expect(find.text('Pendientes (2)'), findsOneWidget);
      expect(find.textContaining('· Sede Valparaíso'), findsOneWidget, reason: 'cada justificativo muestra su sede');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Sede Valparaíso'));
      await tester.pumpAndSettle();
      expect(find.text('Pendientes (1)'), findsOneWidget);
      expect(find.text('Valentina Soto Morales'), findsNothing);
      expect(find.text('Isidora Fuentes Lagos'), findsOneWidget);
      // Ingresar el aviso de una apoderada: con un solo curso, va directo al formulario
      await tester.tap(find.widgetWithText(FilledButton, 'Ingresar justificativo'));
      await tester.pumpAndSettle();
      expect(find.text('Ingresar Justificativo'), findsOneWidget);
      await cerrarHoja(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await abrirYVolver(tester, 'Alertas de deserción', find.text('Florencia Muñoz Tapia'));

      await tocar(tester, 'Roles de la clase');
      expect(find.byType(SelectorCursoClase), findsOneWidget);
      expect(find.textContaining(etiquetaCursoClase(clase.curso)), findsOneWidget);
      expect(find.textContaining('tutoras con rol'), findsOneWidget);
    });
  });
  group('Menú ☰ de acciones', () {
    testWidgets('Gestión: familias desplegables, lo pendiente con número, búsqueda y la misma vista', (tester) async {
      clase = FakeClaseRepository(perfilId: 'perfil-camila');
      justificativos = FakeJustificativosRepository(clase: clase);
      await abrirShell(tester, SesionesDemo.gestion);

      // El ☰ muestra el total: el pase de lista de hoy y la alerta de deserción
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.descendant(of: find.byTooltip('Menú de acciones'), matching: find.text('2')), findsOneWidget);

      await abrirMenu(tester);
      // Parte abierta la clase de hoy; las demás familias se despliegan al tocarlas
      for (final familia in ['La clase de hoy', 'Alumnas', 'Equipo de tutoras', 'Sede y reportes']) {
        expect(accionMenu(familia), findsOneWidget, reason: 'falta la familia $familia');
      }
      expect(accionMenu('Pasar lista'), findsOneWidget);
      expect(accionMenu('Justificativos'), findsNothing);
      await tester.tap(accionMenu('Alumnas'));
      await tester.pumpAndSettle();
      expect(accionMenu('Justificativos'), findsOneWidget);
      expect(accionMenu('Alertas de deserción'), findsOneWidget);
      expect(accionMenu('Pasar lista'), findsOneWidget, reason: 'abrir una familia no cierra las otras');

      // Busca sin importar tildes ni mayúsculas, y nombra la familia de cada resultado
      final buscador = find.descendant(of: find.byKey(const ValueKey('menu-acciones')), matching: find.byType(TextField));
      await tester.enterText(buscador, 'AUDITORIA');
      await tester.pumpAndSettle();
      expect(accionMenu('Auditoría'), findsOneWidget);
      expect(accionMenu('Sede y reportes'), findsOneWidget);
      expect(accionMenu('Pasar lista'), findsNothing);

      // Tocar la acción cierra el menú y abre su vista
      await tester.tap(accionMenu('Auditoría'));
      await tester.pumpAndSettle();
      expect(barra('Auditoría'), findsOneWidget);
      expect(find.byKey(const ValueKey('menu-acciones')), findsNothing);
    });

    testWidgets('Tutora: su clase, su curso y su trabajo, sin lo de Gestión', (tester) async {
      await abrirShell(tester, SesionesDemo.tutora);
      // Solo espera el pase de lista de hoy
      expect(find.descendant(of: find.byTooltip('Menú de acciones'), matching: find.text('1')), findsOneWidget);

      await abrirMenu(tester);
      for (final familia in ['Mi curso', 'Mi trabajo como tutora']) {
        await tester.tap(accionMenu(familia));
        await tester.pumpAndSettle();
      }
      for (final accion in ['Pasar lista', 'Fotos', 'Podio Kahoot', 'Cronograma', 'Mi asistencia', 'Roles de la clase']) {
        expect(accionMenu(accion), findsOneWidget, reason: 'falta $accion');
      }
      for (final ajena in ['Alumnas', 'Justificativos', 'Asistencia de tutoras', 'Exportar reportes']) {
        expect(accionMenu(ajena), findsNothing, reason: 'la tutora no ve $ajena');
      }

      await tester.tap(accionMenu('Pasar lista'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar Asistencia de la Clase'), findsOneWidget);
    });

    testWidgets('la Alumna no tiene menú ☰', (tester) async {
      await abrirShell(tester, SesionesDemo.alumna);
      expect(find.byTooltip('Menú de acciones'), findsNothing);
    });
  });
}
