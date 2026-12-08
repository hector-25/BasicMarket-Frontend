import 'package:material_ui/material_ui.dart';

/// Convierte únicamente instantes con zona explícita a Ecuador continental.
String displayEventDate(String value) {
  final text = value.trim();
  if (text.isEmpty) return 'Fecha no disponible';
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(:\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?)?$').firstMatch(text);
  if (match == null || DateTime.tryParse(text) == null) return text;
  if (match[7] != null) {
    final date = DateTime.parse(text).toUtc().subtract(const Duration(hours: 5));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} ${two(date.hour)}:${two(date.minute)} (Ecuador continental, UTC-5)';
  }
  final date = '${match[3]}/${match[2]}/${match[1]}';
  if (match[4] == null) return date;
  return '$date ${match[4]}:${match[5]}${match[6] ?? ''}${match[7] == null ? '' : ' ${match[7]}'}';
}

String shortEventId(String id) => id.isEmpty ? 'No disponible' : id.length > 8 ? '${id.substring(0, 8)}…' : id;

IconData orderEventIcon(String state) => switch (state) {
  'pendiente_confirmacion' => Icons.schedule,
  'pendiente_reconciliacion' => Icons.help_outline,
  'confirmado' => Icons.assignment_turned_in_outlined,
  'en_preparacion' => Icons.inventory_2_outlined,
  'listo_retiro' => Icons.storefront_outlined,
  'en_reparto' => Icons.local_shipping_outlined,
  'entregado' => Icons.check_circle_outline,
  'cancelado' => Icons.cancel_outlined,
  _ => Icons.help_outline,
};

IconData notificationEventIcon(String event) => switch (event) {
  'pedido_confirmado' => orderEventIcon('confirmado'),
  'pedido_en_preparacion' => orderEventIcon('en_preparacion'),
  'pedido_listo_retiro' => orderEventIcon('listo_retiro'),
  'pedido_en_reparto' => orderEventIcon('en_reparto'),
  'pedido_entregado' => orderEventIcon('entregado'),
  'pedido_cancelado' => orderEventIcon('cancelado'),
  _ => Icons.notifications_outlined,
};
