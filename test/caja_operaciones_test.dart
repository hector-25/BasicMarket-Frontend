import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/caja_operaciones.dart';

class FailureTransport implements Transport {
  final calls = <String>[];
  final bodies = <String?>[];
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    calls.add('$method ${url.path}');
    bodies.add(body);
    return const ApiResponse(status: 503, body: '{}');
  }
}

class RecoveryTransport implements Transport {
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async =>
      ApiResponse(status: 200, body: '{"operacion":{"clave":"${url.pathSegments.last}","tipo":"venta","estado":"completado","resultado":{"caja":{"id":"11111111-1111-4111-8111-111111111111","estado":"abierta"}}}}');
}

class ReconcileTransport implements Transport {
  ReconcileTransport({this.getStatus = 200, this.type = 'venta', this.state = 'incierto', this.postStatus = 200, this.postState = 'completado', this.postType = 'venta'});
  final int getStatus;
  final String type;
  final String state;
  final int postStatus;
  final String postState;
  final String postType;
  final calls = <String>[];
  final bodies = <String?>[];
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    calls.add('$method ${url.path}');
    bodies.add(body);
    final isPost = method == 'POST';
    final key = isPost ? url.pathSegments[url.pathSegments.length - 2] : url.pathSegments.last;
    return ApiResponse(status: isPost ? postStatus : getStatus, body: jsonEncode({'operacion': {
      'clave': key, 'tipo': isPost ? postType : type, 'estado': isPost ? postState : state,
      if (isPost) 'resultado': {'venta': {'id': '22222222-2222-4222-8222-222222222222', 'estado': 'completada', 'totalCentavos': '100'}},
    }}));
  }
}

class QuoteTransport implements Transport {
  QuoteTransport({required this.subtotal, required this.total});
  final String subtotal;
  final String total;
  final calls = <String>[];
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    calls.add('$method ${url.path}');
    if (url.path == '/api/catalogo/productos') {
      return const ApiResponse(status: 200, body: '{"items":[{"id":"producto-1","nombre":"Arroz"}]}');
    }
    if (url.path == '/api/pedidos/ventas-presenciales/cotizacion') {
      return ApiResponse(status: 200, body: jsonEncode({'cotizacion': {
        'items': [{'productoId': 'producto-1', 'nombre': 'Arroz', 'cantidad': 2,
          'precioUnitarioCentavos': '9007199254740993', 'subtotalCentavos': subtotal}],
        'totalCentavos': total,
      }}));
    }
    return const ApiResponse(status: 503, body: '{}');
  }
}

