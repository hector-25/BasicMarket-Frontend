import 'dart:convert';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/catalog_screen.dart';
import 'package:basicmarket/theme.dart';
import 'api_client_test.dart' show json;

class CatalogTransport implements Transport {
  bool fail = false;
  int count = 2;
  int posts = 0;
  int puts = 0;
  int productReads = 0;
  int cartReads = 0;
  int deletes = 0;
  int checkoutStatus = 201;
  Completer<void>? waitForMutation;
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    if (url.path == '/api/catalogo/productos') {
      productReads++;
      if (fail) return json(503, {'error': 'Catálogo no disponible'});
      return json(200, {'items': [
        {'id': '1', 'nombre': 'Arroz', 'precio': '1.25', 'stockDisponible': 3, 'categoriaId': '1', 'categoria': 'Granos', 'imagenUrl': null, 'descripcion': 'Bolsa'},
        {'id': '2', 'nombre': 'Leche', 'precio': '2.00', 'stockDisponible': 0, 'categoriaId': '2', 'categoria': 'Lácteos', 'imagenUrl': null},
      ]});
    }
    if (method == 'DELETE') deletes++;
    if (url.path == '/api/pedidos' && method == 'POST') {
      count = 3; // El servidor conserva el carrito, incluso una adición concurrente.
      return json(checkoutStatus, {
        if (checkoutStatus == 202) 'estado': 'pendiente_reconciliacion',
        'pedido': {'id': 'p1', 'estado': 'pendiente', 'modalidad': 'retiro', 'totalCentavos': '250'},
      });
    }
    if (url.path == '/api/pedidos/carrito/items' && method == 'POST') {
      expect(jsonDecode(body!)['productoId'], '1');
      posts++; await waitForMutation?.future; count++; return const ApiResponse(status: 204, body: '');
    }
    if (url.path == '/api/pedidos/carrito/items/1' && method == 'PUT') {
      puts++; await waitForMutation?.future;
      count = jsonDecode(body!)['cantidad'] as int;
      return const ApiResponse(status: 204, body: '');
    }
    if (url.path == '/api/pedidos/carrito') {
      cartReads++;
      return json(200, {'items': [if (count > 0)
      {'productoId': '1', 'nombre': 'Arroz', 'cantidad': count, 'precioCentavos': '125', 'subtotalCentavos': '250', 'stockDisponible': 3}
    ], 'subtotalCentavos': '250'});
    }
    throw StateError('Ruta inesperada');
  }
}

void main() {
  Future<void> showCatalog(WidgetTester tester, CatalogTransport transport) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: CatalogScreen(api: ApiClient(transport: transport))));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra datos reales, filtra por nombre y categoría, y bloquea agotados', (tester) async {
    final transport = CatalogTransport();
    await showCatalog(tester, transport);
    expect(find.text('Arroz'), findsOneWidget);
    expect(find.text('Leche'), findsOneWidget);
    expect(find.text('USD 1.25'), findsOneWidget);
    expect(find.text('3 disponibles'), findsOneWidget);
    expect(find.text('Agotado'), findsOneWidget);
    expect(find.byIcon(Icons.shopping_basket_outlined), findsNWidgets(2));
    final buttons = tester.widgetList<FilledButton>(find.widgetWithText(FilledButton, 'Agregar')).toList();
    expect(buttons[0].onPressed, isNotNull);
    expect(buttons[1].onPressed, isNull);
    await tester.tap(find.text('Lácteos'));
    await tester.pumpAndSettle();
    expect(find.text('Arroz'), findsNothing);
    expect(find.text('Leche'), findsOneWidget);
    await tester.tap(find.text('Todos'));
    await tester.enterText(find.byKey(const Key('buscar-productos')), 'arRO');
    await tester.pumpAndSettle();
    expect(find.text('Arroz'), findsOneWidget);
    expect(find.text('Leche'), findsNothing);
    await tester.enterText(find.byKey(const Key('buscar-productos')), 'inexistente');
    await tester.pumpAndSettle();
    expect(find.text('No encontramos productos para esta búsqueda.'), findsOneWidget);
  });

  testWidgets('agregar consulta el carrito y muestra su contador real', (tester) async {
    final transport = CatalogTransport();
    await showCatalog(tester, transport);
    expect(find.byTooltip('Carrito, 2 productos'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    expect(transport.posts, 0);
    expect(transport.puts, 1);
    expect(find.byTooltip('Carrito, 3 productos'), findsOneWidget);
  });

  for (final status in [201, 202]) {
    testWidgets('al volver tras checkout $status recarga catálogo y contador del servidor sin borrar', (tester) async {
      final transport = CatalogTransport()..checkoutStatus = status;
      var orderUpdates = 0;
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: CatalogScreen(
        api: ApiClient(transport: transport), onOrderCreated: () => orderUpdates++,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Carrito, 2 productos'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar pedido'));
      await tester.tap(find.text('Confirmar pedido'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(status == 202 ? 'Pedido por confirmar' : 'Pedido registrado'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Carrito, 3 productos'), findsOneWidget);
      expect(transport.productReads, greaterThanOrEqualTo(3));
      expect(transport.cartReads, greaterThanOrEqualTo(3));
      expect(transport.deletes, 0);
      expect(orderUpdates, 1);
    });
  }

  testWidgets('producto nuevo se agrega una vez mediante POST', (tester) async {
    final transport = CatalogTransport()..count = 0;
    await showCatalog(tester, transport);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    expect(transport.posts, 1);
    expect(transport.puts, 0);
    expect(find.byTooltip('Carrito, 1 productos'), findsOneWidget);
  });

  testWidgets('no supera el stock disponible del carrito', (tester) async {
    final transport = CatalogTransport()..count = 3;
    await showCatalog(tester, transport);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    expect(transport.posts + transport.puts, 0);
    expect(find.text('No hay más unidades disponibles para agregar.'), findsOneWidget);
  });

  testWidgets('ignora pulsaciones repetidas mientras se procesa', (tester) async {
    final transport = CatalogTransport()..waitForMutation = Completer<void>();
    await showCatalog(tester, transport);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Agregar').first);
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Agregar').first).onPressed, isNull);
    expect(transport.puts, 1);
    transport.waitForMutation!.complete();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Carrito, 3 productos'), findsOneWidget);
  });

  testWidgets('permite reintentar cuando falla el catálogo', (tester) async {
    final transport = CatalogTransport()..fail = true;
    await showCatalog(tester, transport);
    expect(find.text('Catálogo no disponible'), findsOneWidget);
    expect(find.byTooltip('Carrito, cantidad no disponible'), findsOneWidget);
    transport.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Arroz'), findsOneWidget);
  });

  test('lee los campos existentes del catálogo', () async {
    final product = (await ApiClient(transport: CatalogTransport()).products()).first;
    expect(product.categoriaId, '1');
    expect(product.categoria, 'Granos');
    expect(product.descripcion, 'Bolsa');
    expect(product.imagenUrl, isNull);
  });
}
