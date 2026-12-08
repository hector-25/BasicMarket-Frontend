import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import '../widgets/event_display.dart';

/// Historial de notificaciones del cliente autenticado. El canal se muestra
/// como simulado: este MVP escribe en un outbox local y no envía correo ni
/// WhatsApp reales.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.api, this.onLogout});

  final ApiClient api;
  final VoidCallback? onLogout;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = const [];
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final items = await widget.api.notifications();
      if (!mounted) return;
      setState(() => _items = items);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _evento(String value) => switch (value) {
    'pedido_confirmado' => 'Pedido confirmado',
    'pedido_en_preparacion' => 'Pedido en preparación',
    'pedido_listo_retiro' => 'Listo para retiro',
    'pedido_en_reparto' => 'Pedido en reparto',
    'pedido_entregado' => 'Pedido entregado',
    'pedido_cancelado' => 'Pedido cancelado',
    _ => 'Actualización del pedido',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis notificaciones'), actions: [
        IconButton(onPressed: _load, tooltip: 'Actualizar notificaciones', icon: const Icon(Icons.refresh)),
        if (widget.onLogout != null)
          IconButton(onPressed: widget.onLogout, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout)),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
              if (_error.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_error, style: const TextStyle(color: brandPrimary, fontWeight: FontWeight.w600)),
                    TextButton(onPressed: _load, child: const Text('Reintentar')),
                  ])),
                ),
              if (_items.isEmpty && _error.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('Todavía no tienes notificaciones.'))),
              for (final item in _items)
                Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(notificationEventIcon(item.evento), color: brandSecondary, size: 24),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_evento(item.evento),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: brandPrimary))),
                    ]),
                    const SizedBox(height: 6),
                    Text(item.mensaje),
                    const SizedBox(height: 6),
                    Text('${item.canal.isEmpty ? 'Canal no disponible' : item.canal} · ${item.estado == 'simulada' ? 'Simulada (sin envío externo)' : item.estado.isEmpty ? 'Estado no disponible' : item.estado}',
                      style: const TextStyle(fontSize: 12, color: brandSecondary)),
                    Text(displayEventDate(item.creadaEn), style: const TextStyle(fontSize: 12, color: brandSecondary)),
                  ]),
                )),
            ]),
      ),
    );
  }
}
