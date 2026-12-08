import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../operacion_pendiente.dart';

/// Convierte USD con un único separador decimal sin usar coma flotante.
String? usdACentavos(String text) {
  final match = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$').firstMatch(text);
  if (match == null) return null;
  return (BigInt.parse(match.group(1)!) * BigInt.from(100) +
          BigInt.parse((match.group(2) ?? '').padRight(2, '0')))
      .toString();
}

class CajaOperaciones extends StatefulWidget {
  const CajaOperaciones({super.key, required this.api, required this.caja, required this.cajaVerificada, required this.onChanged, this.store = const OperacionPendiente(), this.seccion = 'todo'});
  final ApiClient api;
  final Map<String, dynamic>? caja;
  final bool cajaVerificada;
  final Future<void> Function() onChanged;
  final OperacionPendiente store;
  final String seccion;
  @override
  State<CajaOperaciones> createState() => _CajaOperacionesState();
}

class _CajaOperacionesState extends State<CajaOperaciones> {
  final amount = TextEditingController();
  final received = TextEditingController();
  final search = TextEditingController();
  String? pending;
  bool canReconcileSale = false;
  bool ready = false;
  bool busy = false;
  String message = '';
  List<Map<String, dynamic>> products = [];
  final Map<String, int> lines = {};
  final Map<String, String> names = {};
  Map<String, dynamic>? quote;
  Map<String, dynamic>? result;

  @override
  void initState() { super.initState(); restore(); }
  @override
  void dispose() { amount.dispose(); received.dispose(); search.dispose(); super.dispose(); }
  Future<void> restore() async {
    try {
      final key = await widget.store.read();
      if (mounted) setState(() { pending = key; ready = true; });
    } catch (_) {
      if (mounted) setState(() => message = 'No se puede comprobar el almacenamiento. Operaciones bloqueadas.');
    }
  }
  bool confirmed(dynamic data, [String? expected]) {
    if (data is! Map) return false;
    final sale = data['venta'];
    final box = data['caja'];
    final id = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final saleOk = sale is Map && sale['id'] is String && id.hasMatch(sale['id'] as String) && sale['estado'] == 'completada' && sale['totalCentavos'] is String && validAmount(sale['totalCentavos'] as String);
    final openOk = box is Map && box['id'] is String && id.hasMatch(box['id'] as String) && box['estado'] == 'abierta';
    final closeOk = box is Map && box['id'] is String && id.hasMatch(box['id'] as String) && box['estado'] == 'cerrada';
    return expected == 'venta' ? saleOk : expected == 'apertura' ? openOk : expected == 'cierre' ? closeOk : saleOk || openOk || closeOk;
  }
  bool get blocked => !ready || pending != null || busy || !widget.cajaVerificada;
  bool validAmount(String value) => RegExp(r'^\d+$').hasMatch(value);
  List<Map<String, dynamic>> get items => lines.entries.map((e) => {'productoId': e.key, 'cantidad': e.value}).toList();
  String money(Object? value) {
    if (value is! String || !validAmount(value)) return 'No disponible';
    final digits = value.replaceFirst(RegExp(r'^0+(?=\d)'), '').padLeft(3, '0');
    return 'USD ${digits.substring(0, digits.length - 2)}.${digits.substring(digits.length - 2)}';
  }
  String moneySigned(Object? value) {
    if (value is String && value.startsWith('-') && validAmount(value.substring(1))) {
      return '-${money(value.substring(1))}';
    }
    return money(value);
  }

