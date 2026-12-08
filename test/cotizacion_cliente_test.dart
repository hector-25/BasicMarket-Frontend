import 'dart:convert';
import 'package:basicmarket/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'api_client_test.dart' show FakeTransport, json;

void main() {
  test('cotización envía únicamente el contrato y lee importes del servidor', () async {
    final transport = FakeTransport([json(201, {'cotizacion': {
      'id': 'q', 'estado': 'emitida',
      'vigenteHasta': DateTime.now().add(const Duration(minutes: 5)).toUtc().toIso8601String(),
      'subtotalCentavos': '1000', 'descuentoCentavos': '100',
      'tarifaCentavos': '150', 'totalCentavos': '1050',
    }})]);
    final quote = await ApiClient(transport: transport).cotizar(modalidad: 'domicilio', direccion: 'Casa', cupon: 'ABC');
    expect(jsonDecode(transport.calls.single.body!), {'modalidad': 'domicilio', 'direccion': 'Casa',
      'metodoPago': 'efectivo', 'cupon': 'ABC'});
    expect(quote.vigente, isTrue);
    expect([quote.subtotal, quote.descuento, quote.tarifa, quote.total], ['1000', '100', '150', '1050']);
  });

  test('cotización vencida o respuesta incompleta no autoriza confirmación', () async {
    final transport = FakeTransport([
      json(201, {'cotizacion': {'id': 'q', 'estado': 'emitida',
        'vigenteHasta': DateTime.now().subtract(const Duration(seconds: 1)).toUtc().toIso8601String(),
        'subtotalCentavos': '1', 'descuentoCentavos': '0', 'tarifaCentavos': '0', 'totalCentavos': '1'}}),
      json(201, {'cotizacion': {'id': 'q'}}),
    ]);
    final api = ApiClient(transport: transport);
    expect((await api.cotizar(modalidad: 'retiro')).vigente, isFalse);
    await expectLater(api.cotizar(modalidad: 'retiro'), throwsA(isA<ApiException>()));
  });
}
