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
  bool _resultadoIncierto = false;
  Map<String, String> _imagenes = const {};

  @override
  void initState() {
    super.initState();
    _load();
    _loadImages();
  }

  Future<void> _loadImages() async {
    try {
      final products = await widget.api.products();
      final images = <String, String>{};
      for (final product in products) {
        final url = product.imagenUrl?.trim();
        final uri = url == null ? null : Uri.tryParse(url);
        if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
          images[product.id] = url!;
        }
      }
      if (mounted) setState(() => _imagenes = images);
    } catch (_) {
      // Las imágenes son opcionales y no afectan la compra.
    }
  }

  Widget _productImage(CartLine line) {
    final url = _imagenes[line.productoId];
    const fallback = Icon(Icons.shopping_bag_outlined, color: brandSecondary, size: 32);
    return SizedBox(width: 56, height: 56, child: url == null ? fallback :
      ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(
        url, fit: BoxFit.cover, excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback,
      )));
  }

  Widget _deliveryOption({required String value, required IconData icon,
    required String title, required String subtitle}) {
    final selected = _modalidad == value;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? brandGold : brandBorder, width: selected ? 2 : 1)),
      child: RadioListTile<String>(
        value: value,
        secondary: Icon(icon, color: brandSecondary),
        title: Text(title), subtitle: Text(subtitle),
      ),
    );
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
    if (_busy || _resultadoIncierto) return;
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
        clave: widget.api.newIdempotencyKey(), modalidad: _modalidad,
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
            : 'Tu pedido fue registrado.\nEstado: ${stateLabel(order.estado)}.\nTotal: ${ApiClient.money(order.totalCentavos)}.\nPago: efectivo al retirar o recibir; la aplicación no confirma el cobro.\nConsulta tu carrito antes de volver a comprar.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendido'))],
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (mounted) { setState(() {
        _resultadoIncierto = error.status == null || error.status! >= 500;
        _error = _resultadoIncierto
            ? 'La confirmación no está disponible o su resultado es incierto. No pudimos confirmar si se creó el pedido. Consulta Mis pedidos y contacta a la tienda antes de volver a comprar.'
            : error.message;
      }); }
    } catch (_) {
      if (mounted) { setState(() {
        _resultadoIncierto = true;
        _error = 'No pudimos confirmar si se creó el pedido. Consulta Mis pedidos y contacta a la tienda antes de volver a comprar.';
      }); }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = _cart;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi carrito')),
      body: SafeArea(top: false, child: _loading
        ? const Center(child: CircularProgressIndicator())
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_error.isNotEmpty)
                Semantics(liveRegion: true, child: Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: brandErrorSurface, borderRadius: BorderRadius.circular(8)),
                  child: Text(_error, style: const TextStyle(color: brandError, fontWeight: FontWeight.w600)),
                )),
              if (cart == null) ...[
                const Text('No se pudo cargar el carrito.'),
                OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
              ] else if (cart.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(children: [
                    const Icon(Icons.shopping_bag_outlined, size: 64, color: brandSecondary),
                    const SizedBox(height: 16),
                    Text('Tu carrito está vacío.', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 16),
                    OutlinedButton(onPressed: () => Navigator.maybePop(context), child: const Text('Ver catálogo')),
                  ]))
              else ...[
                Text('Productos', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final line in cart.items)
                  Card(margin: const EdgeInsets.only(bottom: 12), child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      _productImage(line),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(line.nombre, style: Theme.of(context).textTheme.titleMedium),
                        Text(line.precioCentavos == null ? 'Precio unitario no disponible' : '${ApiClient.money(line.precioCentavos!)} por unidad'),
                        Text('Disponible: ${line.stockDisponible}', style: Theme.of(context).textTheme.bodySmall),
                      ])),
                    ]),
                    Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                      IconButton(
                        tooltip: 'Quitar uno de ${line.nombre}',
                        onPressed: _busy || _resultadoIncierto ? null : () => _change(line, line.cantidad - 1),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text('${line.cantidad}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      IconButton(
                        tooltip: 'Agregar uno de ${line.nombre}',
                        onPressed: _busy || _resultadoIncierto || line.cantidad >= line.stockDisponible ? null : () => _change(line, line.cantidad + 1),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                      TextButton.icon(onPressed: _busy || _resultadoIncierto ? null : () => _change(line, 0),
                        icon: const Icon(Icons.delete_outline), label: const Text('Eliminar')),
                      Text(ApiClient.money(line.subtotalCentavos), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ]))),
                const SizedBox(height: 8),
                Text('Subtotal: ${ApiClient.money(cart.subtotalCentavos)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: brandPrimary)),
                const Text('El servidor valida precio y disponibilidad al confirmar.'),
                const SizedBox(height: 16),
                Text('Entrega', style: Theme.of(context).textTheme.titleMedium),
                // RadioGroup administra la selección; cada opción solo declara su valor.
                RadioGroup<String>(
                  groupValue: _modalidad,
                  onChanged: (value) {
                    if (_busy || _resultadoIncierto) return;
                    setState(() => _modalidad = value ?? 'retiro');
                                },
                  child: Column(children: [
                    _deliveryOption(value: 'retiro', icon: Icons.storefront_outlined,
                      title: 'Retiro en tienda', subtitle: 'Sin costo adicional.'),
                    _deliveryOption(value: 'domicilio', icon: Icons.local_shipping_outlined,
                      title: 'Entrega a domicilio', subtitle: 'La tarifa configurada se suma al confirmar el pedido.'),
                  ]),
                ),
                if (_modalidad == 'domicilio') ...[
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('direccion'),
                    controller: _direccion,
                    enabled: !_busy && !_resultadoIncierto,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'Dirección de entrega', hintText: 'Calle, número y referencia'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  key: const Key('cupon'),
                  controller: _cupon,
                  enabled: !_busy && !_resultadoIncierto,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Cupón (opcional)', hintText: 'Código de descuento'),
                ),
                const SizedBox(height: 8),
                Text('Método de pago', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Semantics(
                  selected: true,
                  label: 'Efectivo, seleccionado. El pedido no se cobra en la aplicación.',
                  child: Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: brandGold, width: 2)),
                    child: const ExcludeSemantics(child: ListTile(
                      leading: Icon(Icons.radio_button_checked, color: brandPrimary),
                      title: Text('Efectivo'),
                      subtitle: Text('El pedido no se cobra en la aplicación.'),
                      trailing: Icon(Icons.payments_outlined, color: brandSecondary),
                    )),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('El subtotal no incluye necesariamente la tarifa de entrega ni descuentos. El servidor determina el total al confirmar.'),
                FilledButton(
                  onPressed: _busy || _resultadoIncierto ? null : _checkout,
                  child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Confirmar pedido'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy || _resultadoIncierto ? null : () async {
                    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
                      title: const Text('¿Vaciar carrito?'),
                      content: const Text('Se eliminarán todos los productos del carrito.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
                        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Vaciar')),
                      ],
                    ));
                    if (confirmed != true || !mounted || _busy || _resultadoIncierto) return;
                                    setState(() { _busy = true; _error = ''; });
                    try {
                      await widget.api.clearCart();
                      await _load();
                    } on ApiException catch (error) {
                      if (mounted) setState(() => _error = error.message);
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
                  child: const Text('Vaciar carrito'),
                ),
                const SizedBox(height: 24),
              ],
            ]),
          )),
    );
  }
}