  Future<bool> confirm(String text) async => await showDialog<bool>(context: context, builder: (context) => AlertDialog(
    title: const Text('Confirmar operación'), content: Text(text), actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmar')),
    ],
  )) ?? false;

  Future<void> write(String path, Map<String, dynamic> body, String question) async {
    if (blocked || !await confirm(question) || blocked) return;
    setState(() { busy = true; message = ''; result = null; });
    try {
      final key = widget.api.newIdempotencyKey();
      await widget.store.create(key);
      if (mounted) setState(() => pending = key);
      final response = await widget.api.request('POST', path, body: {...body, 'clave': key});
      final expected = path == '/api/pedidos/cajas' ? 'apertura' : path == '/api/pedidos/ventas-presenciales' ? 'venta' : 'cierre';
      if (!confirmed(response, expected)) throw StateError('Resultado no confirmado');
      await widget.store.clear(key);
      if (!mounted) return;
      setState(() { pending = null; result = response; lines.clear(); quote = null; message = 'Operación confirmada por el servidor.'; });
      await widget.onChanged();
    } catch (error) {
      // Un fallo de persistencia o de red nunca autoriza otro intento.
      try { pending = await widget.store.read(); } catch (_) { ready = false; }
      if (mounted) {
        setState(() {
          ready = pending != null ? ready : false;
          if (path == '/api/pedidos/ventas-presenciales' && error is ApiException && error.status == 409) {
            quote = null;
            message = 'La venta presenta un conflicto: el precio o la disponibilidad pueden haber cambiado. Consulta el intento antes de volver a cotizar.';
          } else {
            message = 'No pudimos confirmar la operación. Consulta el intento o contacta a soporte.';
          }
        });
      }
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> recover() async {
    if (busy || pending == null) return;
    setState(() { busy = true; message = ''; canReconcileSale = false; });
    try {
      final key = pending!;
      final data = await widget.api.request('GET', '/api/pedidos/operaciones/$key');
      final op = data['operacion'];
      if (op is Map && op['clave'] == key && op['tipo'] == 'venta' &&
          const {'pendiente', 'incierto'}.contains(op['estado'])) {
        if (mounted) {
          setState(() {
            canReconcileSale = true;
            message = 'La venta sigue por confirmar. Puedes solicitar su recuperación con la misma referencia.';
          });
        }
        return;
      }
      if (op is! Map || op['clave'] != key || op['estado'] != 'completado' ||
          !const {'apertura', 'venta', 'cierre'}.contains(op['tipo']) ||
          !confirmed(op['resultado'], op['tipo'] as String)) {
        throw StateError('Resultado pendiente');
      }
      await widget.store.clear(key);
      if (!mounted) return;
      setState(() { pending = null; result = Map<String, dynamic>.from(op['resultado'] as Map); lines.clear(); quote = null; message = 'Operación confirmada por el servidor.'; });
      await widget.onChanged();
    } catch (_) {
      if (mounted) setState(() => message = 'Resultado por confirmar. Consulta nuevamente o contacta a soporte.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> reconcileSale() async {
    if (busy || pending == null || !canReconcileSale) return;
    final key = pending!;
    setState(() { busy = true; canReconcileSale = false; message = 'Solicitando recuperación de la venta…'; });
    try {
      final data = await widget.api.request('POST', '/api/pedidos/operaciones/${Uri.encodeComponent(key)}/reconciliar', body: <String, dynamic>{});
      final op = data['operacion'];
      if (op is! Map || op['clave'] != key || op['tipo'] != 'venta' ||
          op['estado'] != 'completado' || !confirmed(op['resultado'], 'venta')) {
        throw StateError('Resultado pendiente');
      }
      await widget.store.clear(key);
      if (!mounted) return;
      setState(() { pending = null; result = Map<String, dynamic>.from(op['resultado'] as Map); lines.clear(); quote = null; message = 'Operación confirmada por el servidor.'; });
      await widget.onChanged();
    } catch (_) {
      if (mounted) setState(() => message = 'Resultado por confirmar. Consulta nuevamente o contacta a soporte.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> buscar() async {
    setState(() { busy = true; message = ''; products = []; });
    try {
      final data = await widget.api.request('GET', '/api/catalogo/productos?q=${Uri.encodeQueryComponent(search.text)}');
      if (data['items'] is! List) throw const FormatException();
      if (mounted) setState(() => products = (data['items'] as List).whereType<Map<String, dynamic>>().where((p) => p['id'] is String && p['nombre'] is String).toList());
    } catch (_) { if (mounted) setState(() => message = 'No pudimos cargar los productos.'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> cotizar() async {
    if (blocked || lines.isEmpty) return;
    setState(() { busy = true; quote = null; message = ''; });
    try {
      final data = await widget.api.request('POST', '/api/pedidos/ventas-presenciales/cotizacion', body: {'items': items});
      final value = data['cotizacion'];
      if (value is! Map<String, dynamic> || value['totalCentavos'] is! String ||
          !validAmount(value['totalCentavos'] as String) || value['items'] is! List) {
        throw const FormatException();
      }
      final quotedItems = value['items'] as List;
      final seen = <String>{};
      var sum = BigInt.zero;
      for (final line in quotedItems) {
        if (line is! Map || line['productoId'] is! String || line['nombre'] is! String ||
            line['cantidad'] is! int || lines[line['productoId']] != line['cantidad'] ||
            !seen.add(line['productoId'] as String) || line['precioUnitarioCentavos'] is! String ||
            !validAmount(line['precioUnitarioCentavos'] as String) || line['subtotalCentavos'] is! String ||
            !validAmount(line['subtotalCentavos'] as String)) {
          throw const FormatException();
        }
        final subtotal = BigInt.parse(line['subtotalCentavos'] as String);
        if (subtotal != BigInt.parse(line['precioUnitarioCentavos'] as String) * BigInt.from(line['cantidad'] as int)) {
          throw const FormatException();
        }
        sum += subtotal;
      }
      if (seen.length != lines.length || sum != BigInt.parse(value['totalCentavos'] as String)) {
        throw const FormatException();
      }
      if (mounted) setState(() => quote = value);
    } on FormatException {
      if (mounted) setState(() => message = 'La cotización recibida es inconsistente. Vuelve a validar la venta.');
    } catch (_) { if (mounted) setState(() => message = 'No pudimos verificar la venta. El servicio puede no estar disponible.'); }
    finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    final caja = widget.caja;
    final open = caja?['estado'] == 'abierta' && caja?['id'] is String;
    final cotizacion = quote;
    final receivedCents = usdACentavos(received.text);
    final amountCents = usdACentavos(amount.text);
    final insufficient = cotizacion != null && receivedCents != null &&
        BigInt.parse(receivedCents) < BigInt.parse(cotizacion['totalCentavos'] as String);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Operaciones de caja', style: Theme.of(context).textTheme.titleLarge),
      if (message.isNotEmpty) Semantics(liveRegion: true, child: Text(message)),
      if (pending != null) ...[Text('Resultado por confirmar. Referencia: $pending'), OutlinedButton(onPressed: busy ? null : recover, child: const Text('Consultar operación'))],
      if (pending != null && canReconcileSale) OutlinedButton(onPressed: busy ? null : reconcileSale, child: const Text('Solicitar recuperación de venta')),
      if (result != null) ...[
        const Text('Respuesta confirmada por el servidor.'),
        if (result!['venta'] is Map) Text('Total: ${money(result!['venta']['totalCentavos'])} · Cambio: ${money(result!['venta']['cambioCentavos'])}'),
        if (result!['caja'] is Map && result!['caja']['estado'] == 'cerrada') ...[
          Text('Ingresos: ${money(result!['caja']['ingresosCentavos'])}'),
          Text('Efectivo esperado: ${money(result!['caja']['efectivoEsperadoCentavos'])}'),
          Text('Efectivo contado: ${money(result!['caja']['efectivoContadoCentavos'])}'),
          Text('Diferencia: ${moneySigned(result!['caja']['diferenciaCentavos'])}'),
        ],
      ],
      if (widget.seccion != 'ventas' && widget.cajaVerificada && caja == null) ...[
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Saldo inicial (USD)', errorText: amount.text.isNotEmpty && amountCents == null ? 'Ingresa USD con hasta dos decimales.' : null), onChanged: (_) => setState(() {})),
        FilledButton(onPressed: blocked || amountCents == null ? null : () => write('/api/pedidos/cajas', {'saldoInicialCentavos': amountCents}, '¿Confirmas la apertura de caja?'), child: const Text('Abrir caja')),
      ],
      if (open && widget.seccion != 'caja') ...[
        const Text('La existencia mostrada es informativa; el servidor valida la venta.'),
        TextField(controller: search, decoration: const InputDecoration(labelText: 'Buscar productos')),
        OutlinedButton(onPressed: busy ? null : buscar, child: const Text('Buscar')),
        for (final p in products) Card(margin: const EdgeInsets.symmetric(vertical: 6), child: ListTile(title: Text('${p['nombre']}'), subtitle: Text('Precio: ${p['precio'] ?? 'No disponible'}\nExistencia: ${p['stockDisponible'] ?? 'No disponible'}'), isThreeLine: true, trailing: TextButton(onPressed: blocked ? null : () => setState(() { final id = p['id'] as String; names[id] = p['nombre'] as String; lines[id] = (lines[id] ?? 0) + 1; quote = null; }), child: const Text('Añadir')))),
        const SizedBox(height: 16),
        Text('Venta', style: Theme.of(context).textTheme.titleMedium),
        Card(margin: const EdgeInsets.symmetric(vertical: 8), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (lines.isEmpty) const Text('Aún no hay productos en la venta.'),
          for (final entry in lines.entries) Row(children: [Expanded(child: Text('${names[entry.key]}\nCantidad: ${entry.value}')), IconButton(tooltip: 'Quitar una unidad de ${names[entry.key]}', onPressed: blocked ? null : () => setState(() { if (entry.value <= 1) { lines.remove(entry.key); } else { lines[entry.key] = entry.value - 1; } quote = null; }), icon: const Icon(Icons.remove)), IconButton(tooltip: 'Añadir una unidad de ${names[entry.key]}', onPressed: blocked ? null : () => setState(() { lines[entry.key] = entry.value + 1; quote = null; }), icon: const Icon(Icons.add))]),
        ]))),
        OutlinedButton(onPressed: blocked || lines.isEmpty ? null : cotizar, child: const Text('Validar venta')),
        if (cotizacion != null) ...[
          for (final item in (cotizacion['items'] as List).whereType<Map<String, dynamic>>()) Text('${item['nombre'] ?? 'No disponible'} · ${item['cantidad'] ?? 'No disponible'} · ${money(item['subtotalCentavos'])}'),
          Text('Total confirmado: ${money(cotizacion['totalCentavos'])}'),
          TextField(controller: received, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(
            labelText: 'Efectivo recibido (USD)',
            errorText: insufficient ? 'El efectivo recibido no cubre el total.' : received.text.isNotEmpty && receivedCents == null ? 'Ingresa USD con hasta dos decimales.' : null,
          ), onChanged: (_) => setState(() {})),
          if (receivedCents != null && !insufficient) Text('Cambio estimado: ${money((BigInt.parse(receivedCents) - BigInt.parse(cotizacion['totalCentavos'] as String)).toString())}'),
          FilledButton(onPressed: blocked || receivedCents == null || insufficient ? null : () => write('/api/pedidos/ventas-presenciales', {'cajaId': caja!['id'], 'items': items, 'totalEsperadoCentavos': cotizacion['totalCentavos'], 'efectivoRecibidoCentavos': receivedCents}, '¿Recibiste el efectivo y confirmas la venta por ${money(cotizacion['totalCentavos'])}?'), child: const Text('Registrar venta en efectivo')),
        ],
      ],
      if (open && widget.seccion != 'ventas') ...[
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Efectivo contado (USD)', errorText: amount.text.isNotEmpty && amountCents == null ? 'Ingresa USD con hasta dos decimales.' : null), onChanged: (_) => setState(() {})),
        FilledButton(onPressed: blocked || amountCents == null ? null : () => write('/api/pedidos/cajas/${caja!['id']}/cierre', {'efectivoContadoCentavos': amountCents}, '¿Confirmas el cierre de caja?'), child: const Text('Cerrar caja')),
      ],
    ]);
  }
}
