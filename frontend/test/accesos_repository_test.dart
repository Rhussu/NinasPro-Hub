import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ninas_pro_hub/models/sesion_usuario.dart';
import 'package:ninas_pro_hub/repositories/accesos_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const json = {'content-type': 'application/json'};

  final filaTutora = {
    'id': 'aut-1',
    'correo': 'nueva@ninaspro.cl',
    'rol': 'equipo_gestion',
    'sede_id': 'sede-a',
    'es_lider_sede': true,
    'nombres': 'Paula',
    'apellidos': 'Líder',
    'expira_en': '2026-12-15T12:00:00+00:00',
    'usado_en': null,
    'sedes': {'nombre': 'Sede Beauchef'},
    'alumnas': null,
  };
  final filaAlumna = {
    'id': 'aut-2',
    'correo': 'florencia@correo.cl',
    'rol': 'alumna',
    'sede_id': 'sede-a',
    'es_lider_sede': false,
    'nombres': null,
    'apellidos': null,
    'expira_en': '2026-01-01T00:00:00+00:00',
    'usado_en': '2026-01-01T00:00:00+00:00',
    'sedes': {'nombre': 'Sede Beauchef'},
    'alumnas': {'nombres': 'Florencia', 'apellidos': 'Muñoz Tapia'},
  };

  late List<http.Request> pedidos;

  SupabaseAccesosRepository crear(http.Response Function(http.Request r) responder) {
    pedidos = [];
    final cliente = MockClient((r) async {
      pedidos.add(r);
      final resp = responder(r);
      return http.Response(resp.body, resp.statusCode, headers: resp.headers, request: r);
    });
    return SupabaseAccesosRepository(
      SupabaseClient('http://localhost:54321', 'anon', httpClient: cliente),
      redirectTo: 'http://localhost:3000/',
    );
  }

  test('lee las autorizaciones con el nombre de la sede y de la alumna', () async {
    final repo = crear((r) => r.url.path.endsWith('/rpc/invitaciones_sin_activar')
        ? http.Response('[]', 200, headers: json)
        : http.Response(jsonEncode([filaTutora, filaAlumna]), 200, headers: json));
    final lista = await repo.autorizaciones();

    expect(pedidos.first.url.path, '/rest/v1/correos_autorizados');
    expect(pedidos.first.url.queryParameters['order'], startsWith('created_at.desc'));

    final lider = lista.first;
    expect(lider.rol, RolUsuario.equipoGestion);
    expect(lider.esLiderSede, isTrue);
    expect(lider.nombre, 'Paula Líder');
    expect(lider.sedeNombre, 'Sede Beauchef');
    expect(lider.estado(DateTime(2026, 11, 15)), EstadoAutorizacion.pendiente);
    expect(lider.estado(DateTime(2027, 1, 1)), EstadoAutorizacion.vencida);

    final alumna = lista.last;
    expect(alumna.nombre, 'Florencia Muñoz Tapia');
    expect(alumna.estado(), EstadoAutorizacion.usada);
  });

  test('lee las sedes y las alumnas sin cuenta ordenadas por nombre', () async {
    final repo = crear((r) => r.url.path.endsWith('/sedes')
        ? http.Response(jsonEncode([{'id': 'sede-a', 'nombre': 'Sede Beauchef'}]), 200, headers: json)
        : http.Response(
            jsonEncode([
              {'id': 'a2', 'rut': '2-7', 'nombres': 'Sofía', 'apellidos': 'Araya', 'correo': null, 'sede_id': 'sede-a', 'sede_nombre': 'Sede Beauchef'},
              {'id': 'a1', 'rut': '1-9', 'nombres': 'Amanda', 'apellidos': 'Contreras', 'correo': 'amanda@correo.cl', 'sede_id': 'sede-a', 'sede_nombre': 'Sede Beauchef'},
            ]),
            200,
            headers: json,
          ));

    final sedes = await repo.sedes();
    expect(sedes.single.nombre, 'Sede Beauchef');

    final alumnas = await repo.alumnasSinCuenta();
    expect(pedidos.last.url.path, '/rest/v1/rpc/alumnas_para_autorizar');
    expect(alumnas.map((a) => a.nombreCompleto), ['Amanda Contreras', 'Sofía Araya']);
    expect(alumnas.first.correo, 'amanda@correo.cl');
  });

  test('una invitación enviada cuya cuenta no define su contraseña figura sin activar (RF-2)', () async {
    final repo = crear((r) => r.url.path.endsWith('/rpc/invitaciones_sin_activar')
        ? http.Response(jsonEncode([{'autorizacion_id': 'aut-2', 'enlace_abierto': true}]), 200, headers: json)
        : http.Response(jsonEncode([filaTutora, filaAlumna]), 200, headers: json));
    final lista = await repo.autorizaciones();

    expect(lista.first.estado(DateTime(2026, 11, 15)), EstadoAutorizacion.pendiente);
    expect(lista.last.estado(), EstadoAutorizacion.invitada);
    expect(lista.last.enlaceAbierto, isTrue);
  });

  test('autorizar envía la invitación con la Edge Function y relee la fila completa (RF-2)', () async {
    final repo = crear((r) => r.url.path.endsWith('/functions/v1/invitar-cuenta')
        ? http.Response(jsonEncode({'autorizacion_id': 'aut-1', 'invitacion_enviada': true}), 200, headers: json)
        : http.Response(jsonEncode({...filaTutora, 'usado_en': '2026-11-20T12:00:00+00:00'}), 200, headers: json));

    final r = await repo.autorizar(const SolicitudAutorizacion(
      correo: 'nueva@ninaspro.cl',
      rol: RolUsuario.equipoGestion,
      sedeId: 'sede-a',
      rut: '12.345.678-5',
      nombres: 'Paula',
      apellidos: 'Líder',
      esLiderSede: true,
    ));

    expect(r.ok, isTrue);
    expect(r.autorizacion?.sedeNombre, 'Sede Beauchef');
    expect(r.autorizacion?.estado(), EstadoAutorizacion.invitada);
    expect(pedidos.first.url.path, '/functions/v1/invitar-cuenta');
    final cuerpo = jsonDecode(pedidos.first.body) as Map<String, dynamic>;
    expect(cuerpo, containsPair('accion', 'invitar'));
    expect(cuerpo, containsPair('redirect_to', 'http://localhost:3000/'));
    final params = cuerpo['autorizacion'] as Map<String, dynamic>;
    expect(params, containsPair('p_rol', 'equipo_gestion'));
    expect(params, containsPair('p_es_lider_sede', true));
    expect(params, containsPair('p_rut', '12.345.678-5'));
    expect(pedidos.last.url.queryParameters['id'], 'eq.aut-1');
  });

  test('si la invitación no sale, la autorización queda pendiente para "Primera vez"', () async {
    final repo = crear((r) => r.url.path.endsWith('/functions/v1/invitar-cuenta')
        ? http.Response(jsonEncode({'autorizacion_id': 'aut-1', 'invitacion_enviada': false}), 200, headers: json)
        : http.Response(jsonEncode(filaTutora), 200, headers: json));
    const solicitud = SolicitudAutorizacion(correo: 'nueva@ninaspro.cl', rol: RolUsuario.tutora, sedeId: 'sede-a');
    final r = await repo.autorizar(solicitud);
    expect(r.ok, isTrue);
    expect(r.autorizacion?.estado(DateTime(2026, 11, 15)), EstadoAutorizacion.pendiente);
  });

  test('enviar o reenviar la invitación llama a la función y muestra su motivo si no se puede', () async {
    var respuesta = http.Response(jsonEncode({'autorizacion_id': 'aut-2', 'invitacion_enviada': true}), 200, headers: json);
    final repo = crear((_) => respuesta);

    expect((await repo.enviarInvitacion('aut-2')).ok, isTrue);
    final cuerpo = jsonDecode(pedidos.single.body) as Map<String, dynamic>;
    expect(cuerpo, {'accion': 'enviar', 'redirect_to': 'http://localhost:3000/', 'autorizacion_id': 'aut-2'});

    respuesta = http.Response(
      jsonEncode({'code': 'P0001', 'message': 'Ya abrió la invitación. Para crear su contraseña puede usar "¿Olvidaste tu contraseña?" con su correo.'}),
      400,
      headers: json,
    );
    expect((await repo.enviarInvitacion('aut-2')).error, startsWith('Ya abrió la invitación'));

    respuesta = http.Response(jsonEncode({'code': '500', 'message': 'x'}), 502, headers: json);
    expect((await repo.enviarInvitacion('aut-2')).error, contains('No pudimos completar la operación'));
  });

  test('el 403 y las validaciones de la base llegan como mensaje; otros errores, como uno genérico', () async {
    var respuesta = http.Response(
      jsonEncode({'code': '42501', 'message': 'No tienes permiso para autorizar este acceso. El intento quedó registrado.'}),
      403,
      headers: json,
    );
    final repo = crear((_) => respuesta);
    const solicitud = SolicitudAutorizacion(correo: 'x@ninaspro.cl', rol: RolUsuario.tutora, sedeId: 'sede-a');

    expect((await repo.autorizar(solicitud)).error, contains('No tienes permiso'));

    respuesta = http.Response(
      jsonEncode({'code': 'P0001', 'message': 'El correo x@ninaspro.cl ya tiene una autorización pendiente.'}),
      400,
      headers: json,
    );
    expect((await repo.autorizar(solicitud)).error, contains('ya tiene una autorización pendiente'));

    respuesta = http.Response(jsonEncode({'code': '23505', 'message': 'duplicate key value'}), 409, headers: json);
    expect((await repo.autorizar(solicitud)).error, contains('No pudimos completar la operación'));
  });

  test('revocar avisa si la autorización ya no se puede borrar', () async {
    var filas = <Map<String, dynamic>>[{'id': 'aut-1'}];
    final repo = crear((_) => http.Response(jsonEncode(filas), 200, headers: json));

    expect((await repo.revocar('aut-1')).ok, isTrue);
    expect(pedidos.single.method, 'DELETE');
    expect(pedidos.single.url.queryParameters['id'], 'eq.aut-1');

    filas = [];
    final r = await repo.revocar('aut-1');
    expect(r.ok, isFalse);
    expect(r.error, contains('ya se creó o no tienes permiso'));
  });
}
