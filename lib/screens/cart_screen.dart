import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';

/// Carrito y confirmación del pedido en efectivo. No se envían precios ni
/// totales: el servidor vuelve a validar stock, precio y cupón.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _direccion = TextEditingController();
  final _cupon = TextEditingController();
  Cart? _cart;
  bool _loading = true;
  bool _busy = false;
  String _error = '';
  String _modalidad = 'retiro';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _direccion.dispose();
    _cupon.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = ''; });
    try {
      final cart = await widget.api.cart();
      if (!mounted) return;
      setState(() => _cart = cart);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(CartLine line, int cantidad) async {
    if (_busy) return;
    setState(() { _busy = true; _error = ''; });
    try {
      if (cantidad <= 0) {
        await widget.api.removeCartLine(line.productoId);
      } else {
        await widget.api.updateCartLine(line.productoId, cantidad);
      }
      await _load();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkout() async {
    if (_busy) return;
    final cart = _cart;
    if (cart == null || cart.isEmpty) {
      setState(() => _error = 'Tu carrito está vacío.');
      return;
    }
    final direccion = _direccion.text.trim();
    if (_modalidad == 'domicilio' && direccion.isEmpty) {
      setState(() => _error = 'Ingresa la dirección de entrega.');
      return;
    }
    if (direccion.length > 500) {
      setState(() => _error = 'La dirección no puede superar 500 caracteres.');
      return;
    }
    setState(() { _busy = true; _error = ''; });
    try {
      final order = await widget.api.checkout(
        clave: widget.api.newIdempotencyKey(),
        modalidad: _modalidad,
        direccion: _modalidad == 'domicilio' ? direccion : null,
        cupon: _cupon.text.trim().isEmpty ? null : _cupon.text.trim(),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(order.pendingReservation ? 'Pedido por confirmar' : 'Pedido registrado'),
          content: Text(order.pendingReservation
            ? 'La tienda aún debe confirmar la reserva de inventario. Consulta el estado en “Mis pedidos”; no repitas la compra.'
            : 'Estado: ${stateLabel(order.estado)}.\nTotal: ${ApiClient.money(order.totalCentavos)}.\nPago: efectivo al retirar o recibir.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendido'))],
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = _cart;
    return Scaffold(
      appBar: AppBar(title: const Text('Tu carrito')),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error.isNotEmpty)
                Semantics(liveRegion: true, child: Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(8)),
                  child: Text(_error, style: const TextStyle(color: Color(0xFFB00020), fontWeight: FontWeight.w600)),
                )),
              if (cart == null || cart.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('Tu carrito está vacío.')))
              else ...[
                for (final line in cart.items)
                  Card(child: ListTile(
                    title: Text(line.nombre),
                    subtitle: Text('${ApiClient.money(line.precioCentavos)} · disponible ${line.stockDisponible}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Quitar uno de ${line.nombre}',
                        onPressed: _busy ? null : () => _change(line, line.cantidad - 1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('${line.cantidad}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      IconButton(
                        tooltip: 'Agregar uno de ${line.nombre}',
                        onPressed: _busy || line.cantidad >= line.stockDisponible ? null : () => _change(line, line.cantidad + 1),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ]),
                  )),
                const SizedBox(height: 8),
                Text('Subtotal: ${ApiClient.money(cart.subtotalCentavos)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: brandPrimary)),
                const SizedBox(height: 16),
                Text('Entrega', style: Theme.of(context).textTheme.titleMedium),
                // RadioGroup administra la selección; cada opción solo declara su valor.
                RadioGroup<String>(
                  groupValue: _modalidad,
                  onChanged: (value) {
                    if (_busy) return;
                    setState(() => _modalidad = value ?? 'retiro');
                  },
                  child: const Column(children: [
                    RadioListTile<String>(
                      value: 'retiro',
                      title: Text('Retiro en tienda'),
                      subtitle: Text('Sin costo adicional.'),
                    ),
                    RadioListTile<String>(
                      value: 'domicilio',
                      title: Text('Entrega a domicilio'),
                      subtitle: Text('La tarifa configurada se suma al confirmar el pedido.'),
                    ),
                  ]),
                ),
                if (_modalidad == 'domicilio') ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('direccion'),
                    controller: _direccion,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Dirección de entrega', hintText: 'Calle, número y referencia'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  key: const Key('cupon'),
                  controller: _cupon,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Cupón (opcional)', hintText: 'Código de descuento'),
                ),
                const SizedBox(height: 8),
                const Text('Pago: efectivo. El pedido no se cobra en la aplicación.',
                  style: TextStyle(fontSize: 13, color: brandSecondary)),
                const Text('Transferencia: no disponible hasta verificar su integración.',
                  style: TextStyle(fontSize: 13, color: brandSecondary)),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _checkout,
                  child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Confirmar pedido'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () async {
                    await widget.api.clearCart();
                    await _load();
                  },
                  child: const Text('Vaciar carrito'),
                ),
                const SizedBox(height: 24),
              ],
            ],
          ),
    );
  }
}
