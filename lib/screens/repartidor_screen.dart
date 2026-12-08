import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';

String fechaEntrega(String value) {
  final text = value.trim();
  if (text.isEmpty) return 'Fecha no disponible';
  if (!RegExp(r'(Z|[+-]\d\d:?\d\d)$', caseSensitive: false).hasMatch(text)) {
    return text;
  }
  final date = DateTime.tryParse(text);
  if (date == null) return text;
  final local = date.toUtc().subtract(const Duration(hours: 5));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)} (Ecuador continental)';
}

String _referencia(String id) => id.length > 8 ? id.substring(0, 8) : id;
String _estado(String value) => orderStates[value] ?? (value.isEmpty ? 'No disponible' : value);
bool _historico(Order order) => order.estado == 'entregado' || order.estado == 'cancelado';

/// El servidor filtra los pedidos por repartidor y autoriza cada transición.
class RepartidorScreen extends StatefulWidget {
  const RepartidorScreen({super.key, required this.api, this.onLogout});
  final ApiClient api;
  final VoidCallback? onLogout;

  @override
  State<RepartidorScreen> createState() => _RepartidorScreenState();
}

class _RepartidorScreenState extends State<RepartidorScreen> {
  List<Order> _orders = const [];
  final Set<String> _inciertos = {};
  final Set<String> _enCurso = {};
  bool _loading = true;
  String _error = '';
  int _section = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = ''; _orders = const []; });
    try {
      final orders = await widget.api.orders();
      if (mounted) setState(() => _orders = orders);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudieron consultar las entregas. Comprueba tu conexión e inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Order order) async {
    if (_enCurso.contains(order.id)) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _DetalleEntrega(
      api: widget.api, id: order.id, inciertos: _inciertos, enCurso: _enCurso,
    )));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _orders.where((o) => _section == 2 ? _historico(o) : !_historico(o)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Mis entregas'), actions: [
        IconButton(onPressed: _loading ? null : _load, tooltip: 'Actualizar entregas', icon: const Icon(Icons.refresh)),
        if (widget.onLogout != null) IconButton(onPressed: widget.onLogout, tooltip: 'Cerrar sesión', icon: const Icon(Icons.logout)),
      ]),
      bottomNavigationBar: SafeArea(top: false, child: NavigationBar(
        selectedIndex: _section,
        onDestinationSelected: (index) => setState(() => _section = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.local_shipping_outlined), label: 'Entregas'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Historial'),
        ],
      )),
      body: SafeArea(child: RefreshIndicator(onRefresh: _load, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          if (_section == 0) ...[
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tu jornada', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                const Text('Consulta tus entregas asignadas y actualiza su estado.'),
                const SizedBox(height: 8),
                const Text('Resumen del listado recibido; el historial puede no incluir asignaciones anteriores.'),
              ],
            ))),
            if (!_loading && _error.isEmpty) Card(child: Padding(
              padding: const EdgeInsets.all(16), child: Wrap(spacing: 24, runSpacing: 12, children: [
                _Metrica(label: 'Activas', value: _orders.where((o) => !_historico(o)).length),
                _Metrica(label: 'En reparto', value: _orders.where((o) => o.estado == 'en_reparto').length),
                _Metrica(label: 'Entregadas', value: _orders.where((o) => o.estado == 'entregado').length),
              ]),
            )),
            const SizedBox(height: 16),
          ],
          Text(_section == 2 ? 'Historial' : 'Entregas asignadas', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_error.isNotEmpty) ...[
            Semantics(liveRegion: true, child: Text(_error)),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ] else if (visible.isEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(24), child: Text(_section == 2 ? 'No hay entregas en el historial.' : 'No tienes entregas asignadas por ahora.')))
          else for (final order in visible)
            Card(child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: const Icon(Icons.local_shipping_outlined, color: brandSecondary),
              title: Text('Pedido ${_referencia(order.id)}'),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _EstadoEntrega(order.estado),
                Text(fechaEntrega(order.creadoEn)),
              ]),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(order),
            )),
        ],
      ))),
    );
  }
}

class _Metrica extends StatelessWidget {
  const _Metrica({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('$value', style: Theme.of(context).textTheme.headlineSmall),
    Text(label),
  ]);
}

class _EstadoEntrega extends StatelessWidget {
  const _EstadoEntrega(this.estado);
  final String estado;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    const Icon(Icons.circle, size: 10, color: brandSecondary),
    const SizedBox(width: 6),
    Flexible(child: Text(_estado(estado), style: const TextStyle(color: brandSecondary, fontWeight: FontWeight.w600))),
  ]);
}

