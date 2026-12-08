import 'package:flutter/services.dart';

/// Solo persiste la referencia; el servidor verifica identidad y propiedad.
class OperacionPendiente {
  const OperacionPendiente({this.channel = const MethodChannel('basicmarket/operacion_pendiente')});
  final MethodChannel channel;

  Future<String?> read() async {
    final key = await channel.invokeMethod<String>('read');
    if (key != null && !RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(key)) {
      throw const FormatException('Referencia inválida');
    }
    return key;
  }

  Future<void> create(String key) async {
    if (await channel.invokeMethod<bool>('create', {'clave': key}) != true) throw StateError('No se guardó la referencia');
  }

  Future<void> clear(String key) async {
    if (await channel.invokeMethod<bool>('clear', {'clave': key}) != true) throw StateError('No se liberó la referencia');
  }
}