void main() {
  test('convierte USD exactamente y rechaza formatos inválidos', () {
    expect(usdACentavos('0'), '0');
    expect(usdACentavos('1.2'), '120');
    expect(usdACentavos('1,2'), '120');
    expect(usdACentavos('1,20'), '120');
    expect(usdACentavos('90071992547409.93'), '9007199254740993');
    for (final invalid in ['', '-1', '1.234', '1.', '1,', '.1', ',1', '1,2.3', '1.2,3', '1,234', ' 1', '1e3']) {
      expect(usdACentavos(invalid), isNull, reason: invalid);
    }
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('basicmarket/operacion_pendiente');
  const recoveryKey = '11111111-1111-4111-8111-111111111111';
  Future<void> recoveryPage(WidgetTester tester, ReconcileTransport transport, {required void Function(String) onMethod}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      onMethod(call.method);
      if (call.method == 'read') return recoveryKey;
      if (call.method == 'clear') return call.arguments['clave'] == recoveryKey;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [CajaOperaciones(
      api: ApiClient(transport: transport), caja: null, cajaVerificada: true, onChanged: () async {},
    )]))));
    await tester.pumpAndSettle();
  }

  for (final state in ['pendiente', 'incierto']) {
    testWidgets('recupera explícitamente venta $state con la misma clave', (tester) async {
      final transport = ReconcileTransport(state: state);
      final methods = <String>[];
      await recoveryPage(tester, transport, onMethod: methods.add);
      expect(find.text('Solicitar recuperación de venta'), findsNothing);
      await tester.tap(find.text('Consultar operación'));
      await tester.pumpAndSettle();
      expect(find.text('Solicitar recuperación de venta'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir caja')).onPressed, isNull);
      await tester.tap(find.text('Solicitar recuperación de venta'));
      await tester.pumpAndSettle();
      expect(transport.calls, ['GET /api/pedidos/operaciones/$recoveryKey', 'POST /api/pedidos/operaciones/$recoveryKey/reconciliar']);
      expect(transport.bodies.last, '{}');
      expect(methods, ['read', 'clear']);
      expect(find.text('Operación confirmada por el servidor.'), findsOneWidget);
      expect(find.textContaining('Resultado por confirmar. Referencia:'), findsNothing);
    });
  }
  for (final config in [
    ReconcileTransport(type: 'apertura', state: 'pendiente'),
    ReconcileTransport(type: 'cierre', state: 'incierto'),
    ReconcileTransport(type: 'venta', state: 'desconocido'),
    ReconcileTransport(getStatus: 404),
    ReconcileTransport(getStatus: 503),
  ]) {
    testWidgets('consulta ${config.getStatus} ${config.type} ${config.state} no autoriza recuperación', (tester) async {
      final methods = <String>[];
      await recoveryPage(tester, config, onMethod: methods.add);
      await tester.tap(find.text('Consultar operación'));
      await tester.pumpAndSettle();
      expect(find.text('Solicitar recuperación de venta'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir caja')).onPressed, isNull);
      expect(methods, ['read']);
      expect(config.calls.length, 1);
    });
  }
  for (final config in [
    ReconcileTransport(postStatus: 503),
    ReconcileTransport(postStatus: 404),
    ReconcileTransport(postState: 'pendiente'),
    ReconcileTransport(postType: 'cierre'),
  ]) {
    testWidgets('recuperación ${config.postStatus} ${config.postState} ${config.postType} conserva bloqueo', (tester) async {
      final methods = <String>[];
      await recoveryPage(tester, config, onMethod: methods.add);
      await tester.tap(find.text('Consultar operación'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Solicitar recuperación de venta'));
      await tester.pumpAndSettle();
      expect(find.text('Solicitar recuperación de venta'), findsNothing);
      expect(find.textContaining('Resultado por confirmar.'), findsWidgets);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir caja')).onPressed, isNull);
      expect(methods, ['read']);
      expect(config.calls.length, 2);
    });
  }
  Future<void> prepareQuote(WidgetTester tester, QuoteTransport transport) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [CajaOperaciones(
      api: ApiClient(transport: transport), caja: const {'id': 'caja-1', 'estado': 'abierta'},
      cajaVerificada: true, onChanged: () async {},
    )]))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Validar venta'));
    await tester.tap(find.text('Validar venta'));
    await tester.pumpAndSettle();
  }

  for (final entry in [
    ('subtotal inconsistente', '18014398509481985', '18014398509481985'),
    ('total inconsistente', '18014398509481986', '18014398509481987'),
  ]) {
    testWidgets('rechaza cotización con ${entry.$1}', (tester) async {
      final transport = QuoteTransport(subtotal: entry.$2, total: entry.$3);
      await prepareQuote(tester, transport);
      expect(find.text('La cotización recibida es inconsistente. Vuelve a validar la venta.'), findsOneWidget);
      expect(find.text('Registrar venta en efectivo'), findsNothing);
      expect(transport.calls.where((call) => call == 'POST /api/pedidos/ventas-presenciales'), isEmpty);
    });
  }

  testWidgets('compara centavos grandes exactamente y bloquea efectivo insuficiente', (tester) async {
    final transport = QuoteTransport(subtotal: '18014398509481986', total: '18014398509481986');
    await prepareQuote(tester, transport);
    final received = find.widgetWithText(TextField, 'Efectivo recibido (USD)');
    await tester.ensureVisible(received);
    await tester.enterText(received, '180143985094819.85');
    await tester.pumpAndSettle();
    expect(find.text('El efectivo recibido no cubre el total.'), findsOneWidget);
    FilledButton saleButton() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Registrar venta en efectivo'));
    expect(saleButton().onPressed, isNull);
    expect(transport.calls.where((call) => call == 'POST /api/pedidos/ventas-presenciales'), isEmpty);
    await tester.enterText(received, '180143985094819.86');
    await tester.pumpAndSettle();
    expect(saleButton().onPressed, isNotNull);
    await tester.enterText(received, '180143985094819.87');
    await tester.pumpAndSettle();
    expect(saleButton().onPressed, isNotNull);
    expect(find.text('Cambio estimado: USD 0.01'), findsOneWidget);
    await tester.enterText(received, '180143985094819,87');
    await tester.pumpAndSettle();
    expect(find.text('Cambio estimado: USD 0.01'), findsOneWidget);
    await tester.enterText(received, '-1');
    await tester.pumpAndSettle();
    expect(find.text('Ingresa USD con hasta dos decimales.'), findsOneWidget);
    expect(saleButton().onPressed, isNull);
  });
  testWidgets('una recuperación con resultado de otro tipo conserva el bloqueo', (tester) async {
    const key = '11111111-1111-4111-8111-111111111111';
    var cleared = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') return key;
      if (call.method == 'clear') { cleared = true; return true; }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [CajaOperaciones(api: ApiClient(transport: RecoveryTransport()), caja: null, cajaVerificada: true, onChanged: () async {})]))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar operación'));
    await tester.pumpAndSettle();
    expect(cleared, isFalse);
    expect(find.textContaining('Resultado por confirmar.'), findsWidgets);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir caja')).onPressed, isNull);
  });
  testWidgets('503 conserva referencia y bloquea apertura tras reinicio', (tester) async {
    String? stored;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'read') return stored;
      if (call.method == 'create') { stored = call.arguments['clave'] as String; return true; }
      if (call.method == 'clear') { stored = null; return true; }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final transport = FailureTransport();
    final api = ApiClient(transport: transport);
    Widget page() => MaterialApp(home: Scaffold(body: ListView(children: [CajaOperaciones(api: api, caja: null, cajaVerificada: true, onChanged: () async {})])));
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1,25');
    await tester.pump();
    await tester.tap(find.text('Abrir caja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(stored, isNotNull);
    expect(transport.calls, ['POST /api/pedidos/cajas']);
    expect(jsonDecode(transport.bodies.single!)['saldoInicialCentavos'], '125');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.textContaining('Resultado por confirmar.'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Abrir caja'));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Consultar operación'));
    await tester.pumpAndSettle();
    expect(stored, isNotNull);
    expect(transport.calls.last, 'GET /api/pedidos/operaciones/$stored');
  });
}
