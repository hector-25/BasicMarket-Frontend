import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/caja_screen.dart';

class CajaTransport implements Transport {
  CajaTransport(this.response);
  final ApiResponse response;
  final paths = <String>[];
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    paths.add('$method ${url.path}');
    return response;
  }
}

class HistorialTransport implements Transport {
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    if (url.path.endsWith('/actual')) {
      return const ApiResponse(status: 200, body: '{"caja":{"id":"caja-1","estado":"abierta","saldoInicialCentavos":"100"}}');
    }
    return const ApiResponse(status: 200, body: '{"items":[{"id":"12345678-aaaa-4000-8000-000000000001","estado":"completada","totalCentavos":"250","creadaEn":"2026-12-06T02:00:00Z"},{"id":"12345678-bbbb-4000-8000-000000000002","estado":"completada","totalCentavos":"500","creadaEn":"2026-12-06T02:00:00"}]}');
  }
}

void main() {
  testWidgets('503 informa indisponibilidad sin ofrecer cobro', (tester) async {
    final transport = CajaTransport(const ApiResponse(status: 503, body: '{}'));
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: transport), onSignedOut: () {})));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar la caja. El servicio puede no estar disponible.'), findsOneWidget);
    expect(find.text('Registrar venta'), findsNothing);
    expect(transport.paths, ['GET /api/pedidos/cajas/actual']);
  });

  testWidgets('caja nula confirmada no se confunde con fallo', (tester) async {
    final transport = CajaTransport(const ApiResponse(status: 200, body: '{"caja":null}'));
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: transport), onSignedOut: () {})));
    await tester.pumpAndSettle();
    expect(find.text('No hay una caja abierta.'), findsOneWidget);
    expect(find.text('Ver ventas'), findsNothing);
  });

  testWidgets('navegación separa venta, historial y apertura de caja', (tester) async {
    final transport = CajaTransport(const ApiResponse(status: 200, body: '{"caja":null}'));
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: transport), onSignedOut: () {})));
    await tester.pumpAndSettle();
    expect(find.text('Punto de venta'), findsOneWidget);
    await tester.tap(find.text('Ventas').last);
    await tester.pumpAndSettle();
    expect(find.text('Abre una caja para preparar una venta.'), findsOneWidget);
    await tester.tap(find.text('Caja').last);
    await tester.pumpAndSettle();
    expect(find.text('Abrir caja'), findsOneWidget);
    await tester.tap(find.text('Historial').last);
    await tester.pumpAndSettle();
    expect(find.text('Abrir caja'), findsNothing);
  });

  testWidgets('marca, accesos y tarjetas de historial conservan ID completo', (tester) async {
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: HistorialTransport()), onSignedOut: () {})));
    await tester.pumpAndSettle();
    expect(find.text('BasicMarket'), findsOneWidget);
    await tester.tap(find.text('Ver historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar ventas de mi caja'));
    await tester.pumpAndSettle();
    expect(find.text('Venta: 12345678…'), findsNWidgets(2));
    expect(find.textContaining('05/12/2026 21:00 (Ecuador continental)'), findsOneWidget);
    expect(find.textContaining('2026-12-06T02:00:00'), findsOneWidget);
    expect(find.ancestor(of: find.text('Venta: 12345678…').first, matching: find.byType(Card)), findsWidgets);
    await tester.tap(find.text('Venta: 12345678…').last);
    await tester.pumpAndSettle();
    expect(find.text('Venta: 12345678-bbbb-4000-8000-000000000002'), findsOneWidget);
  });

  testWidgets('conserva la búsqueda al navegar entre secciones', (tester) async {
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: HistorialTransport()), onSignedOut: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva venta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Buscar productos'), 'arroz');
    await tester.tap(find.text('Caja').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ventas').last);
    await tester.pumpAndSettle();
    expect(find.text('arroz'), findsOneWidget);
  });

  testWidgets('inicio y resumen usan solo datos de la caja recibida', (tester) async {
    await tester.pumpWidget(MaterialApp(home: CajaScreen(api: ApiClient(transport: HistorialTransport()), onSignedOut: () {})));
    await tester.pumpAndSettle();
    expect(find.text('Caja: caja-1'), findsOneWidget);
    expect(find.text('Estado: abierta'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    await tester.tap(find.text('Mi caja'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen de caja'), findsOneWidget);
    expect(find.text('Saldo inicial: USD 1.00'), findsOneWidget);
    expect(find.textContaining('Ingresos: USD'), findsNothing);
  });
}
