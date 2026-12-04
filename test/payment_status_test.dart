import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/orders_screen.dart';

class PaymentTransport implements Transport {
  PaymentTransport(this.state);
  final String state;
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async =>
    ApiResponse(status: 200, body: jsonEncode({'pago': {'id': 'p', 'pedidoId': 'o', 'metodo': 'efectivo', 'estado': state, 'importeCentavos': 125}}));
}

void main() {
  for (final entry in {
    'preparado': 'Preparado: el cobro no está confirmado',
    'incierto': 'Resultado pendiente de verificación',
    'pagado': 'Pago confirmado',
    'otro': 'No pudimos confirmar el estado del pago. Vuelve a consultar.',
  }.entries) {
    testWidgets('muestra ${entry.key} de forma segura', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: PaymentStatus(api: ApiClient(transport: PaymentTransport(entry.key)), orderId: 'o', totalCentavos: '125'))));
      await tester.pumpAndSettle();
      expect(find.textContaining(entry.value), findsOneWidget);
    });
  }
}
