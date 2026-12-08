import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/debug_trace.dart';

/// Transporte falso: registra cada petición y responde con una cola preparada.
class FakeTransport implements Transport {
  FakeTransport(this.responses);

  final List<ApiResponse> responses;
  final List<({String method, Uri url, Map<String, String> headers, String? body})> calls = [];

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    calls.add((method: method, url: url, headers: Map.of(headers), body: body));
    if (responses.isEmpty) throw StateError('Sin respuestas preparadas');
    return responses.removeAt(0);
  }
}

/// Transporte que falla antes de obtener respuesta (socket, tiempo de espera).
class FailingTransport implements Transport {
  FailingTransport(this.error);

  final Object error;

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    throw error;
  }
}

ApiResponse json(int status, Object body, {List<String> cookies = const []}) =>
    ApiResponse(status: status, body: jsonEncode(body), setCookies: cookies);

const loginCookies = ['bm_access=access-value; Path=/; HttpOnly', 'bm_refresh=refresh-value; Path=/api/auth; HttpOnly', 'bm_csrf=csrf-value; Path=/'];

void main() {
  final base = Uri.parse('http://127.0.0.1:4000');

  test('destino por defecto conserva adb reverse', () {
    expect(ApiClient(transport: FakeTransport([])).baseUrl, Uri.parse('http://127.0.0.1:4000'));
  });

  test('destino LAN conserva cookies, CSRF y origen móvil', () async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
      const ApiResponse(status: 204, body: ''),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://192.168.115.143:4000'), transport: transport);
    await api.login('cliente@example.com', 'secreto123');
    await api.request('POST', '/api/auth/logout');
    expect(transport.calls.every((call) => call.url.host == '192.168.115.143' && call.url.port == 4000), isTrue);
    expect(transport.calls.last.headers['cookie'], contains('bm_access=access-value'));
    expect(transport.calls.last.headers['x-csrf-token'], 'csrf-value');
    expect(transport.calls.last.headers['origin'], 'basicmarket://movil');
  });

  test('consulta transferencia solo con estado e importe coherentes', () async {
    final api = ApiClient(baseUrl: base, transport: FakeTransport([
      json(200, {'pago': {'id': 'p', 'pedidoId': 'o', 'metodo': 'transferencia', 'estado': 'pendiente_revision', 'importeCentavos': '125'}}),
      json(200, {'pago': {'id': 'p', 'pedidoId': 'o', 'metodo': 'transferencia', 'estado': 'desconocido', 'importeCentavos': '125'}}),
    ]));
    expect((await api.paymentForOrder('o', totalCentavos: '125'))!.estado, 'pendiente_revision');
    await expectLater(api.paymentForOrder('o', totalCentavos: '125'), throwsA(isA<ApiException>()));
  });

  test('checkout rechaza métodos fuera del alcance antes de llamar al servidor', () async {
    final transport = FakeTransport([]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await expectLater(api.checkout(clave: 'k', modalidad: 'retiro', metodoPago: 'tarjeta'), throwsA(isA<ApiException>()));
    expect(transport.calls, isEmpty);
  });

  test('consulta pago distingue ausencia de indisponibilidad', () async {
    final transport = FakeTransport([
      json(200, {'pago': {'id': 'p', 'pedidoId': 'o', 'metodo': 'efectivo', 'estado': 'confirmado', 'importeCentavos': 125}}),
      json(404, {'codigo': 'PAGO_NO_EXISTE'}),
      json(404, {'error': 'ruta ausente'}),
      json(503, {'error': 'no disponible'}),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await expectLater(api.paymentForOrder('o', totalCentavos: '125'), throwsA(isA<ApiException>()));
    expect(await api.paymentForOrder('o', totalCentavos: '125'), isNull);
    await expectLater(api.paymentForOrder('o', totalCentavos: '125'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
    await expectLater(api.paymentForOrder('o', totalCentavos: '125'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 503)));
    expect(transport.calls.first.url.path, '/api/pagos/pedido/o');
  });

  test('admite solo estados públicos con método e importe coherentes', () async {
    for (final state in ['preparado', 'incierto', 'pagado']) {
      final transport = FakeTransport([json(200, {'pago': {'id': 'p', 'pedidoId': 'o', 'metodo': 'efectivo', 'estado': state, 'importeCentavos': '125'}})]);
      final payment = await ApiClient(baseUrl: base, transport: transport).paymentForOrder('o', totalCentavos: '125');
      expect(payment!.estado, state);
      expect(transport.calls.single.body, isNull);
    }
    for (final fields in [
      {'metodo': 'efectivo', 'estado': 'otro', 'importeCentavos': 125},
      {'metodo': 'tarjeta', 'estado': 'pagado', 'importeCentavos': 125},
      {'metodo': 'efectivo', 'estado': 'pagado', 'importeCentavos': 126},
      {'metodo': 'efectivo', 'estado': 'pagado', 'importeCentavos': 1.5},
      {'metodo': 'efectivo', 'estado': 'pagado', 'importeCentavos': '9007199254740992'},
    ]) {
      final api = ApiClient(baseUrl: base, transport: FakeTransport([json(200, {'pago': {'id': 'p', 'pedidoId': 'o', ...fields}})]));
      await expectLater(api.paymentForOrder('o', totalCentavos: '125'), throwsA(isA<ApiException>()));
    }
  });

  test('guarda cookies de sesión y envía CSRF, origen y cookies en mutaciones', () async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
      const ApiResponse(status: 204, body: ''),
      const ApiResponse(status: 204, body: ''),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    final user = await api.login('cliente@example.com', 'secreto123');
    expect(user.rol, 'cliente');
    expect(api.csrf, 'csrf-value');

    await api.addToCart('1', 2);
    final call = transport.calls.last;
    expect(call.method, 'POST');
    expect(call.url.path, '/api/pedidos/carrito/items');
    expect(call.headers['cookie'], contains('bm_access=access-value'));
    expect(call.headers['x-csrf-token'], 'csrf-value');
    expect(call.headers['origin'], 'basicmarket://movil');
    expect(jsonDecode(call.body!), {'productoId': '1', 'cantidad': 2});
  });

  test('la compra en efectivo envía solo modalidad, dirección, cupón y clave', () async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
      json(201, {'pedido': {
        'id': '11111111-1111-4111-8111-111111111111', 'estado': 'pendiente_confirmacion',
        'modalidad': 'retiro', 'totalCentavos': '160', 'creadoEn': '2026-01-01T00:00:00.000Z',
      }}),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await api.login('cliente@example.com', 'secreto123');
    final key = api.newIdempotencyKey();
    final order = await api.checkout(clave: key, modalidad: 'retiro');
    expect(order.estado, 'pendiente_confirmacion');
    final body = jsonDecode(transport.calls.last.body!) as Map<String, dynamic>;
    expect(body.keys.toSet(), {'clave', 'modalidad', 'direccion', 'metodoPago', 'cupon'});
    expect(body['metodoPago'], 'efectivo');
    expect(body['direccion'], isNull);
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(key), isTrue);
  });

  test('el carrito usa los centavos del servidor y formatea el precio unitario', () async {
    final transport = FakeTransport([
      json(200, {
        'items': [
          {
            'productoId': '1', 'nombre': 'Arroz blanco 1 kg', 'cantidad': 2,
            'precioCentavos': '160', 'subtotalCentavos': '320', 'stockDisponible': 45,
          },
        ],
        'subtotalCentavos': '320',
      }),
    ]);
    final cart = await ApiClient(baseUrl: base, transport: transport).cart();

    expect(transport.calls.single.url.path, '/api/pedidos/carrito');
    final line = cart.items.single;
    // El servidor entrega `precioCentavos`; el precio decimal del catálogo no aplica aquí.
    expect(line.precioCentavos, '160');
    expect(ApiClient.money(line.precioCentavos!), 'USD 1.60');
    expect(ApiClient.money(cart.subtotalCentavos), 'USD 3.20');
  });

  test('un pedido con cobro protegido se marca y el historial se muestra legible', () async {
    final transport = FakeTransport([
      json(200, {'pedido': {
        'id': '11111111-1111-4111-8111-111111111111', 'estado': 'confirmado',
        'modalidad': 'retiro', 'totalCentavos': '320', 'creadoEn': '2026-01-01T00:00:00.000Z',
        'cobroProtegido': true,
        'historial': [
          {'accion': 'cobro_retenido', 'motivo': 'efectivo_recibido', 'ocurridoEn': 'x'},
          {'accion': 'preparar_reserva', 'motivo': 'solicitud_cliente', 'ocurridoEn': 'x'},
        ],
      }}),
    ]);
    final order = await ApiClient(baseUrl: base, transport: transport).order('11111111-1111-4111-8111-111111111111');
    expect(order.cobroProtegido, isTrue);
    expect(order.historial, [
      'Pago en efectivo registrado: efectivo recibido en tienda',
      'Reserva de inventario solicitada: solicitud del cliente',
    ]);
  });

  test('los errores del servidor se muestran sin filtrar detalles internos', () async {
    final transport = FakeTransport([json(409, {'error': 'Producto no disponible'})]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await expectLater(api.products(), throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'Producto no disponible')));
    final unauthorized = FakeTransport([json(401, {'error': 'Sesión inválida'})]);
    await expectLater(ApiClient(baseUrl: base, transport: unauthorized).session(),
      throwsA(isA<ApiException>().having((e) => e.status, 'estado', 401)));
  });

  test('un pedido con reserva incierta no se presenta como confirmado', () async {
    final transport = FakeTransport([
      json(202, {'estado': 'pendiente_reconciliacion', 'pedido': {
        'id': '11111111-1111-4111-8111-111111111111', 'estado': 'pendiente_confirmacion',
        'modalidad': 'domicilio', 'totalCentavos': '310', 'creadoEn': '2026-01-01T00:00:00.000Z',
      }}),
    ]);
    final order = await ApiClient(baseUrl: base, transport: transport)
      .checkout(clave: 'clave', modalidad: 'domicilio', direccion: 'Calle 1');
    expect(order.pendingReservation, isTrue);
  });

  test('la recuperación de contraseña usa las rutas y cuerpos del contrato', () async {
    final transport = FakeTransport([
      json(202, {'mensaje': 'Si la cuenta existe, recibirás un mensaje de recuperación.'}),
      json(200, {'mensaje': 'Contraseña actualizada. Vuelve a iniciar sesión.'}),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await api.requestPasswordRecovery('cliente@example.com');
    await api.confirmPasswordRecovery(
        correo: 'cliente@example.com', codigo: '123456', contrasena: 'clave-nueva-01');

    final request = transport.calls[0];
    expect(request.method, 'POST');
    expect(request.url.path, '/api/auth/password-recovery/request');
    expect(jsonDecode(request.body!), {'correo': 'cliente@example.com'});
    // La recuperación no crea sesión ni envía cookies guardadas.
    expect(request.headers.containsKey('cookie'), isFalse);
    expect(request.headers.containsKey('x-csrf-token'), isFalse);

    final confirm = transport.calls[1];
    expect(confirm.method, 'POST');
    expect(confirm.url.path, '/api/auth/password-recovery/confirm');
    expect(jsonDecode(confirm.body!), {
      'correo': 'cliente@example.com', 'codigo': '123456', 'contrasena': 'clave-nueva-01',
    });
    expect(api.hasSession, isFalse);
  });

  test('la verificación de correo usa las rutas del contrato y exige estado booleano', () async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
      json(200, {'verificado': false}),
      json(202, {'mensaje': 'Si tu correo requiere verificación, recibirás un mensaje.'}),
      json(200, {'mensaje': 'Correo verificado.'}),
      json(200, {'verificado': 'sí'}),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await api.login('cliente@example.com', 'secreto123');
    expect(await api.verificationStatus(), isFalse);

    final status = transport.calls[1];
    expect(status.method, 'GET');
    expect(status.url.path, '/api/auth/email-verifications/status');
    expect(status.body, isNull);
    // Ruta autenticada: la cookie de sesión viaja sin exponer su valor.
    expect(status.headers['cookie'], contains('bm_access=access-value'));

    await api.requestEmailVerification();
    final resend = transport.calls[2];
    expect(resend.method, 'POST');
    expect(resend.url.path, '/api/auth/email-verifications/resend');
    expect(resend.body, isNull);
    expect(resend.headers['x-csrf-token'], 'csrf-value');
    expect(resend.headers['origin'], 'basicmarket://movil');

    await api.confirmEmailVerification('123456');
    final confirm = transport.calls[3];
    expect(confirm.method, 'POST');
    expect(confirm.url.path, '/api/auth/email-verifications/confirm');
    expect(jsonDecode(confirm.body!), {'codigo': '123456'});
    expect(confirm.headers['x-csrf-token'], 'csrf-value');

    await expectLater(api.verificationStatus(), throwsA(isA<ApiException>()));
  });

  test('la recuperación rechaza respuestas fuera del contrato sin simular éxito', () async {
    final transport = FakeTransport([
      json(200, {'mensaje': 'texto inesperado'}),
      json(202, {'mensaje': 'texto inesperado'}),
      json(400, {'error': 'Código inválido o vencido.'}),
    ]);
    final api = ApiClient(baseUrl: base, transport: transport);
    await expectLater(api.requestPasswordRecovery('cliente@example.com'),
        throwsA(isA<ApiException>().having((e) => e.status, 'estado', 200)));
    await expectLater(api.requestEmailVerification(),
        throwsA(isA<ApiException>().having((e) => e.status, 'estado', 202)));
    await expectLater(api.confirmEmailVerification('000000'),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'Código inválido o vencido.')));
  });

  group('diagnóstico local de la app', () {
    late Map<String, Map<String, Object?>> events;

    setUp(() {
      events = {};
      DebugTrace.sink = (event, fields) => events[event] = fields;
    });
    tearDown(() => DebugTrace.sink = null);

    /// Ningún campo registrado puede contener credenciales ni valores de sesión.
    void expectSinSecretos() {
      final texto = events.entries
          .expand((entry) => entry.value.entries.map((field) => '${field.key}=${field.value}'))
          .join(' ');
      for (final secreto in ['secreto123', 'access-value', 'refresh-value', 'csrf-value', 'contrasena']) {
        expect(texto, isNot(contains(secreto)));
      }
    }

    test('un socket rechazado registra método, URL, tipo, duración y la pista del túnel', () async {
      final api = ApiClient(baseUrl: base, transport: FailingTransport(const SocketException('rechazado')));
      await expectLater(api.products(),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'No hay conexión con el servidor.')));

      expect(events['config']!['url'], 'http://127.0.0.1:4000');
      expect(events['peticion'], containsPair('metodo', 'GET'));
      expect(events['peticion']!['url'], 'http://127.0.0.1:4000/api/catalogo/productos');
      // Un transporte falso no declara tiempo de espera.
      expect(events['peticion']!['timeoutMs'], isNull);

      final fallo = events['conexion_fallida']!;
      expect(fallo['excepcion'], 'SocketException');
      expect(fallo['metodo'], 'GET');
      expect(fallo['ms'], isA<int>());
      expect(fallo['pista'], 'adb reverse tcp:4000 tcp:4000');
    });

    test('el tiempo de espera configurado se informa en la traza inicial', () {
      ApiClient(baseUrl: base, transport: const HttpTransport());
      expect(events['config']!['timeoutMs'], 12000);
      expect(events['config']!['transporte'], 'HttpTransport');
    });

    test('el tiempo de espera agotado se informa como tal y no como credenciales', () async {
      final api = ApiClient(baseUrl: base, transport: FailingTransport(TimeoutException('agotado')));
      await expectLater(api.login('cliente@example.com', 'secreto123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'El servidor tardó demasiado en responder.')));

      expect(events['tiempo_agotado']!['excepcion'], 'TimeoutException');
      expect(events['tiempo_agotado']!['ms'], isA<int>());
      expectSinSecretos();
    });

    test('una respuesta con JSON inválido se detecta sin registrar el cuerpo', () async {
      final transport = FakeTransport([const ApiResponse(status: 200, body: '{"usuario": ')]);
      final api = ApiClient(baseUrl: base, transport: transport);
      await expectLater(api.login('cliente@example.com', 'secreto123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'Respuesta inesperada del servidor.')));

      expect(events['json_invalido']!['http'], 200);
      expect(events['json_invalido']!['bytes'], 12);
      expect(events['respuesta']!['http'], 200);
      expectSinSecretos();
    });

    test('una sesión creada se registra por nombres de cookie y estado, sin valores', () async {
      final transport = FakeTransport([json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies)]);
      final api = ApiClient(baseUrl: base, transport: transport);
      await api.login('cliente@example.com', 'secreto123');

      expect(events['respuesta']!['http'], 200);
      expect(events['respuesta']!['setCookies'], 3);
      expect(events['cookies_guardadas']!['guardadas'], 'bm_access,bm_refresh,bm_csrf');
      expect(events['cookies_guardadas']!['eliminadas'], isNull);
      expectSinSecretos();
    });

    test('logout registra las cookies eliminadas por nombre', () async {
      final transport = FakeTransport([
        json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
        json(204, {}, cookies: ['bm_access=; Path=/; Max-Age=0', 'bm_refresh=; Path=/api/auth; Max-Age=0', 'bm_csrf=; Path=/; Max-Age=0']),
      ]);
      final api = ApiClient(baseUrl: base, transport: transport);
      await api.login('cliente@example.com', 'secreto123');
      await api.logout();

      expect(events['cookies_guardadas']!['eliminadas'], 'bm_access,bm_refresh,bm_csrf');
      expect(api.hasSession, isFalse);
      expectSinSecretos();
    });

    test('una respuesta de login sin usuario identifica el contrato incumplido', () async {
      final transport = FakeTransport([json(200, {'sesion': 'x'})]);
      final api = ApiClient(baseUrl: base, transport: transport);
      await expectLater(api.login('cliente@example.com', 'secreto123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'Respuesta inesperada del servidor.')));

      expect(events['sesion_sin_usuario']!['claves'], 'sesion');
      expectSinSecretos();
    });

    test('un usuario con tipos inesperados se describe por tipo y no por valor', () async {
      final transport = FakeTransport([json(200, {'usuario': {'id': 7, 'rol': 'cliente'}})]);
      final api = ApiClient(baseUrl: base, transport: transport);
      await expectLater(api.login('cliente@example.com', 'secreto123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'mensaje', 'Respuesta inesperada del servidor.')));

      expect(events['sesion_incompleta']!['tipoId'], 'int');
      expect(events['sesion_incompleta']!['tipoRol'], 'String');
      expectSinSecretos();
    });
  });
}
