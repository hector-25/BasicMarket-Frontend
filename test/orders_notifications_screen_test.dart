import 'dart:convert';

import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/notifications_screen.dart';
import 'package:basicmarket/screens/orders_screen.dart';
import 'package:basicmarket/widgets/event_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class ScreenTransport implements Transport {
  ScreenTransport(this.items, {this.status = 200});
  final List<Map<String, Object?>> items;
  final int status;

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async =>
      ApiResponse(status: status, body: jsonEncode(status == 200 ? {'items': items} : {'error': 'Servicio no disponible'}));
}

class DetailTransport implements Transport {
  DetailTransport(this.state, this.history);
  final String state;
  final List<Map<String, String>> history;

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    if (url.path == '/api/pedidos') {
      return ApiResponse(status: 200, body: jsonEncode({'items': [{'id': 'abc', 'estado': state}]}));
    }
    if (url.path == '/api/pedidos/abc') {
      return ApiResponse(status: 200, body: jsonEncode({'pedido': {'id': 'abc', 'estado': state, 'historial': history}}));
    }
    return const ApiResponse(status: 503, body: '{}');
  }
}

void main() {
  testWidgets('pedido muestra datos reales y valores desconocidos sin inventar', (tester) async {
    final api = ApiClient(transport: ScreenTransport([
      {'id': 'abc', 'estado': 'desconocido', 'modalidad': '', 'creadoEn': '2026-12-06',},
    ]));
    await tester.pumpWidget(MaterialApp(home: OrdersScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Pedido abc'), findsOneWidget);
    expect(find.text('06/12/2026'), findsOneWidget);
    expect(find.text('Estado: Estado no disponible'), findsOneWidget);
    expect(find.text('Total: —'), findsOneWidget);
    expect(find.text('No disponible'), findsOneWidget);
  });

  testWidgets('notificación simulada muestra fecha y no promete envío', (tester) async {
    final api = ApiClient(transport: ScreenTransport([
      {'evento': 'pedido_entregado', 'mensaje': 'Actualización', 'canal': 'correo', 'estado': 'simulada', 'creadaEn': '2026-12-06'},
    ]));
    await tester.pumpWidget(MaterialApp(home: NotificationsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Pedido entregado'), findsOneWidget);
    expect(find.textContaining('Simulada (sin envío externo)'), findsOneWidget);
    expect(find.text('06/12/2026'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('error de notificaciones permite reintentar sin mostrar vacío', (tester) async {
    final api = ApiClient(transport: ScreenTransport([], status: 503));
    await tester.pumpWidget(MaterialApp(home: NotificationsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Servicio no disponible'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('Todavía no tienes notificaciones.'), findsNothing);
  });

  test('fechas con zona usan Ecuador continental y no inventan zona', () {
    expect(displayEventDate('2026-12-06T02:30:22Z'), '05/12/2026 21:30 (Ecuador continental, UTC-5)');
    expect(displayEventDate('2026-12-06T15:30:00-05:00'), '06/12/2026 15:30 (Ecuador continental, UTC-5)');
    expect(displayEventDate('2026-12-06 15:30:00'), '06/12/2026 15:30:00');
    expect(displayEventDate('valor desconocido'), 'valor desconocido');
  });

  test('referencias abreviadas no modifican identificadores cortos', () {
    expect(shortEventId('12345678-abcdefgh'), '12345678…');
    expect(shortEventId('abc'), 'abc');
    expect(shortEventId(''), 'No disponible');
  });

  test('iconos distinguen cancelación, incertidumbre y eventos', () {
    expect(orderEventIcon('cancelado'), Icons.cancel_outlined);
    expect(orderEventIcon('pendiente_reconciliacion'), Icons.help_outline);
    expect(orderEventIcon('desconocido'), Icons.help_outline);
    expect(notificationEventIcon('pedido_en_reparto'), Icons.local_shipping_outlined);
    expect(notificationEventIcon('pedido_cancelado'), Icons.cancel_outlined);
  });

  testWidgets('seguimiento cancelado solo presenta historial recibido', (tester) async {
    final api = ApiClient(transport: DetailTransport('cancelado', [{'accion': 'cancelar', 'motivo': ''}]));
    await tester.pumpWidget(MaterialApp(home: OrdersScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedido abc'));
    await tester.pumpAndSettle();
    expect(find.text('Seguimiento'), findsOneWidget);
    expect(find.text('Pedido cancelado'), findsOneWidget);
    expect(find.text('Pedido entregado'), findsNothing);
    expect(find.text('Cancelar pedido'), findsNothing);
  });

  testWidgets('reserva incierta no presenta hitos inferidos', (tester) async {
    final api = ApiClient(transport: DetailTransport('pendiente_reconciliacion', []));
    await tester.pumpWidget(MaterialApp(home: OrdersScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedido abc'));
    await tester.pumpAndSettle();
    expect(find.text('Estado: Reserva por confirmar'), findsWidgets);
    expect(find.text('Actualizaciones registradas'), findsNothing);
    expect(find.text('Pedido entregado'), findsNothing);
    expect(find.text('Cancelar pedido'), findsNothing);
  });
}