class _DetalleEntrega extends StatefulWidget {
  const _DetalleEntrega({required this.api, required this.id, required this.inciertos, required this.enCurso});
  final ApiClient api;
  final String id;
  final Set<String> inciertos;
  final Set<String> enCurso;

  @override
  State<_DetalleEntrega> createState() => _DetalleEntregaState();
}

class _DetalleEntregaState extends State<_DetalleEntrega> {
  Order? _order;
  bool _loading = true;
  bool _busy = false;
  String _error = '';
  String _notice = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    if (_busy) return;
    setState(() { _loading = true; _error = ''; _order = null; });
    try {
      final order = await widget.api.order(widget.id);
      if (order.id != widget.id) throw const FormatException();
      if (!mounted) return;
      setState(() {
        _order = order;
        if (widget.inciertos.remove(widget.id)) {
          _notice = 'Pedido actualizado. Comprueba el estado antes de volver a intentar.';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo consultar la entrega. Comprueba tu conexión y vuelve a intentarlo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _accion(Order order, String accion, String titulo) async {
    if (_busy || widget.inciertos.contains(widget.id) || widget.enCurso.contains(widget.id)) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(titulo),
      content: Text(accion == 'reparto' ? '¿Iniciar el reparto de este pedido?' : '¿Confirmar que entregaste este pedido al cliente?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(titulo)),
      ],
    ));
    if (confirmed != true || !mounted || _busy || widget.enCurso.contains(widget.id)) return;
    widget.enCurso.add(widget.id);
    setState(() { _busy = true; _notice = ''; });
    try {
      await widget.api.repartidorAction(order.id, accion);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      widget.inciertos.add(widget.id);
      if (!mounted) return;
      setState(() {
        _order = null;
        _error = 'Resultado por confirmar. Consulta de nuevo el pedido antes de intentar otra acción.';
      });
    } finally {
      widget.enCurso.remove(widget.id);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de entrega')),
      body: SafeArea(child: RefreshIndicator(onRefresh: _load, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_error.isNotEmpty) ...[
            Semantics(liveRegion: true, child: Text(_error)),
            TextButton(onPressed: _busy ? null : _load, child: const Text('Consultar pedido')),
          ] else if (order != null) ...[
            Text('Pedido ${_referencia(order.id)}', style: Theme.of(context).textTheme.headlineSmall),
            Card(child: ExpansionTile(
              title: const Text('Consultar referencia completa'),
              children: [Padding(padding: const EdgeInsets.all(16), child: SelectableText(order.id))],
            )),
            const SizedBox(height: 16),
            if (_notice.isNotEmpty) Semantics(liveRegion: true, child: Text(_notice)),
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Entrega', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _EstadoEntrega(order.estado),
                Text('Fecha: ${fechaEntrega(order.creadoEn)}'),
              ],
            ))),
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Destino', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('Dirección: ${order.direccion?.isNotEmpty == true ? order.direccion : 'No disponible'}'),
                Text('Cliente: ${order.clienteId == null ? 'No disponible' : '#${order.clienteId}'}'),
              ],
            ))),
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pedido y pago', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('Total del pedido: ${ApiClient.money(order.totalCentavos)}'),
                const Text('El pago es gestionado por la tienda. Consulta allí cualquier duda.'),
              ],
            ))),
            const SizedBox(height: 16),
            Text('Productos', style: Theme.of(context).textTheme.titleLarge),
            Card(child: order.items.isEmpty
              ? const Padding(padding: EdgeInsets.all(16), child: Text('Productos no disponibles'))
              : Column(children: [for (final item in order.items) ListTile(title: Text(item.nombre), subtitle: Text('Cantidad: ${item.cantidad}'))])),
            const SizedBox(height: 16),
            if (order.estado == 'en_preparacion') FilledButton(onPressed: _busy ? null : () => _accion(order, 'reparto', 'Iniciar reparto'), child: Text(_busy ? 'Enviando…' : 'Iniciar reparto')),
            if (order.estado == 'en_reparto') FilledButton(onPressed: _busy ? null : () => _accion(order, 'entregar', 'Confirmar entrega'), child: Text(_busy ? 'Enviando…' : 'Confirmar entrega')),
          ],
        ],
      ))),
    );
  }
}
