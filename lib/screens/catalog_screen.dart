import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import 'cart_screen.dart';

/// Catálogo del cliente. Los precios y existencias son los del servidor en el
/// momento de la consulta; el carrito no reserva stock.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.api, this.onOrderCreated, this.onLogout});

  final ApiClient api;
  final VoidCallback? onOrderCreated;
  final VoidCallback? onLogout;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Product> _products = const [];
  int _cartCount = 0;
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
      final results = await Future.wait([widget.api.products(), widget.api.cart()]);
      if (!mounted) return;
      setState(() {
        _products = results[0] as List<Product>;
        _cartCount = (results[1] as Cart).items.fold<int>(0, (sum, line) => sum + line.cantidad);
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No pudimos cargar el catálogo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(Product product) async {
    if (_busy) return;
    setState(() { _busy = true; _error = ''; });
    try {
      await widget.api.addToCart(product.id, 1);
      final cart = await widget.api.cart();
      if (!mounted) return;
      setState(() => _cartCount = cart.items.fold<int>(0, (sum, line) => sum + line.cantidad));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${product.nombre} agregado al carrito')));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCart() async {
    final created = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CartScreen(api: widget.api)));
    await _load();
    if (created == true) widget.onOrderCreated?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BasicMarket'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _openCart,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: Badge(
                isLabelVisible: _cartCount > 0,
                label: Text('$_cartCount'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
              label: const Text('Carrito'),
            ),
          ),
          if (widget.onLogout != null)
            IconButton(onPressed: widget.onLogout, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(8)),
                    child: Row(children: [
                      Expanded(child: Text(_error, style: const TextStyle(color: Color(0xFFB00020), fontWeight: FontWeight.w600))),
                      TextButton(onPressed: _load, child: const Text('Reintentar')),
                    ]),
                  ),
                if (!_loading && _products.isEmpty && _error.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: Text('No hay productos disponibles por ahora.'))),
                for (final product in _products)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(product.nombre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: brandPrimary)),
                          const SizedBox(height: 4),
                          Text('${ApiClient.money(_centavos(product.precio))} · ${product.stockDisponible} disponibles',
                            style: const TextStyle(color: brandSecondary)),
                        ])),
                        FilledButton(
                          onPressed: _busy || product.stockDisponible < 1 ? null : () => _add(product),
                          child: Text(product.stockDisponible < 1 ? 'Agotado' : 'Agregar'),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
      ),
    );
  }

  /// Convierte el precio DECIMAL del servidor a centavos sin coma flotante.
  static String _centavos(String precio) {
    final parts = precio.split('.');
    final entero = int.tryParse(parts.first) ?? 0;
    final decimal = parts.length > 1 ? parts[1].padRight(2, '0').substring(0, 2) : '00';
    return '${entero * 100 + (int.tryParse(decimal) ?? 0)}';
  }
}
