import 'package:flutter/foundation.dart';

/// Destino alternativo para pruebas; en la app permanece nulo.
typedef DebugSink = void Function(String event, Map<String, Object?> fields);

/// Traza local de la app, activa solo en compilaciones de depuración.
///
/// Contrato de seguridad: nunca recibe contraseñas, tokens, cookies, cabeceras
/// ni cuerpos de respuesta. Solo se registran nombres de operación, rutas sin
/// consulta, métodos, estados HTTP, tipos de excepción y duraciones. Los valores
/// que no sean texto, entero, booleano o nulo se sustituyen por su tipo.
class DebugTrace {
  DebugTrace._();

  static DebugSink? sink;

  static void log(String event, [Map<String, Object?> fields = const {}]) {
    final clean = <String, Object?>{};
    fields.forEach((key, value) => clean[key] = _scalar(value));
    final target = sink;
    if (target != null) {
      target(event, clean);
      return;
    }
    if (!kDebugMode) return;
    final detail = clean.entries.map((entry) => '${entry.key}=${entry.value}').join(' ');
    debugPrint('[BM app] $event${detail.isEmpty ? '' : ' $detail'}');
  }

  /// Reduce cualquier valor a un escalar seguro: texto corto, número o booleano.
  /// Las colecciones y los objetos se describen por categoría, nunca por contenido.
  static Object? _scalar(Object? value) {
    if (value == null || value is bool || value is num) return value;
    if (value is String) return value.length <= 120 ? value : 'texto_largo';
    if (value is List) return 'lista';
    if (value is Map) return 'mapa';
    final name = value.runtimeType.toString();
    return name.isEmpty || name.startsWith('_') ? 'objeto' : name;
  }
}
