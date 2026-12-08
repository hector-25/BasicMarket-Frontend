import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/repartidor_screen.dart';
import 'package:basicmarket/screens/notifications_screen.dart';

import 'api_client_test.dart' show FakeTransport, json;

const id = '11111111-1111-4111-8111-111111111111';

void main() {
  test('fechas con zona usan Ecuador continental y ambiguas se conservan', () {
    expect(fechaEntrega('2026-01-01T00:00:00Z'), '31/12/2025 19:00 (Ecuador continental)');
    expect(fechaEntrega('2026-01-01T00:00:00'), '2026-01-01T00:00:00');
    expect(fechaEntrega('desconocida'), 'desconocida');
  });

  testWidgets('fallo incierto exige consultar detalle antes de reintentar', (tester) async {
    Map<String, Object> pedido(String estado) => {
      'id': id, 'estado': estado, 'modalidad': 'domicilio',
      'totalCentavos': '470', 'creadoEn': '2026-01-01T00:00:00Z',
      'direccion': 'Calle 1', 'items': <Object>[],
    };
    final transport = FakeTransport([
      json(200, {'items': [pedido('en_preparacion')]}),
      json(200, {'pedido': pedido('en_preparacion')}),
      json(503, {'error': 'no disponible'}),
      json(503, {'error': 'sin conexión'}),
      json(200, {'pedido': pedido('en_reparto')}),
    ]);
    final api = ApiClient(transport: transport);
    await tester.pumpWidget(MaterialApp(home: RepartidorScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedido 11111111'));
    await tester.pumpAndSettle();
    expect(find.text('El pago es gestionado por la tienda. Consulta allí cualquier duda.'), findsOneWidget);
    expect(find.textContaining('a cobrar'), findsNothing);
    await tester.scrollUntilVisible(find.text('Iniciar reparto'), 250);
    await tester.tap(find.text('Iniciar reparto'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar reparto').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Resultado por confirmar'), findsOneWidget);
    expect(find.text('Iniciar reparto'), findsNothing);
    await tester.tap(find.text('Consultar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar reparto'), findsNothing);
    await tester.tap(find.text('Consultar pedido'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Confirmar entrega'), 250);
    expect(find.text('Confirmar entrega'), findsOneWidget);
    expect(transport.calls.where((c) => c.method == 'POST').length, 1);
    expect(transport.calls.where((c) => c.url.path.startsWith('/api/pagos')), isEmpty);
  });

  testWidgets('error de lista no se confunde con vacío y permite refrescar', (tester) async {
    final transport = FakeTransport([json(503, {'error': 'no disponible'}), json(200, {'items': []})]);
    await tester.pumpWidget(MaterialApp(home: RepartidorScreen(api: ApiClient(transport: transport))));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudieron consultar'), findsOneWidget);
    expect(find.text('No tienes entregas asignadas por ahora.'), findsNothing);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No tienes entregas asignadas por ahora.'), findsOneWidget);
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('No hay entregas en el historial.'), findsOneWidget);
  });

  testWidgets('historial filtra estados recibidos y cancelar no envía acción', (tester) async {
    final active = {'id': 'a', 'estado': 'en_preparacion', 'modalidad': 'domicilio', 'totalCentavos': '10', 'creadoEn': ''};
    final done = {'id': 'b', 'estado': 'entregado', 'modalidad': 'domicilio', 'totalCentavos': '20', 'creadoEn': ''};
    final transport = FakeTransport([
      json(200, {'items': [active, done]}),
      json(200, {'pedido': active}),
    ]);
    await tester.pumpWidget(MaterialApp(home: RepartidorScreen(api: ApiClient(transport: transport))));
    await tester.pumpAndSettle();
    expect(find.text('Pedido a'), findsOneWidget);
    expect(find.text('Pedido b'), findsNothing);
    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido b'), findsOneWidget);
    expect(find.text('Pedido a'), findsNothing);
    await tester.tap(find.text('Entregas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedido a'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Iniciar reparto'), 250);
    await tester.tap(find.text('Iniciar reparto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(transport.calls.where((c) => c.method == 'POST'), isEmpty);
  });

  testWidgets('el repartidor ve solo pedidos asignados y reporta el reparto', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [
        {'id': id, 'estado': 'en_preparacion', 'modalidad': 'domicilio', 'totalCentavos': '470',
         'creadoEn': '2026-01-01T00:00:00.000Z', 'direccion': 'Calle 1', 'clienteId': '7', 'repartidorId': '5'},
      ]}),
      json(200, {'pedido': {
        'id': id, 'estado': 'en_preparacion', 'modalidad': 'domicilio', 'totalCentavos': '470',
        'creadoEn': '2026-01-01T00:00:00.000Z', 'direccion': 'Calle 1', 'clienteId': '7', 'repartidorId': '5',
        'items': [{'nombre': 'Arroz', 'cantidad': 1, 'precioCentavos': '160'}],
      }}),
      json(200, {'pedido': {
        'id': id, 'estado': 'en_reparto', 'modalidad': 'domicilio', 'totalCentavos': '470',
        'creadoEn': '2026-01-01T00:00:00.000Z', 'direccion': 'Calle 1', 'clienteId': '7', 'repartidorId': '5',
        'items': [],
      }}),
      // Recarga de la lista tras registrar la acción del repartidor.
      json(200, {'items': [
        {'id': id, 'estado': 'en_reparto', 'modalidad': 'domicilio', 'totalCentavos': '470',
         'creadoEn': '2026-01-01T00:00:00.000Z', 'direccion': 'Calle 1', 'clienteId': '7', 'repartidorId': '5'},
      ]}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: RepartidorScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Mis entregas'), findsOneWidget);
    expect(find.text('Pedido 11111111'), findsOneWidget);

    await tester.tap(find.text('Pedido 11111111'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dirección: Calle 1'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Iniciar reparto'), 250);
    await tester.tap(find.text('Iniciar reparto'));
    await tester.pumpAndSettle();
    // El diálogo de confirmación reutiliza el mismo texto y queda encima del
    // detalle, así que se pulsa el último botón coincidente (el de confirmar).
    await tester.tap(find.widgetWithText(FilledButton, 'Iniciar reparto').last);
    await tester.pumpAndSettle();

    final post = transport.calls.where((call) => call.url.path == '/api/pedidos/$id/estado').single;
    expect(jsonDecode(post.body!), {'accion': 'reparto', 'motivo': 'actualizacion_repartidor'});
  });

  testWidgets('resumen solo cuenta el listado y oculta la referencia completa', (tester) async {
    Map<String, Object> pedido(String pedidoId, String estado) => {
      'id': pedidoId, 'estado': estado, 'modalidad': 'domicilio',
      'totalCentavos': '10', 'creadoEn': '', 'items': <Object>[],
    };
    final transport = FakeTransport([
      json(200, {'items': [pedido(id, 'en_reparto'), pedido('b', 'entregado'), pedido('c', 'cancelado')]}),
      json(200, {'pedido': pedido(id, 'en_reparto')}),
    ]);
    await tester.pumpWidget(MaterialApp(home: RepartidorScreen(api: ApiClient(transport: transport))));
    await tester.pumpAndSettle();
    expect(find.text('Activas'), findsOneWidget);
    expect(find.text('En reparto'), findsNWidgets(2));
    expect(find.text('Entregadas'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(3));
    expect(find.textContaining('historial puede no incluir'), findsOneWidget);
    await tester.ensureVisible(find.text('Pedido 11111111'));
    await tester.tap(find.text('Pedido 11111111'));
    await tester.pumpAndSettle();
    expect(find.text(id), findsNothing);
    await tester.tap(find.text('Consultar referencia completa'));
    await tester.pumpAndSettle();
    expect(find.text(id), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(transport.calls.where((c) => c.url.path.startsWith('/api/pagos')), isEmpty);
  });

  test('el cliente consulta notificaciones simuladas sin envío externo', () async {
    final transport = FakeTransport([
      json(200, {'items': [
        {'evento': 'pedido_confirmado', 'canal': 'email', 'estado': 'simulada',
         'asunto': 'BasicMarket', 'mensaje': 'Recibimos tu pedido.', 'creadaEn': '2026-01-01T00:00:00.000Z'},
      ]}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    final items = await api.notifications();
    expect(items.single.estado, 'simulada');
    expect(items.single.canal, 'email');
    expect(transport.calls.single.url.path, '/api/notificaciones');
  });

  testWidgets('la pantalla de notificaciones distingue las simuladas', (tester) async {
    final transport = FakeTransport([
      json(200, {'items': [
        {'evento': 'pedido_entregado', 'canal': 'whatsapp', 'estado': 'simulada',
         'asunto': 'BasicMarket', 'mensaje': 'Tu pedido fue entregado.', 'creadaEn': '2026-01-01T00:00:00.000Z'},
      ]}),
    ]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await tester.pumpWidget(MaterialApp(home: NotificationsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Pedido entregado'), findsOneWidget);
    expect(find.textContaining('Simulada (sin envío externo)'), findsOneWidget);
  });

  test('rechaza acciones de reparto distintas a reparto o entrega', () async {
    final transport = FakeTransport([]);
    final api = ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
    await expectLater(api.repartidorAction(id, 'cancelar'), throwsA(isA<ApiException>()));
    expect(transport.calls, isEmpty);
  });
}

