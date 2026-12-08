import 'package:material_ui/material_ui.dart';
import '../api_client.dart';
import '../theme.dart';
import '../widgets/brand_widgets.dart';
import 'cart_screen.dart';
import 'email_verification_screen.dart';

/// El inventario mostrado es informativo; el servidor valida cada operación.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.api, this.onOrderCreated, this.onLogout,
    this.mostrarVerificacionCorreo = false});
  final ApiClient api;
  final VoidCallback? onOrderCreated;
  final VoidCallback? onLogout;

  /// La verificación voluntaria del correo se ofrece solo al cliente.
  final bool mostrarVerificacionCorreo;
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  List<Product> _products = const [];
  int? _cartCount;
  bool _loading = true, _busy = false;
  String _error = '', _query = '';
  String? _category;
  int _generation = 0;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (_busy) return;
    final generation = ++_generation;
    setState(() { _loading = true; _error = ''; _cartCount = null; });
    try {
      final results = await Future.wait([widget.api.products(), widget.api.cart()]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _products = results[0] as List<Product>;
        _cartCount = _count(results[1] as Cart);
        if (_category != null && !_products.any((p) => p.categoriaId == _category)) _category = null;
      });
    } on ApiException catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error.message);
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _error = 'No pudimos cargar el catálogo.');
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  static int _count(Cart cart) => cart.items.fold(0, (sum, line) => sum + line.cantidad);

  Future<void> _add(Product product) async {
    if (_busy || _loading || product.stockDisponible < 1) return;
    setState(() { _busy = true; _error = ''; });
    var added = false;
    var sent = false;
    try {
      final current = await widget.api.cart();
      if (!mounted) return;
      final matches = current.items.where((line) => line.productoId == product.id);
      if (matches.isEmpty) {
        sent = true;
        setState(() => _cartCount = null);
        await widget.api.addToCart(product.id, 1);
      } else {
        final line = matches.first;
        if (line.cantidad >= line.stockDisponible) {
          setState(() { _cartCount = _count(current); _error = 'No hay más unidades disponibles para agregar.'; });
          return;
        }
        sent = true;
        setState(() => _cartCount = null);
        await widget.api.updateCartLine(product.id, line.cantidad + 1);
      }
      added = true;
      // Invalidar el valor anterior: nunca presentar un contador obsoleto como actual.
      if (mounted) setState(() => _cartCount = null);
      final cart = await widget.api.cart();
      if (!mounted) return;
      setState(() => _cartCount = _count(cart));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${product.nombre} agregado al carrito')));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = added ? 'Producto agregado. No pudimos actualizar el carrito; reintenta.' : sent && error.status == null ? 'No se pudo confirmar el cambio. Consulta el carrito antes de volver a intentar.' : error.status == 409 ? 'No se pudo actualizar el carrito: ${error.message}. Actualiza el catálogo e inténtalo de nuevo.' : error.message);
    } catch (_) {
      if (mounted) setState(() => _error = added ? 'Producto agregado. No pudimos actualizar el carrito; reintenta.' : sent ? 'No se pudo confirmar el cambio. Consulta el carrito antes de volver a intentar.' : 'No pudimos consultar el carrito. Reintenta.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCart() async {
    final created = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CartScreen(api: widget.api)));
    if (!mounted) return;
    await _load();
    if (mounted && created == true) widget.onOrderCreated?.call();
  }

  void _openEmailVerification() {
    Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) => EmailVerificationScreen(api: widget.api)));
  }

  @override
  Widget build(BuildContext context) {
    final categories = <String, String>{};
    for (final p in _products) {
      if (p.categoriaId != null && p.categoriaId!.isNotEmpty && p.categoria != null && p.categoria!.trim().isNotEmpty) {
        categories[p.categoriaId!] = p.categoria!;
      }
    }
    final visible = _products.where((p) =>
      (_category == null || p.categoriaId == _category) && p.nombre.toLowerCase().contains(_query.trim().toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('BasicMarket'), SizedBox(height: 4), GoldRule(width: 44, height: 2),
        ]),
        actions: [
          if (widget.mostrarVerificacionCorreo)
            IconButton(
              key: const Key('abrir-verificacion-correo'),
              tooltip: 'Verificar mi correo',
              onPressed: _openEmailVerification,
              icon: const Icon(Icons.mark_email_unread_outlined),
            ),
          IconButton(
            tooltip: _cartCount == null ? 'Carrito, cantidad no disponible' : 'Carrito, $_cartCount productos',
            onPressed: _busy ? null : _openCart,
            icon: Badge(isLabelVisible: _cartCount != null, label: Text('${_cartCount ?? 0}'), child: const Icon(Icons.shopping_cart_outlined)),
          ),
          if (widget.onLogout != null) IconButton(onPressed: widget.onLogout, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 700 ? 3 : constraints.maxWidth >= 340 ? 2 : 1;
          return CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
            SliverPadding(padding: const EdgeInsets.fromLTRB(16, 18, 16, 16), sliver: SliverList.list(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(color: brandPrimary, borderRadius: BorderRadius.circular(20)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GoldRule(width: 48), SizedBox(height: 12),
                  Text('Bienvenido a BasicMarket', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  SizedBox(height: 6), Text('Encuentra lo esencial para tu día.', style: TextStyle(color: Color(0xFFE3EBF3))),
                ]),
              ),
              const SizedBox(height: 18),
              TextField(
                key: const Key('buscar-productos'),
                autofocus: false,
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(labelText: 'Buscar productos', hintText: 'Buscar por nombre', prefixIcon: Icon(Icons.search)),
              ),
              const SizedBox(height: 18),
              Text('Categorías', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(selectedColor: const Color(0xFFF5E8C5), label: const Text('Todos'), selected: _category == null, onSelected: (_) => setState(() => _category = null))),
                for (final category in categories.entries)
                  Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(selectedColor: const Color(0xFFF5E8C5), label: Text(category.value), selected: _category == category.key, onSelected: (_) => setState(() => _category = category.key))),
              ])),
              const SizedBox(height: 16),
              if (_error.isNotEmpty) Semantics(liveRegion: true, child: Container(
                padding: const EdgeInsets.all(12), margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: brandErrorSurface, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_error, style: const TextStyle(color: brandError)),
                  TextButton(onPressed: _busy ? null : _load, child: const Text('Reintentar')),
                ]),
              )),
              Text('Productos', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (_loading) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
              else if (_products.isEmpty && _error.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: Text('No hay productos disponibles por ahora.')))
              else if (visible.isEmpty && _products.isNotEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: Text('No encontramos productos para esta búsqueda.'))),
            ])),
            if (!_loading && visible.isNotEmpty)
              SliverPadding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: MediaQuery.textScalerOf(context).scale(290).clamp(290, 520)),
                delegate: SliverChildBuilderDelegate((context, index) => _ProductCard(product: visible[index], busy: _busy, onAdd: () => _add(visible[index])), childCount: visible.length),
              )),
          ]);
        }),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.busy, required this.onAdd});
  final Product product;
  final bool busy;
  final VoidCallback onAdd;

  static String _price(String price) {
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(price)) return 'Precio no disponible';
    final parts = price.split('.');
    return 'USD ${parts[0]}.${parts.length > 1 ? parts[1].padRight(2, '0') : '00'}';
  }

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(product.imagenUrl ?? '');
    final image = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty;
    return Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: Container(
        decoration: BoxDecoration(color: brandBackground, borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: image ? Image.network(uri.toString(), fit: BoxFit.contain, semanticLabel: 'Imagen de ${product.nombre}', errorBuilder: (_, _, _) => const _ImageFallback()) : const _ImageFallback(),
      )),
      const SizedBox(height: 8),
      Text(product.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: brandPrimary, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(_price(product.precio), style: const TextStyle(color: brandPrimary, fontSize: 16, fontWeight: FontWeight.w800)),
      Align(alignment: Alignment.centerLeft, child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: product.stockDisponible > 0 ? const Color(0xFFE4F3E9) : const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(6)),
        child: Text(product.stockDisponible > 0 ? '${product.stockDisponible} disponibles' : 'Agotado', style: TextStyle(color: product.stockDisponible > 0 ? const Color(0xFF165C33) : brandError, fontSize: 12)),
      )),
      const SizedBox(height: 8),
      FilledButton(onPressed: busy || product.stockDisponible < 1 ? null : onAdd, style: FilledButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero), child: const Text('Agregar')),
    ])));
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();
  @override
  Widget build(BuildContext context) => const Center(child: Icon(Icons.shopping_basket_outlined, size: 40, color: brandSecondary, semanticLabel: 'Imagen no disponible'));
}
