import 'package:flutter/services.dart';

/// Archivo temporal en memoria; no contiene ruta ni nombre proporcionado por el dispositivo.
class ComprobanteSeleccionado {
  const ComprobanteSeleccionado({required this.bytes, required this.mimeType});

  final Uint8List bytes;
  final String mimeType;
}

/// Selector Android aislado. No envía archivos ni confirma pagos.
class ComprobanteSelector {
  const ComprobanteSelector([this._channel = const MethodChannel('basicmarket/comprobante_selector')]);

  /// Tope técnico de memoria, no límite comercial ni garantía del servidor.
  static const int maximoTecnicoBytes = 10 * 1024 * 1024;
  final MethodChannel _channel;

  /// [maxBytes] debe proceder del contrato vigente. Null significa cancelación.
  /// PlatformException indica fallo, archivo no admitido o selección concurrente.
  Future<ComprobanteSeleccionado?> seleccionar({required int maxBytes}) async {
    if (maxBytes < 1 || maxBytes > maximoTecnicoBytes) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'Límite fuera del rango permitido');
    }
    final result = await _channel.invokeMethod<Object?>('select', {'maxBytes': maxBytes});
    if (result == null) return null;
    if (result is! Map || result['bytes'] is! Uint8List || result['mimeType'] is! String) {
      throw const FormatException('Respuesta del selector inválida');
    }
    final bytes = result['bytes'] as Uint8List;
    final mime = result['mimeType'] as String;
    if (bytes.isEmpty || bytes.length > maxBytes || _mimePorFirma(bytes) != mime) {
      throw const FormatException('Archivo seleccionado inválido');
    }
    return ComprobanteSeleccionado(bytes: bytes, mimeType: mime);
  }

  static String? _mimePorFirma(Uint8List bytes) {
    bool empieza(List<int> firma) => bytes.length >= firma.length &&
        List.generate(firma.length, (i) => bytes[i] == firma[i]).every((v) => v);
    if (empieza([0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (empieza([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return 'image/png';
    if (empieza([0x25, 0x50, 0x44, 0x46, 0x2d])) return 'application/pdf';
    return null;
  }
}
