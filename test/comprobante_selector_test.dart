import 'package:basicmarket/comprobante_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('basicmarket/comprobante_selector');
  const selector = ComprobanteSelector();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('selecciona firmas admitidas y transmite el límite', () async {
    final archivos = <String, List<int>>{
      'image/jpeg': [0xff, 0xd8, 0xff, 0x01],
      'image/png': [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
      'application/pdf': [0x25, 0x50, 0x44, 0x46, 0x2d],
    };
    for (final entry in archivos.entries) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'select');
        expect(call.arguments, {'maxBytes': 8});
        return {'bytes': Uint8List.fromList(entry.value), 'mimeType': entry.key};
      });
      final archivo = await selector.seleccionar(maxBytes: 8);
      expect(archivo?.mimeType, entry.key);
      expect(archivo?.bytes, entry.value);
    }
  });

  test('cancelación no es error', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await selector.seleccionar(maxBytes: 5), isNull);
  });

  test('rechaza límites inválidos antes de llamar al canal', () async {
    var called = false;
    messenger.setMockMethodCallHandler(channel, (_) async { called = true; return null; });
    await expectLater(selector.seleccionar(maxBytes: 0), throwsArgumentError);
    await expectLater(selector.seleccionar(maxBytes: ComprobanteSelector.maximoTecnicoBytes + 1), throwsArgumentError);
    expect(called, isFalse);
  });

  test('rechaza datos malformados, firma incompatible y exceso', () async {
    final responses = [
      <String, Object>{'bytes': 'no bytes', 'mimeType': 'application/pdf'},
      <String, Object>{'bytes': Uint8List(0), 'mimeType': 'application/pdf'},
      <String, Object>{'bytes': Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d]), 'mimeType': 'image/jpeg'},
      <String, Object>{'bytes': Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d, 0]), 'mimeType': 'application/pdf'},
    ];
    for (final response in responses) {
      messenger.setMockMethodCallHandler(channel, (_) async => response);
      await expectLater(selector.seleccionar(maxBytes: 5), throwsFormatException);
    }
  });

  test('propaga errores de plataforma sin convertirlos en cancelación', () async {
    for (final code in ['busy', 'too_large', 'invalid_file', 'unavailable']) {
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: code));
      await expectLater(selector.seleccionar(maxBytes: 5),
          throwsA(isA<PlatformException>().having((e) => e.code, 'code', code)));
    }
  });
}
