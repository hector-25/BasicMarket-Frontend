import 'package:flutter_test/flutter_test.dart';
import 'package:basicmarket/debug_trace.dart';

void main() {
  test('la traza solo conserva valores escalares y sustituye el resto por su tipo', () {
    final events = <String, Map<String, Object?>>{};
    DebugTrace.sink = (event, fields) => events[event] = fields;
    addTearDown(() => DebugTrace.sink = null);

    DebugTrace.log('prueba', {
      'texto': 'ok',
      'numero': 7,
      'si': true,
      'nada': null,
      'lista': [1, 2],
      'mapa': {'a': 1},
    });

    expect(events['prueba'], {
      'texto': 'ok',
      'numero': 7,
      'si': true,
      'nada': null,
      'lista': 'lista',
      'mapa': 'mapa',
    });
  });

  test('un texto largo no se registra completo', () {
    final events = <String, Map<String, Object?>>{};
    DebugTrace.sink = (event, fields) => events[event] = fields;
    addTearDown(() => DebugTrace.sink = null);

    DebugTrace.log('prueba', {'detalle': 'x' * 200, 'corto': 'usuario'});

    expect(events['prueba'], {'detalle': 'texto_largo', 'corto': 'usuario'});
  });

  test('un evento sin campos se registra igual', () {
    final registrados = <String>[];
    DebugTrace.sink = (event, fields) => registrados.add('$event:${fields.isEmpty}');
    addTearDown(() => DebugTrace.sink = null);

    DebugTrace.log('sin_datos');

    expect(registrados, ['sin_datos:true']);
  });
}
