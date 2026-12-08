import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import 'caja_operaciones.dart';

/// Consulta únicamente los datos autorizados y confirmados por el servidor.
class CajaScreen extends StatefulWidget {
  const CajaScreen({super.key, required this.api, required this.onSignedOut});
  final ApiClient api;
  final VoidCallback onSignedOut;

  @override
  State<CajaScreen> createState() => _CajaScreenState();
}

class _CajaScreenState extends State<CajaScreen> {
  Map<String, dynamic>? caja;
  List<dynamic>? ventas;
  Map<String, dynamic>? venta;
  bool loading = true;
  String? error;
  String? errorVentas;
  bool cargandoVentas = false;
  int seccion = 0;
  final GlobalKey operacionesKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    setState(() { loading = true; error = null; errorVentas = null; caja = null; ventas = null; venta = null; });
    try {
      final data = await widget.api.request('GET', '/api/pedidos/cajas/actual');
      if (!data.containsKey('caja') || (data['caja'] != null && data['caja'] is! Map<String, dynamic>)) throw const FormatException();
      if (mounted) setState(() => caja = data['caja'] as Map<String, dynamic>?);
    } catch (_) {
      if (mounted) setState(() => error = 'No pudimos cargar la caja. El servicio puede no estar disponible.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> cargarVentas(String id) async {
    if (cargandoVentas) return;
    setState(() { cargandoVentas = true; errorVentas = null; ventas = null; venta = null; });
    try {
      final data = await widget.api.request('GET', '/api/pedidos/cajas/${Uri.encodeComponent(id)}/ventas');
      if (data['items'] is! List) throw const FormatException();
      if (mounted) setState(() => ventas = data['items'] as List<dynamic>);
    } catch (_) {
      if (mounted) setState(() => errorVentas = 'No pudimos cargar las ventas.');
    } finally {
      if (mounted) setState(() => cargandoVentas = false);
    }
  }

  void cargarVenta(String id) {
    // La lista de ventas ya contiene el detalle confirmado por el servidor; no
    // se solicita una ruta de venta que el servicio de Pedidos no expone.
    Map<String, dynamic>? encontrada;
    for (final v in ventas ?? const <dynamic>[]) {
      if (v is Map<String, dynamic> && v['id'] == id) { encontrada = v; break; }
    }
    if (encontrada == null) { setState(() => error = 'No pudimos cargar la venta.'); return; }
    setState(() { error = null; venta = encontrada; });
  }

  String dato(Object? value) => value is String || value is num ? '$value' : 'No disponible';
  String referencia(Object? value) {
    if (value is! String || value.isEmpty) return 'No disponible';
    return value.length > 12 ? '${value.substring(0, 8)}…' : value;
  }
  String importe(Object? value) {
    if (value is! String || !RegExp(r'^\d+$').hasMatch(value)) return 'No disponible';
    final digits = value.replaceFirst(RegExp(r'^0+(?=\d)'), '').padLeft(3, '0');
    return 'USD ${digits.substring(0, digits.length - 2)}.${digits.substring(digits.length - 2)}';
  }

  String fecha(Object? value) {
    if (value is! String) return 'No disponible';
    if (!RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false).hasMatch(value)) return value;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return value;
    final ec = parsed.toUtc().subtract(const Duration(hours: 5));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(ec.day)}/${two(ec.month)}/${ec.year} ${two(ec.hour)}:${two(ec.minute)} (Ecuador continental)';
  }

  @override
  Widget build(BuildContext context) {
    final actual = caja;
    final selected = venta;
    return Scaffold(
      appBar: AppBar(title: const Text('BasicMarket'), actions: [
        TextButton.icon(style: TextButton.styleFrom(foregroundColor: brandCard), onPressed: () async { await widget.api.logout(); if (context.mounted) widget.onSignedOut(); }, icon: const Icon(Icons.logout), label: const Text('Salir')),
      ]),
      body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(const ['Inicio', 'Ventas', 'Historial', 'Caja'][seccion], style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Offstage(offstage: seccion != 1 && seccion != 3, child: Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(16), child: CajaOperaciones(key: operacionesKey, api: widget.api, caja: actual, cajaVerificada: !loading && error == null, onChanged: cargar, seccion: seccion == 1 ? 'ventas' : 'caja')))),
        if (seccion == 0) ...[
          Card(color: brandPrimary, margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Punto de venta', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: brandCard)),
            const SizedBox(height: 8),
            const Text('Consulta tu caja y prepara ventas con datos del servidor.', style: TextStyle(color: brandCard)),
            if (!loading && error == null && actual != null) ...[
              const SizedBox(height: 12),
              Text('Caja: ${referencia(actual['id'])}', style: const TextStyle(color: brandCard, fontWeight: FontWeight.w700)),
              Text('Estado: ${dato(actual['estado'])}', style: const TextStyle(color: brandCard)),
            ],
          ]))),
          const SizedBox(height: 16),
          Text('Accesos rápidos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: () => setState(() => seccion = 1), icon: const Icon(Icons.point_of_sale_outlined), label: const Text('Nueva venta')),
            OutlinedButton.icon(onPressed: () => setState(() => seccion = 2), icon: const Icon(Icons.receipt_long_outlined), label: const Text('Ver historial')),
            OutlinedButton.icon(onPressed: () => setState(() => seccion = 3), icon: const Icon(Icons.account_balance_wallet_outlined), label: const Text('Mi caja')),
          ]),
        ],
        if (loading) const Center(child: CircularProgressIndicator()),
        if (error != null) ...[Text(error!, semanticsLabel: error), TextButton(onPressed: cargar, child: const Text('Reintentar'))],
        if (!loading && error == null && actual == null) const Text('No hay una caja abierta.'),
        if (actual != null && seccion == 3) ...[
          const SizedBox(height: 16),
          Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Resumen de caja', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Caja: ${dato(actual['id'])}'), Text('Estado: ${dato(actual['estado'])}'),
            Text('Saldo inicial: ${importe(actual['saldoInicialCentavos'])}'),
            const Text('Los ingresos y el efectivo esperado se muestran al cerrar la caja si el servidor los confirma.'),
          ]))),
        ],
        if (seccion == 1 && !loading && error == null && actual == null) const Text('Abre una caja para preparar una venta.'),
        if (seccion == 2 && actual?['id'] is String) OutlinedButton(onPressed: loading || cargandoVentas ? null : () => cargarVentas(actual!['id'] as String), child: const Text('Consultar ventas de mi caja')),
        if (seccion == 2 && cargandoVentas) const Center(child: CircularProgressIndicator()),
        if (seccion == 2 && errorVentas != null) ...[Text(errorVentas!, semanticsLabel: errorVentas), TextButton(onPressed: actual?['id'] is String ? () => cargarVentas(actual!['id'] as String) : null, child: const Text('Reintentar ventas'))],
        if (seccion == 2 && ventas != null) ...[
          Text('Ventas', style: Theme.of(context).textTheme.titleLarge),
          if (ventas!.isEmpty) const Card(margin: EdgeInsets.symmetric(vertical: 8), child: Padding(padding: EdgeInsets.all(16), child: Text('No hay ventas para esta caja.'))),
          ...ventas!.whereType<Map<String, dynamic>>().map((v) => Card(margin: const EdgeInsets.symmetric(vertical: 6), child: ListTile(
            title: Text('Venta: ${referencia(v['id'])}', style: const TextStyle(color: brandPrimary, fontWeight: FontWeight.w700)),
            subtitle: Text('Estado: ${dato(v['estado'])}\nTotal: ${importe(v['totalCentavos'])}\nFecha: ${fecha(v['creadaEn'])}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: !loading && v['id'] is String ? () => cargarVenta(v['id'] as String) : null,
          ))),
        ],
        if (seccion == 2 && selected != null) ...[
          Card(margin: const EdgeInsets.symmetric(vertical: 8), child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Detalle de venta', style: Theme.of(context).textTheme.titleLarge),
          Text('Venta: ${dato(selected['id'])}'), Text('Estado: ${dato(selected['estado'])}'),
          Text('Total: ${importe(selected['totalCentavos'])}'),
          if (selected['items'] is List) ...(selected['items'] as List).whereType<Map<String, dynamic>>().map((item) => Text('${dato(item['nombre'])} · Cantidad: ${dato(item['cantidad'])} · Subtotal: ${importe(item['subtotalCentavos'])}')),
          ]))),
        ],
      ])),
      bottomNavigationBar: SafeArea(top: false, child: NavigationBar(
        selectedIndex: seccion,
        onDestinationSelected: (value) => setState(() => seccion = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), label: 'Ventas'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Historial'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Caja'),
        ],
      )),
    );
  }
}
