import 'dart:convert';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/cart_screen.dart';
import 'package:basicmarket/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'api_client_test.dart' show FakeTransport, json;

class QuoteUnavailableTransport extends FakeTransport {
  QuoteUnavailableTransport(super.responses);

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) {
    if (url.path.contains('/cotizaciones')) {
      calls.add((method: method, url: url, headers: Map.of(headers), body: body));
      return Future.value(json(503, {'error': 'No disponible'}));
    }
    return super.send(method, url, headers: headers, body: body);
  }
}

void main() {
  const item = {'productoId': '1', 'nombre': 'Arroz', 'cantidad': 1,
    'precioCentavos': '160', 'subtotalCentavos': '160', 'stockDisponible': 5};

  testWidgets('efectivo aparece seleccionado como único método de pago', (tester) async {
    final api = ApiClient(transport: FakeTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
    ]));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Método de pago'));
    expect(find.text('Efectivo'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    expect(find.bySemanticsLabel('Efectivo, seleccionado. El pedido no se cobra en la aplicación.'), findsOneWidget);
    final card = tester.widget<Card>(find.ancestor(of: find.text('Efectivo'), matching: find.byType(Card)).first);
    expect((card.shape! as RoundedRectangleBorder).side.color, brandGold);
    expect(find.text('Transferencia'), findsNothing);
    semantics.dispose();
  });

  test('precio decimal del carrito se convierte sin coma flotante y no inventa ceros', () async {
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: FakeTransport([
      json(200, {'items': [
        {...item, 'precioCentavos': null, 'precio': '1.60'},
        {...item, 'precioCentavos': '250', 'precio': '1.60'},
        {...item, 'precioCentavos': null},
        {...item, 'precioCentavos': null, 'precio': '1.999'},
        {...item, 'precioCentavos': null, 'precio': '0.00'},
      ], 'subtotalCentavos': '160'}),
    ]));
    expect((await api.cart()).items.map((line) => line.precioCentavos), ['160', '250', null, null, '0']);
  });

  testWidgets('precio ausente se muestra como no disponible', (tester) async {
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: FakeTransport([
      json(200, {'items': [{...item, 'precioCentavos': null}], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
    ]));
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Precio unitario no disponible'), findsOneWidget);
    expect(find.text('\$0.00 por unidad'), findsNothing);
  });

  testWidgets('vaciar requiere confirmación y cancelar conserva el carrito', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
      const ApiResponse(status: 204, body: ''),
      json(200, {'items': [], 'subtotalCentavos': '0'}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Vaciar carrito'));
    await tester.tap(find.text('Vaciar carrito'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(transport.calls.where((c) => c.method == 'DELETE'), isEmpty);
    expect(find.text('Arroz'), findsOneWidget);
    await tester.ensureVisible(find.text('Vaciar carrito'));
    await tester.tap(find.text('Vaciar carrito'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vaciar'));
    await tester.pumpAndSettle();
    expect(transport.calls.where((c) => c.method == 'DELETE').length, 1);
    expect(find.text('Tu carrito está vacío.'), findsOneWidget);
  });

  testWidgets('usa la imagen HTTPS del producto con el mismo identificador', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(200, {'items': [
        {'id': '2', 'imagenUrl': 'https://example.com/otro.jpg'},
        {'id': '1', 'imagenUrl': 'https://example.com/arroz.jpg'},
      ]}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pump();
    await tester.pump();
    final images = tester.widgetList<Image>(find.byType(Image));
    expect(images.map((image) => image.image).whereType<NetworkImage>().map((image) => image.url),
      contains('https://example.com/arroz.jpg'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.shopping_bag_outlined), findsOneWidget);
  });

  testWidgets('cambia cantidad y elimina usando el carrito del servidor', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(503, {'error': 'Catálogo no disponible'}),
      const ApiResponse(status: 204, body: ''),
      json(200, {'items': [{...item, 'cantidad': 2, 'subtotalCentavos': '320'}], 'subtotalCentavos': '320'}),
      const ApiResponse(status: 204, body: ''),
      json(200, {'items': [], 'subtotalCentavos': '0'}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Agregar uno de Arroz'));
    await tester.pumpAndSettle();
    expect(transport.calls.any((c) => c.method == 'PUT' && c.url.path.endsWith('/1')), isTrue);
    expect(find.text('Subtotal: ${ApiClient.money('320')}'), findsOneWidget);
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(transport.calls.any((c) => c.method == 'DELETE' && c.url.path.endsWith('/1')), isTrue);
    expect(find.text('Tu carrito está vacío.'), findsOneWidget);
  });

  testWidgets('domicilio exige dirección antes de confirmar', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Entrega a domicilio'));
    await tester.tap(find.text('Entrega a domicilio'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('direccion')), findsOneWidget);
    await tester.ensureVisible(find.text('Confirmar pedido'));
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa la dirección de entrega.'), findsOneWidget);
    expect(transport.calls.where((c) => c.url.path.endsWith('/aprobar')), isEmpty);
  });

  testWidgets('carrito vacío permite volver al catálogo', (tester) async {
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'),
      transport: FakeTransport([json(200, {'items': [], 'subtotalCentavos': '0'})]));
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Tu carrito está vacío.'), findsOneWidget);
    expect(find.text('Ver catálogo'), findsOneWidget);
    expect(find.text('Confirmar pedido'), findsNothing);
  });

  testWidgets('un resultado incierto bloquea un nuevo intento en la pantalla', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [
        {'productoId': '1', 'nombre': 'Arroz', 'cantidad': 1,
          'precioCentavos': '160', 'subtotalCentavos': '160', 'stockDisponible': 5},
      ], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
      json(503, {'error': 'No disponible'}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Confirmar pedido'));
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No pudimos confirmar si se creó el pedido'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirmar pedido')).onPressed, isNull);
    expect(transport.calls.where((call) => call.url.path == '/api/pedidos').length, 1);
    expect(transport.calls.where((call) => call.url.path.contains('cotizaciones')), isEmpty);
    expect(transport.calls.where((call) => call.method == 'DELETE'), isEmpty);
  });
  testWidgets('checkout directo conserva cantidad, domicilio y cup?n sin cotizar', (tester) async {
    final transport = QuoteUnavailableTransport([
      json(200, {'items': [item], 'subtotalCentavos': '160'}),
      json(200, {'items': []}),
      const ApiResponse(status: 204, body: ''),
      json(200, {'items': [{...item, 'cantidad': 2, 'subtotalCentavos': '320'}], 'subtotalCentavos': '320'}),
      json(201, {'pedido': {'id': 'p1', 'estado': 'pendiente', 'modalidad': 'domicilio', 'totalCentavos': '370'}}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://localhost:4000'), transport: transport);
    await expectLater(api.cotizar(modalidad: 'retiro'), throwsA(isA<ApiException>()));
    transport.calls.clear();
    await tester.pumpWidget(MaterialApp(home: CartScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Agregar uno de Arroz'));
    await tester.pumpAndSettle();
    expect(jsonDecode(transport.calls.firstWhere((c) => c.method == 'PUT').body!)['cantidad'], 2);
    await tester.ensureVisible(find.text('Entrega a domicilio'));
    await tester.tap(find.text('Entrega a domicilio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('direccion')), 'Calle 1');
    await tester.enterText(find.byKey(const Key('cupon')), 'AHORRO');
    await tester.ensureVisible(find.text('Confirmar pedido'));
    await tester.tap(find.text('Confirmar pedido'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final pedidos = transport.calls.where((c) => c.method == 'POST' && c.url.path == '/api/pedidos').toList();
    expect(pedidos, hasLength(1));
    final body = jsonDecode(pedidos.single.body!);
    expect(body['clave'], isNotEmpty);
    expect(body['modalidad'], 'domicilio');
    expect(body['direccion'], 'Calle 1');
    expect(body['cupon'], 'AHORRO');
    expect(body['metodoPago'], 'efectivo');
    expect(transport.calls.where((c) => c.url.path.contains('cotizaciones')), isEmpty);
    expect(find.text('Pedido registrado'), findsOneWidget);
    expect(transport.calls.where((call) => call.method == 'DELETE'), isEmpty);
  });

}
