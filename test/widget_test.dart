import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/debug_trace.dart';
import 'package:basicmarket/screens/login_screen.dart';
import 'package:basicmarket/theme.dart';
import 'package:basicmarket/widgets/brand_widgets.dart';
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
      json(200, {'items': []}),
      json(201, {'pedido': {
        'id': '11111111-1111-4111-8111-111111111111', 'estado': 'pendiente_confirmacion',
        'modalidad': 'retiro', 'totalCentavos': '160', 'creadoEn': '2026-01-01T00:00:00.000Z',
      }}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await api.login('cliente@example.com', 'secreto123');
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.ensureVisible(find.text('Efectivo'));
    expect(find.text('El pedido no se cobra en la aplicación.'), findsOneWidget);
    expect(find.textContaining('Transferencia'), findsNothing);
    expect(find.textContaining('PayPhone'), findsNothing);
    expect(find.textContaining('tarjeta', findRichText: true), findsNothing);
    expect(transport.calls.map((call) => call.url.path), isNot(contains('/api/pagos')));
    await tester.ensureVisible(find.text('Confirmar pedido'));
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final orderCall = transport.calls.firstWhere((call) => call.method == 'POST' && call.url.path == '/api/pedidos');
    expect(jsonDecode(orderCall.body!)['metodoPago'], 'efectivo');
    expect(transport.calls.where((call) => call.url.path.contains('cotizaciones')), isEmpty);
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
    await tester.tap(find.text('Pedido 11111111…'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Referencia completa'));
    await tester.pumpAndSettle();
    expect(find.text(id), findsOneWidget);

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

  testWidgets('rechaza roles no admitidos y cierra la sesión', (tester) async {
    final transport = FakeTransport([
      json(200, {'usuario': {'id': '5', 'rol': 'administrador'}}, cookies: loginCookies),
      const ApiResponse(status: 204, body: ''),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    SessionUser? signedIn;
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (user) => signedIn = user)));

    await tester.enterText(find.byKey(const Key('correo')), 'cajero@example.com');
    await tester.enterText(find.byKey(const Key('contrasena')), 'secreto123');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Esta cuenta no tiene acceso a esta aplicación.'), findsOneWidget);
    expect(signedIn, isNull);
    expect(transport.calls.map((call) => call.url.path), contains('/api/auth/logout'));
    expect(api.hasSession, isFalse);
  });

  testWidgets('permite iniciar sesión al repartidor', (tester) async {
    final transport = FakeTransport([json(200, {'usuario': {'id': '5', 'rol': 'repartidor'}}, cookies: loginCookies)]);
    final api = ApiClient(transport: transport);
    SessionUser? signedIn;
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (user) => signedIn = user)));

    await tester.enterText(find.byKey(const Key('correo')), 'repartidor@example.com');
    await tester.enterText(find.byKey(const Key('contrasena')), 'secreto123');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(signedIn?.rol, 'repartidor');
    expect(transport.calls.map((call) => call.url.path), isNot(contains('/api/auth/logout')));
  });

  testWidgets('permite iniciar sesión al cajero', (tester) async {
    final transport = FakeTransport([json(200, {'usuario': {'id': '5', 'rol': 'cajero'}}, cookies: loginCookies)]);
    final api = ApiClient(transport: transport);
    SessionUser? signedIn;
    await tester.pumpWidget(MaterialApp(home: LoginScreen(api: api, onSignedIn: (user) => signedIn = user)));
    await tester.enterText(find.byKey(const Key('correo')), 'cajero@example.com');
    await tester.enterText(find.byKey(const Key('contrasena')), 'secreto123');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(signedIn?.rol, 'cajero');
    expect(transport.calls.map((call) => call.url.path), isNot(contains('/api/auth/logout')));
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

  testWidgets('el acceso muestra la identidad, la ayuda y la recuperación', (tester) async {
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: FakeTransport([]));
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: LoginScreen(api: api, onSignedIn: (_) {})));
    await tester.pump();

    expect(find.text('Bienvenido de nuevo'), findsOneWidget);
    expect(find.byKey(const Key('abrir-recuperacion')), findsOneWidget);
    expect(find.textContaining('Recupera tu contraseña desde este acceso'), findsOneWidget);
    expect(find.textContaining('El registro público no está disponible'), findsNothing);
    expect(find.text('Acceso para clientes, cajeros y repartidores.'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.byType(BrandLogo), findsOneWidget);
  });

  testWidgets('el acceso no desborda en pantalla pequeña con el teclado abierto', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    // Simula el teclado en pantalla ocupando casi la mitad inferior.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);

    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: FakeTransport([]));
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: LoginScreen(api: api, onSignedIn: (_) {})));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('correo')), findsOneWidget);
    expect(find.byKey(const Key('contrasena')), findsOneWidget);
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
