import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninas_pro_hub/config/ninaspro_theme.dart';
import 'package:ninas_pro_hub/repositories/alertas_repository.dart';
import 'package:ninas_pro_hub/repositories/evidencias_repository.dart';
import 'package:ninas_pro_hub/repositories/justificativos_repository.dart';
import 'package:ninas_pro_hub/repositories/roles_repository.dart';
import 'package:ninas_pro_hub/screens/gestion/alertas_desercion_view.dart';
import 'package:ninas_pro_hub/screens/gestion/evidencias_pendientes_view.dart';
import 'package:ninas_pro_hub/screens/gestion/justificativos_gestion.dart';

import 'fakes/fake_alertas_repository.dart';
import 'fakes/fake_justificativos_repository.dart';

/// Evidencias pendientes por curso y «Recordar a» según el rol que toma la foto
/// (US-20, migración 20261208000001). El inicio de Gestión sigue al curso
/// elegido arriba: justificativos, evidencias, consentimientos y alertas.
void main() {
  Widget app(Widget child) => MaterialApp(theme: NinasProTheme.light, home: Scaffold(body: child));

  EvidenciaPendiente pendiente({String? tutoras, String? tema = 'Listas y diccionarios'}) => EvidenciaPendiente(
    claseId: 'c1',
    instanciaId: 'pcb-beauchef',
    cursoNombre: 'Programación Competitiva Básica (Python)',
    sedeNombre: 'Sede Beauchef',
    numeroSesion: 6,
    fecha: DateTime(2026, 11, 28),
    tema: tema,
    horasSinFoto: 223,
    tutoras: tutoras,
  );

  JustificativoDetalle justificativo(String id, String instanciaId, String sede) => JustificativoDetalle(
    id: id,
    claseId: 'clase-$id',
    inscripcionId: 'insc-$id',
    alumnaId: 'alumna-$id',
    alumnaNombre: 'Alumna $id',
    alumnaRut: '1-9',
    numeroSesion: 3,
    claseFecha: DateTime(2026, 11, 21),
    cursoNombre: 'Curso $instanciaId',
    sedeNombre: sede,
    instanciaId: instanciaId,
    motivo: MotivoJustificativo.otro,
    estado: EstadoJustificativo.pendiente,
    enviadoPorAlumna: true,
    creadoEn: DateTime(2026, 11, 20),
  );

  group('Datos con su curso', () {
    test('Las evidencias, los justificativos y las alertas leen la instancia del curso', () {
      final e = MapeoEvidencias.pendiente({
        'clase_id': 'c1',
        'instancia_curso_id': 'pcb-beauchef',
        'curso_nombre': 'PCB',
        'sede_nombre': 'Sede Beauchef',
        'numero_sesion': 6,
        'fecha': '2026-11-28',
        'horas_sin_foto': 223,
        'tutoras': null,
      });
      expect(e.instanciaId, 'pcb-beauchef');
      expect(e.tutoras, isNull);

      final a = MapeoAlertas.alerta({
        'id': 'a1',
        'inscripcion_id': 'i1',
        'alumna_id': 'al1',
        'instancia_curso_id': 'pcb-beauchef',
        'sede_id': 's1',
        'numero_sesion': 3,
        'clase_fecha': '2026-11-21',
        'inasistencias_consecutivas': 2,
        'created_at': '2026-11-22T12:00:00Z',
      });
      expect(a.instanciaId, 'pcb-beauchef');
    });

    test('El rol marca si toma la foto de evidencia y se guarda', () {
      final rol = MapeoRoles.rol({'id': 'r1', 'nombre': 'Foto y Asistencia', 'toma_foto_evidencia': true});
      expect(rol.tomaFotoEvidencia, isTrue);
      expect(MapeoRoles.filaRol(rol)['toma_foto_evidencia'], isTrue);
      expect(rol.copyWith(tomaFotoEvidencia: false).tomaFotoEvidencia, isFalse);
      expect(MapeoRoles.rol({'id': 'r2', 'nombre': 'Recepción'}).tomaFotoEvidencia, isFalse);
    });
  });

  group('Tarjeta de evidencia pendiente', () {
    testWidgets('Muestra la clase, el tema y a quién recordar, sin curso, sede ni demora', (tester) async {
      await tester.pumpWidget(app(TarjetaEvidenciaPendiente(evidencia: pendiente(tutoras: 'Valeria Troncoso Morales'))));
      expect(find.text('Clase #6 · 28/11/2026'), findsOneWidget);
      expect(find.text('Listas y diccionarios'), findsOneWidget);
      expect(find.text('Recordar a: Valeria Troncoso Morales'), findsOneWidget);
      expect(find.textContaining('Sede Beauchef'), findsNothing);
      expect(find.textContaining('Programación Competitiva'), findsNothing);
      expect(find.textContaining('Hace '), findsNothing);
    });

    testWidgets('Sin nadie con el rol de la foto no aparece «Recordar a»', (tester) async {
      await tester.pumpWidget(app(TarjetaEvidenciaPendiente(evidencia: pendiente(tema: null))));
      expect(find.text('Clase #6 · 28/11/2026'), findsOneWidget);
      expect(find.textContaining('Recordar a'), findsNothing);
    });

    testWidgets('Una clase de otro curso que el elegido muestra su curso y su sede', (tester) async {
      await tester.pumpWidget(app(TarjetaEvidenciaPendiente(evidencia: pendiente(), conCurso: true)));
      expect(find.text('Programación Competitiva Básica (Python) · Sede Beauchef'), findsOneWidget);
    });
  });

  group('Bandeja de justificativos del curso elegido', () {
    test('Muestra solo lo del curso elegido y vuelve a todo sin curso', () {
      final bandeja = BandejaJustificativosController(FakeJustificativosRepository())
        ..todos = [
          justificativo('1', 'pcb-beauchef', 'Sede Beauchef'),
          justificativo('2', 'web-beauchef', 'Sede Beauchef'),
          justificativo('3', 'pcb-san-joaquin', 'Sede San Joaquín'),
        ];
      expect(bandeja.cantidad(EstadoJustificativo.pendiente), 3);
      expect(bandeja.sedes, ['Sede Beauchef', 'Sede San Joaquín']);

      var avisos = 0;
      bandeja.addListener(() => avisos++);
      bandeja.fijarCurso((id) => id == 'pcb-beauchef');
      expect(avisos, 1);
      expect(bandeja.filtrados.map((j) => j.id), ['1']);
      expect(bandeja.cantidad(EstadoJustificativo.pendiente), 1);
      // Con un solo curso hay una sola sede: la bandeja no ofrece filtrar por sede
      expect(bandeja.sedes, ['Sede Beauchef']);

      bandeja.fijarCurso(null);
      expect(bandeja.filtrados, hasLength(3));
    });
  });

  group('Alertas de deserción del curso elegido (RF-16)', () {
    testWidgets('La tarjeta no repite el curso ni la sede, salvo con conCurso', (tester) async {
      await tester.pumpWidget(app(TarjetaAlertaDesercion(alerta: FakeAlertasRepository.alertaDemo())));
      expect(find.text('Florencia Muñoz Tapia'), findsOneWidget);
      expect(find.text('PCB · Sede Beauchef'), findsNothing);

      await tester.pumpWidget(app(TarjetaAlertaDesercion(alerta: FakeAlertasRepository.alertaDemo(), conCurso: true)));
      expect(find.text('PCB · Sede Beauchef'), findsOneWidget);
    });

    testWidgets('Desde el inicio, el panel completo muestra solo las del curso elegido', (tester) async {
      final repo = FakeAlertasRepository(
        lista: [
          FakeAlertasRepository.alertaDemo(instanciaId: 'pcb-beauchef'),
          FakeAlertasRepository.alertaDemo(id: 'alerta-2', alumnaNombre: 'Renata Ibáñez Cortés', instanciaId: 'web-beauchef'),
        ],
      );
      await tester.pumpWidget(app(AlertasDesercionView(
        repository: repo,
        delCurso: (id) => id == 'pcb-beauchef',
        esDeOtroCurso: (id) => id != 'pcb-beauchef',
      )));
      await tester.pumpAndSettle();
      expect(find.text('Florencia Muñoz Tapia'), findsOneWidget);
      expect(find.text('Renata Ibáñez Cortés'), findsNothing);
      expect(find.text('PCB · Sede Beauchef'), findsNothing);
    });

    testWidgets('La (i) muestra la nota como texto flotante al tocarla y se oculta sola', (tester) async {
      await tester.pumpWidget(app(const Center(child: BotonNotaAlertas())));
      expect(find.textContaining('la alumna nunca ve estas alertas'), findsNothing);
      await tester.tap(find.byKey(const Key('alertas_info')));
      await tester.pumpAndSettle();
      expect(find.text(BotonNotaAlertas.mensaje), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.text(BotonNotaAlertas.mensaje), findsNothing);
    });
  });
}
