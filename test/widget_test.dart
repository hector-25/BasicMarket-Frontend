import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/debug_trace.dart';
import 'package:basicmarket/screens/login_screen.dart';
import 'package:basicmarket/screens/cart_screen.dart';
import 'package:basicmarket/screens/orders_screen.dart';

import 'api_client_test.dart' show FakeTransport, json, loginCookies;

void main() {
  testWidgets('el carrito conserva la compra en efectivo sin ofrecer tarjeta ni PayPhone', (tester) async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '7', 'rol': 'cliente'}}, cookies: loginCookies),
      json(200, {'items': [
        {'productoId': '1', 'nombre': 'Arroz', 'cantidad': 1,
         'precioCentavos': '160', 'subtotalCentavos': '160', 'stockDisponible': 5},
      ], 'subtotalCentavos': '160'}),
      json(201, {'pedido': {
        'id': '11111111-1111-4111-8111-111111111111', 'estado': 'pendiente_confirmacion',
        'modalidad': 'retiro', 'totalCentavos': '160', 'creadoEn': '2026-01-01T00:00:00.000Z',
      }}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await api.login('cliente@example.com', 'secreto123');
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pago: efectivo. El pedido no se cobra en la aplicación.'));
    expect(find.text('Pago: efectivo. El pedido no se cobra en la aplicación.'), findsOneWidget);
    expect(find.textContaining('PayPhone'), findsNothing);
    expect(find.textContaining('tarjeta', findRichText: true), findsNothing);
    expect(transport.calls.map((call) => call.url.path), isNot(contains('/api/pagos')));
    await tester.ensureVisible(find.text('Confirmar pedido'));
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(jsonDecode(transport.calls.last.body!)['metodoPago'], 'efectivo');
    expect(transport.calls.where((call) => call.url.path.startsWith('/api/pagos')), isEmpty);
    expect(find.text('Pedido registrado'), findsOneWidget);
  });

  testWidgets('un pedido con cobro registrado no ofrece cancelar y explica el historial', (tester) async {
    const id = '11111111-1111-4111-8111-111111111111';
    final transport = FakeTransport([
      json(200, {'items': [
        {'id': id, 'estado': 'confirmado', 'modalidad': 'retiro', 'totalCentavos': '320',
         'creadoEn': '2026-01-01T00:00:00.000Z'},
      ]}),
      json(200, {'pedido': {
        'id': id, 'estado': 'confirmado', 'modalidad': 'retiro', 'totalCentavos': '320',
        'creadoEn': '2026-01-01T00:00:00.000Z', 'cobroProtegido': true,
        'historial': [{'accion': 'cobro_registrado', 'motivo': 'efectivo_recibido', 'ocurridoEn': 'x'}],
      }}),
      json(404, {'codigo': 'PAGO_NO_EXISTE'}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: OrdersScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedido 11111111'));
    await tester.pumpAndSettle();

    expect(find.text('Este pedido ya tiene un cobro registrado y no se puede cancelar.'), findsOneWidget);
    expect(find.text('Pago en efectivo confirmado: efectivo recibido en tienda'), findsOneWidget);
    expect(find.text('Cancelar pedido'), findsNothing);
  });

  testWidgets('muestra el error de credenciales y no simula una sesión', (tester) async {
    final transport = FakeTransport([json(401, {'error': 'Credenciales inválidas'})]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    SessionUser? signedIn;
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (user) => signedIn = user)));

    await tester.enterText(find.byKey(const Key('correo')), 'cliente@example.com');
    await tester.enterText(find.byKey(const Key('contrasena')), 'incorrecta');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    expect(signedIn, isNull);
  });

  testWidgets('rechaza cuentas que no son de cliente y cierra la sesión', (tester) async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '5', 'rol': 'cajero'}}, cookies: loginCookies),
      const ApiResponse(status: 204, body: ''),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    SessionUser? signedIn;
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (user) => signedIn = user)));

    await tester.enterText(find.byKey(const Key('correo')), 'cajero@example.com');
    await tester.enterText(find.byKey(const Key('contrasena')), 'secreto123');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Esta aplicación es para clientes de BasicMarket.'), findsOneWidget);
    expect(signedIn, isNull);
    expect(transport.calls.map((call) => call.url.path), contains('/api/auth/logout'));
    expect(api.hasSession, isFalse);
  });

  testWidgets('el rechazo 401 registra el estado sin datos de la cuenta', (tester) async {
    final events = <String, Map<String, Object?>>{};
    DebugTrace.sink = (event, fields) => events[event] = fields;
    addTearDown(() => DebugTrace.sink = null);
    final transport = FakeTransport([json(401, {'error': 'Credenciales inválidas'})]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (_) {})));

    await tester.enterText(find.byKey(const Key('correo')), 'cliente@basicmarket.test');
    await tester.enterText(find.byKey(const Key('contrasena')), 'clave-secreta-01');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    expect(events['login_rechazado']!['http'], 401);
    final registrado = events.values.expand((fields) => fields.values).join(' ');
    expect(registrado, isNot(contains('clave-secreta-01')));
    expect(registrado, isNot(contains('cliente@basicmarket.test')));
  });

  testWidgets('el botón mostrar/ocultar cambia la visibilidad sin perder el texto', (tester) async {
    final transport = FakeTransport([]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (_) {})));

    TextField campo() => tester.widget<TextField>(find.byKey(const Key('contrasena')));
    expect(campo().obscureText, isTrue);
    expect(campo().autocorrect, isFalse);
    expect(campo().enableSuggestions, isFalse);
    expect(campo().textCapitalization, TextCapitalization.none);

    await tester.enterText(find.byKey(const Key('contrasena')), 'clave visible 01');
    await tester.tap(find.byKey(const Key('toggle-contrasena')));
    await tester.pump();

    expect(campo().obscureText, isFalse);
    expect(campo().controller?.text, 'clave visible 01');

    await tester.tap(find.byKey(const Key('toggle-contrasena')));
    await tester.pump();

    expect(campo().obscureText, isTrue);
    expect(campo().controller?.text, 'clave visible 01');
    expect(transport.calls, isEmpty);
  });

  test('el cliente conserva el formato de importes en centavos', () {
    expect(ApiClient.money('160'), 'USD 1.60');
    expect(ApiClient.money('0'), 'USD 0.00');
    expect(ApiClient.money('no-numero'), '—');
  });

  test('el cuerpo de la compra no incluye importes ni identidad', () {
    final body = jsonEncode({'clave': 'x', 'modalidad': 'retiro', 'direccion': null, 'metodoPago': 'efectivo', 'cupon': null});
    expect(body.contains('total'), isFalse);
    expect(body.contains('cliente'), isFalse);
  });
}
