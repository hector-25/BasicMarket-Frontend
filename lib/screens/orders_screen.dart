import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import '../widgets/event_display.dart';

String _orderId(String id) => id.isEmpty ? 'No disponible' : id;
String _delivery(String value) => switch (value) {
  'retiro' => 'Retiro en tienda',
  'domicilio' => 'Domicilio',
  _ => 'No disponible',
};
String _orderState(String value) => orderStates[value] ?? 'Estado no disponible';
String _date(String value) => displayEventDate(value);

class _StateChip extends StatelessWidget {
  const _StateChip(this.state);
  final String state;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(orderEventIcon(state), color: brandPrimary, size: 19),
    label: Text('Estado: ${_orderState(state)}'),
    backgroundColor: brandBackground,
    side: const BorderSide(color: brandBorder),
    labelStyle: const TextStyle(color: brandPrimary, fontWeight: FontWeight.w600),
  );
}

/// Historial del cliente autenticado. Solo muestra sus pedidos; el servidor
/// vuelve a comprobar la propiedad en cada consulta.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.api, this.onLogout});

  final ApiClient api;
  final VoidCallback? onLogout;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  List<Order> _orders = const [];
  bool _loading = true;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final orders = await widget.api.orders();
      if (!mounted) return;
      setState(() => _orders = orders);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Order summary) async {
    setState(() { _busy = true; _error = ''; });
    try {
      final order = await widget.api.order(summary.id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: Text('Pedido ${shortEventId(order.id)}'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExpansionTile(title: const Text('Referencia completa'), children: [
            SelectableText(_orderId(order.id)),
          ]),
          const Text('Seguimiento', style: TextStyle(fontWeight: FontWeight.w700)),
          _StateChip(order.estado),
          const Text('Estado actual informado por la tienda.', style: TextStyle(color: brandSecondary)),
          if (order.historial.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('Actualizaciones registradas', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final entry in order.historial)
              Padding(padding: const EdgeInsets.only(top: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.radio_button_checked, size: 18, color: brandSecondary),
                const SizedBox(width: 8),
                Expanded(child: Text(entry, style: const TextStyle(color: brandSecondary))),
              ])),
          ],
          const SizedBox(height: 12),
          const Text('Entrega y total', style: TextStyle(fontWeight: FontWeight.w700)),
          Text('Fecha: ${_date(order.creadoEn)}'),
          Text('Entrega: ${_delivery(order.modalidad)}'),
          if (order.direccion != null && order.direccion!.isNotEmpty) const Text('Dirección de entrega registrada'),
          Text('Total: ${ApiClient.money(order.totalCentavos)}'),
          PaymentStatus(api: widget.api, orderId: order.id, totalCentavos: order.totalCentavos),
          const SizedBox(height: 8),
          const Text('Productos', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final item in order.items) Text('${item.cantidad} × ${item.nombre} — ${ApiClient.money(item.precioCentavos)}'),
          if (order.pendingReservation) const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('La reserva de inventario está pendiente de confirmación por la tienda.',
              style: TextStyle(color: brandSecondary, fontWeight: FontWeight.w600)),
          ),
          if (order.cobroProtegido) const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Este pedido ya tiene un cobro registrado y no se puede cancelar.',
              style: TextStyle(color: brandSecondary, fontWeight: FontWeight.w600)),
          ),
        ])),
        actions: [
          if (!order.cobroProtegido && ['pendiente_confirmacion', 'confirmado'].contains(order.estado))
            TextButton(
              onPressed: () async {
                final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
                  title: const Text('Cancelar pedido'),
                  content: const Text('¿Solicitar la cancelación? El servidor verificará si está permitida.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancelar pedido')),
                  ],
                ));
                if (confirmed == true) {
                  try {
                    await widget.api.cancelOrder(order.id);
                    if (context.mounted) Navigator.pop(context);
                  } on ApiException catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
                        '${error.message} No pudimos confirmar la cancelación. Actualiza el pedido antes de volver a intentarlo.',
                      )));
                    }
                  }
                }
              },
              child: const Text('Cancelar pedido'),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        ],
      ));
      await _load();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis pedidos'), actions: [
        IconButton(onPressed: _busy ? null : _load, tooltip: 'Actualizar pedidos', icon: const Icon(Icons.refresh)),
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
              if (!_loading && _orders.isEmpty && _error.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('Todavía no tienes pedidos.'))),
              for (final order in _orders)
                 Card(child: ListTile(
                   contentPadding: const EdgeInsets.all(16),
                   title: Text('Pedido ${shortEventId(order.id)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                   subtitle: Padding(padding: const EdgeInsets.only(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                     Text(_date(order.creadoEn)),
                     Text(_delivery(order.modalidad)),
                     _StateChip(order.estado),
                     Text('Total: ${ApiClient.money(order.totalCentavos)}', style: const TextStyle(fontWeight: FontWeight.w700, color: brandPrimary)),
                     const Text('Ver detalle'),
                   ])),
                  onTap: _busy ? null : () => _open(order),
                )),
            ]),
      ),
    );
  }
}

class PaymentStatus extends StatefulWidget {
  const PaymentStatus({super.key, required this.api, required this.orderId, required this.totalCentavos});
  final ApiClient api;
  final String orderId;
  final String totalCentavos;

  @override
  State<PaymentStatus> createState() => _PaymentStatusState();
}

class _PaymentStatusState extends State<PaymentStatus> {
  bool loading = true;
  bool unavailable = false;
  Payment? payment;

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    setState(() { loading = true; unavailable = false; });
    try {
      final result = await widget.api.paymentForOrder(widget.orderId, totalCentavos: widget.totalCentavos);
      if (mounted) setState(() => payment = result);
    } catch (_) {
      if (mounted) setState(() { unavailable = true; payment = null; });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Pago', style: TextStyle(fontWeight: FontWeight.w700)),
      if (loading) const Text('Consultando el pago…')
      else if (unavailable) const Text('No pudimos confirmar el estado del pago. Vuelve a consultar.')
      else if (payment == null) const Text('No se encontró un pago registrado para este pedido.')
      else Text('Estado: ${paymentStateLabel(payment!.estado)}\nMétodo: ${payment!.metodo}\nImporte: ${ApiClient.money(payment!.importeCentavos)}'),
      TextButton(onPressed: loading ? null : load, child: const Text('Actualizar pago')),
    ]),
  );
}

String paymentStateLabel(String estado) => switch (estado) {
  'preparado' => 'Preparado: el cobro no está confirmado',
  'pendiente_comprobante' => 'Pendiente de comprobante',
  'pendiente_revision' => 'Comprobante pendiente de revisión',
  'rechazado' => 'Transferencia rechazada',
  'incierto' => 'Resultado pendiente de verificación',
  'pagado' => 'Pago confirmado',
  _ => 'Estado del pago no disponible',
};
