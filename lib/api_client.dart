import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'debug_trace.dart';

/// Transporte HTTP mínimo e inyectable: las pruebas no abren sockets reales.
class ApiResponse {
  const ApiResponse({required this.status, required this.body, this.setCookies = const []});

  final int status;
  final String body;
  final List<String> setCookies;
}

abstract class Transport {
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body});
}

/// Cliente real. Un HttpClient por petición evita reutilizar el estado de
/// conexión; las cookies se administran manualmente en [ApiClient].
class HttpTransport implements Transport {
  const HttpTransport({this.timeout = const Duration(seconds: 12)});

  final Duration timeout;

  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    final client = HttpClient();
    try {
      final request = await client.openUrl(method, url);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(body);
      }
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join();
      final cookies = <String>[];
      response.headers.forEach((name, values) {
        if (name.toLowerCase() == 'set-cookie') cookies.addAll(values);
      });
      return ApiResponse(status: response.statusCode, body: text, setCookies: cookies);
    } finally {
      client.close(force: true);
    }
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.code});
  final String message;
  final int? status;
  final String? code;

  @override
  String toString() => message;
}

class Product {
  const Product({required this.id, required this.nombre, required this.precio, required this.stockDisponible,
    this.categoria, this.categoriaId, this.imagenUrl, this.descripcion});
  final String id;
  final String nombre;
  final String precio;
  final int stockDisponible;

  /// Campos que el catálogo ya entrega y que la app usa para agrupar y mostrar
  /// la imagen registrada. Son opcionales: si faltan, la interfaz no inventa
  /// categorías ni imágenes.
  final String? categoria;
  final String? categoriaId;
  final String? imagenUrl;
  final String? descripcion;
}

class CartLine {
  const CartLine({required this.productoId, required this.nombre, required this.cantidad,
    required this.precioCentavos, required this.subtotalCentavos, required this.stockDisponible});
  final String productoId;
  final String nombre;
  final int cantidad;
  final String? precioCentavos;
  final String subtotalCentavos;
  final int stockDisponible;
}

class Cart {
  const Cart({required this.items, required this.subtotalCentavos});
  final List<CartLine> items;
  final String subtotalCentavos;
  bool get isEmpty => items.isEmpty;
}

class Cotizacion {
  const Cotizacion({required this.id, required this.estado, required this.vigenteHasta,
    required this.subtotal, required this.descuento, required this.tarifa, required this.total});
  final String id, estado, subtotal, descuento, tarifa, total;
  final DateTime vigenteHasta;
  bool get vigente => estado == 'emitida' && DateTime.now().isBefore(vigenteHasta);
}

class OrderItem {
  const OrderItem({required this.nombre, required this.cantidad, required this.precioCentavos});
  final String nombre;
  final int cantidad;
  final String precioCentavos;
}

class Order {
  const Order({required this.id, required this.estado, required this.modalidad, required this.totalCentavos,
    required this.creadoEn, this.items = const [], this.direccion, this.historial = const [], this.pendingReservation = false,
    this.cobroProtegido = false, this.clienteId, this.repartidorId});
  final String id;
  final String estado;
  final String modalidad;
  final String totalCentavos;
  final String creadoEn;
  final List<OrderItem> items;
  final String? direccion;
  final List<String> historial;

  /// Identidad visible solo para personal autorizado; el cliente no la recibe.
  final String? clienteId;

  /// Repartidor actual del pedido, cuando el servidor lo expone.
  final String? repartidorId;

  /// Verdadero si el servidor no pudo confirmar la reserva de inventario.
  /// No significa que el pedido haya fallado ni que esté pagado.
  final bool pendingReservation;

  /// Verdadero si existe un cobro registrado que impide cancelar. La interfaz
  /// solo evita ofrecer la acción; el servidor vuelve a validarla.
  final bool cobroProtegido;
}

class Payment {
  const Payment({required this.metodo, required this.estado, required this.importeCentavos});
  final String metodo;
  final String estado;
  final String importeCentavos;
}

class SessionUser {
  const SessionUser({required this.id, required this.rol});
  final String id;
  final String rol;
}

/// Notificación persistida por el servicio de Notificaciones. `estado` distingue
/// `simulada` (outbox local) de un envío real futuro; la interfaz lo muestra.
class AppNotification {
  const AppNotification({required this.evento, required this.canal, required this.estado,
    required this.asunto, required this.mensaje, required this.creadaEn});
  final String evento;
  final String canal;
  final String estado;
  final String asunto;
  final String mensaje;
  final String creadaEn;
}

/// Cliente del API Gateway. Nunca habla con MySQL ni con los microservicios:
/// todas las rutas salen del Gateway y la sesión viaja como cookie.
class ApiClient {
  ApiClient({Uri? baseUrl, Transport? transport, this.mobileOrigin = 'basicmarket://movil'})
      : baseUrl = baseUrl ?? Uri.parse(const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:4000')),
        transport = transport ?? const HttpTransport() {
    final active = this.transport;
    DebugTrace.log('config', {
      'url': '${this.baseUrl.scheme}://${this.baseUrl.authority}',
      'origen': mobileOrigin,
      'transporte': active.runtimeType.toString(),
      'timeoutMs': active is HttpTransport ? active.timeout.inMilliseconds : null,
    });
  }

  final Uri baseUrl;
  final Transport transport;
  final String mobileOrigin;
  final Map<String, String> _cookies = {};
  final Random _random = Random.secure();

  String? get csrf => _cookies['bm_csrf'];
  bool get hasSession => _cookies.containsKey('bm_access');

  static String money(String centavos) {
    final value = int.tryParse(centavos);
    if (value == null) return '—';
    return 'USD ${(value / 100).toStringAsFixed(2)}';
  }

  /// Clave de idempotencia por intento de compra: UUID v4 generado en el
  /// dispositivo. Repetir la misma clave no crea un segundo pedido.
  String newIdempotencyKey() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<Map<String, dynamic>> request(String method, String path, {Object? body, int? expectedStatus, bool storeCookies = true}) async {
    final mutation = method != 'GET';
    final headers = <String, String>{'accept': 'application/json'};
    if (_cookies.isNotEmpty) {
      headers['cookie'] = _cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
    }
    if (mutation) {
      // El servidor exige origen permitido y doble envío CSRF también desde la
      // app; el token se copia de la cookie legible emitida por Auth.
      headers['origin'] = mobileOrigin;
      if (csrf != null) headers['x-csrf-token'] = csrf!;
    }
    final payload = body == null ? null : jsonEncode(body);
    final url = baseUrl.resolve(path);
    // Ruta sin cadena de consulta: nunca se registran parámetros ni cuerpos.
    final safeUrl = '${url.scheme}://${url.authority}${url.path}';
    final transportActual = transport;
    final timeoutMs = transportActual is HttpTransport ? transportActual.timeout.inMilliseconds : null;
    final clock = Stopwatch()..start();
    DebugTrace.log('peticion', {'metodo': method, 'url': safeUrl, 'timeoutMs': timeoutMs});
    late final ApiResponse response;
    try {
      response = await transportActual.send(method, url, headers: headers, body: payload);
    } on SocketException catch (error) {
      DebugTrace.log('conexion_fallida', {
        'metodo': method, 'url': safeUrl, 'excepcion': 'SocketException',
        'osError': error.osError?.errorCode, 'ms': clock.elapsedMilliseconds,
        'timeoutMs': timeoutMs,
        // En un dispositivo físico el host no es el teléfono: se necesita túnel.
        'pista': _isLocalHost(url) ? 'adb reverse tcp:${url.port} tcp:${url.port}' : null,
      });
      throw const ApiException('No hay conexión con el servidor.');
    } on TimeoutException catch (_) {
      DebugTrace.log('tiempo_agotado', {
        'metodo': method, 'url': safeUrl, 'excepcion': 'TimeoutException',
        'ms': clock.elapsedMilliseconds, 'timeoutMs': timeoutMs,
      });
      throw const ApiException('El servidor tardó demasiado en responder.');
    } on HttpException catch (_) {
      DebugTrace.log('conexion_fallida', {
        'metodo': method, 'url': safeUrl, 'excepcion': 'HttpException',
        'ms': clock.elapsedMilliseconds, 'timeoutMs': timeoutMs,
        'pista': _isLocalHost(url) ? 'adb reverse tcp:${url.port} tcp:${url.port}' : null,
      });
      throw const ApiException('No hay conexión con el servidor.');
    } catch (error) {
      DebugTrace.log('transporte_error', {
        'metodo': method, 'url': safeUrl, 'excepcion': error.runtimeType.toString(),
        'ms': clock.elapsedMilliseconds,
      });
      rethrow;
    }
    DebugTrace.log('respuesta', {
      'metodo': method, 'url': safeUrl, 'http': response.status,
      'ms': clock.elapsedMilliseconds, 'setCookies': response.setCookies.length,
    });
    try {
      if (storeCookies) _store(response.setCookies);
    } catch (error) {
      DebugTrace.log('cookies_error', {'excepcion': error.runtimeType.toString()});
      throw const ApiException('No se pudo guardar la sesión.');
    }
    if (response.status == 401) throw const ApiException('Tu sesión terminó. Inicia sesión de nuevo.', status: 401);
    if (response.status < 200 || response.status >= 300) {
      String message = 'No se pudo completar la operación.';
      String? code;
      if (response.body.isNotEmpty) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic> && decoded['error'] is String) message = decoded['error'] as String;
          if (decoded is Map<String, dynamic> && decoded['codigo'] == 'PAGO_NO_EXISTE') code = 'PAGO_NO_EXISTE';
        } catch (_) {
          // Respuesta sin JSON: se conserva el mensaje genérico.
        }
      }
      throw ApiException(message, status: response.status, code: code);
    }
    if (expectedStatus != null && response.status != expectedStatus) {
      throw ApiException('Respuesta inesperada del servidor.', status: response.status);
    }
    if (response.body.isEmpty) return const {};
    late final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (error) {
      // Solo longitud y posición: nunca el contenido de la respuesta.
      DebugTrace.log('json_invalido', {
        'url': safeUrl, 'http': response.status,
        'bytes': response.body.length, 'posicion': error.offset,
      });
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    if (decoded is! Map<String, dynamic>) {
      DebugTrace.log('json_inesperado', {'url': safeUrl, 'tipo': decoded.runtimeType.toString()});
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return decoded;
  }

  static bool _isLocalHost(Uri url) => url.host == '127.0.0.1' || url.host == 'localhost';

  void _store(List<String> setCookies) {
    final saved = <String>[];
    final removed = <String>[];
    for (final header in setCookies) {
      final pair = header.split(';').first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      final name = pair.substring(0, index);
      final value = pair.substring(index + 1);
      if (!name.startsWith('bm_')) continue;
      if (value.isEmpty) {
        _cookies.remove(name);
        removed.add(name);
      } else {
        _cookies[name] = value;
        saved.add(name);
      }
    }
    // Solo nombres de cookie: los valores son secretos de sesión.
    if (saved.isNotEmpty || removed.isNotEmpty) {
      DebugTrace.log('cookies_guardadas', {
        'guardadas': saved.isEmpty ? null : saved.join(','),
        'eliminadas': removed.isEmpty ? null : removed.join(','),
      });
    }
  }

  Future<void> register({required String nombre, required String apellido, required String correo, required String telefono, required String contrasena}) async {
    final data = await request('POST', '/api/auth/register', expectedStatus: 201, storeCookies: false, body: {
      'nombre': nombre, 'apellido': apellido, 'correo': correo,
      'telefono': telefono, 'contrasena': contrasena,
    });
    if (data['mensaje'] != 'Registro recibido. Puedes intentar iniciar sesión.') {
      throw const ApiException('Respuesta inesperada del servidor.');
    }
  }

  Future<SessionUser> login(String correo, String contrasena) async {
    final data = await request('POST', '/api/auth/login', body: {'correo': correo, 'contrasena': contrasena});
    final user = data['usuario'];
    if (user is! Map<String, dynamic>) {
      // Solo nombres de campo, nunca valores.
      DebugTrace.log('sesion_sin_usuario', {'claves': data.keys.take(8).join(',')});
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    if (user['id'] is! String || user['rol'] is! String) {
      DebugTrace.log('sesion_incompleta', {
        'tipoId': user['id'].runtimeType.toString(),
        'tipoRol': user['rol'].runtimeType.toString(),
      });
      throw const ApiException('Respuesta inesperada del servidor.');
    }
    return SessionUser(id: user['id'] as String, rol: user['rol'] as String);
  }

  Future<SessionUser> session() async {
    final data = await request('GET', '/api/auth/session');
    final user = data['usuario'];
    if (user is! Map<String, dynamic> || user['id'] is! String || user['rol'] is! String) {
      DebugTrace.log('sesion_no_restaurada', {'claves': data.keys.take(8).join(',')});
      throw const ApiException('Sesión no disponible.');
    }
    return SessionUser(id: user['id'] as String, rol: user['rol'] as String);
  }

  Future<void> logout() async {
    try {
      await request('POST', '/api/auth/logout');
    } finally {
      _cookies.clear();
    }
  }

  /// Recuperación de contraseña (etapa 4.3). El servidor responde siempre de
  /// forma genérica: la app nunca revela si la cuenta existe ni recibe datos
  /// de la cuenta. No se guardan cookies de esta petición: no crea sesión.
  Future<void> requestPasswordRecovery(String correo) async {
    await request('POST', '/api/auth/password-recovery/request',
        expectedStatus: 202, storeCookies: false, body: {'correo': correo});
  }

  Future<void> confirmPasswordRecovery({required String correo, required String codigo, required String contrasena}) async {
    await request('POST', '/api/auth/password-recovery/confirm', expectedStatus: 200, storeCookies: false,
        body: {'correo': correo, 'codigo': codigo, 'contrasena': contrasena});
  }

  /// Estado voluntario de verificación del correo de la sesión actual. Exige
  /// sesión: el 401 se informa con el mismo [ApiException] de [request].
  Future<bool> verificationStatus() async {
    final data = await request('GET', '/api/auth/email-verifications/status', expectedStatus: 200);
    final verificado = data['verificado'];
    if (verificado is! bool) throw const ApiException('Respuesta inesperada del servidor.');
    return verificado;
  }

  Future<void> requestEmailVerification() =>
      request('POST', '/api/auth/email-verifications/resend', expectedStatus: 202);

  Future<void> confirmEmailVerification(String codigo) =>
      request('POST', '/api/auth/email-verifications/confirm', expectedStatus: 200, body: {'codigo': codigo});

  Future<List<Product>> products() async {
    final data = await request('GET', '/api/catalogo/productos');
    final items = data['items'];
    if (items is! List) throw const ApiException('Catálogo no disponible.');
    return items.whereType<Map<String, dynamic>>().map((item) => Product(
      id: item['id'] as String,
      nombre: item['nombre'] as String? ?? 'Producto',
      precio: item['precio'] as String? ?? '0.00',
      stockDisponible: item['stockDisponible'] as int? ?? 0,
      // Se aceptan solo cadenas; un campo ausente o de otro tipo se ignora.
      categoria: item['categoria'] is String ? item['categoria'] as String : null,
      categoriaId: item['categoriaId'] is String ? item['categoriaId'] as String : null,
      imagenUrl: item['imagenUrl'] is String ? item['imagenUrl'] as String : null,
      descripcion: item['descripcion'] is String ? item['descripcion'] as String : null,
    )).toList();
  }

  Future<Cart> cart() async {
    final data = await request('GET', '/api/pedidos/carrito');
    final items = data['items'];
    if (items is! List) throw const ApiException('Carrito no disponible.');
    return Cart(
      subtotalCentavos: data['subtotalCentavos'] as String? ?? '0',
      items: items.whereType<Map<String, dynamic>>().map((item) => CartLine(
        productoId: item['productoId'] as String,
        nombre: item['nombre'] as String? ?? 'Producto',
        cantidad: item['cantidad'] as int? ?? 0,
        precioCentavos: _cartPrice(item),
        subtotalCentavos: item['subtotalCentavos'] as String? ?? '0',
        stockDisponible: item['stockDisponible'] as int? ?? 0,
      )).toList(),
    );
  }

  static String? _cartPrice(Map<String, dynamic> item) {
    final cents = item['precioCentavos'];
    if (cents is String && RegExp(r'^\d+$').hasMatch(cents)) return cents;
    final price = item['precio'];
    if (price is! String) return null;
    final match = RegExp(r'^(\d+)\.(\d{2})$').firstMatch(price);
    if (match == null) return null;
    return (BigInt.parse(match[1]!) * BigInt.from(100) + BigInt.parse(match[2]!)).toString();
  }

  Future<void> addToCart(String productoId, int cantidad) =>
      request('POST', '/api/pedidos/carrito/items', body: {'productoId': productoId, 'cantidad': cantidad});

  Future<void> updateCartLine(String productoId, int cantidad) =>
      request('PUT', '/api/pedidos/carrito/items/$productoId', body: {'cantidad': cantidad});

  Future<void> removeCartLine(String productoId) => request('DELETE', '/api/pedidos/carrito/items/$productoId');

  Future<void> clearCart() => request('DELETE', '/api/pedidos/carrito');

  Future<Map<String, dynamic>> previewCoupon(String codigo) =>
      request('POST', '/api/pedidos/carrito/cupon', body: {'codigo': codigo});

  Future<Cotizacion> cotizar({required String modalidad, String? direccion, String? cupon}) async {
    final data = await request('POST', '/api/pedidos/cotizaciones', body: {
      'modalidad': modalidad, 'direccion': direccion, 'metodoPago': 'efectivo', 'cupon': cupon,
    });
    final quote = data['cotizacion'];
    if (quote is! Map<String, dynamic>) throw const ApiException('Cotización no disponible.');
    final id = quote['id'];
    final estado = quote['estado'];
    final expiry = quote['vigenteHasta'];
    final amounts = ['subtotalCentavos', 'descuentoCentavos', 'tarifaCentavos', 'totalCentavos'];
    if (id is! String || id.isEmpty || estado is! String || expiry is! String ||
        DateTime.tryParse(expiry) == null || amounts.any((key) =>
          quote[key] is! String || !RegExp(r'^\d+$').hasMatch(quote[key] as String))) {
      throw const ApiException('Cotización no disponible.');
    }
    return Cotizacion(id: id, estado: estado, vigenteHasta: DateTime.parse(expiry),
      subtotal: quote['subtotalCentavos'] as String, descuento: quote['descuentoCentavos'] as String,
      tarifa: quote['tarifaCentavos'] as String, total: quote['totalCentavos'] as String);
  }

  Future<Order> aprobarCotizacion(String id, String clave) async {
    await request('POST', '/api/pedidos/cotizaciones/${Uri.encodeComponent(id)}/aprobar', body: {'clave': clave});
    // El contrato de éxito aún no está definido: una respuesta 2xx no demuestra
    // por sí sola qué pedido se creó ni permite liberar el bloqueo.
    throw const ApiException('Resultado de aprobación no verificable.');
  }

  /// El servidor valida precios, stock y método; la interfaz mantiene la
  /// transferencia cerrada hasta verificar la integración completa.
  Future<Order> checkout({required String clave, required String modalidad, String? direccion, String? cupon, String metodoPago = 'efectivo'}) async {
    if (!const {'efectivo', 'transferencia'}.contains(metodoPago)) {
      throw const ApiException('Método de pago no disponible.');
    }
    final data = await request('POST', '/api/pedidos', body: {
      'clave': clave,
      'modalidad': modalidad,
      'direccion': modalidad == 'domicilio' ? direccion : null,
      'metodoPago': metodoPago,
      'cupon': cupon,
    });
    final order = data['pedido'];
    if (order is! Map<String, dynamic>) throw const ApiException('Respuesta inesperada del servidor.');
    return _order(order, pendingReservation: data['estado'] == 'pendiente_reconciliacion');
  }

  Future<List<Order>> orders() async {
    final data = await request('GET', '/api/pedidos');
    final items = data['items'];
    if (items is! List) throw const ApiException('Pedidos no disponibles.');
    return items.whereType<Map<String, dynamic>>().map((item) => Order(
      id: item['id'] as String,
      estado: item['estado'] as String? ?? '',
      modalidad: item['modalidad'] as String? ?? '',
      totalCentavos: item['totalCentavos'] as String? ?? '',
      creadoEn: item['creadoEn'] as String? ?? '',
      direccion: item['direccion'] as String?,
      clienteId: item['clienteId'] as String?,
      repartidorId: item['repartidorId'] as String?,
    )).toList();
  }

  /// Acciones del repartidor. El servidor comprueba la asignación y el rol en
  /// cada llamada; la interfaz no decide la autorización.
  Future<Order> repartidorAction(String id, String accion, {String motivo = 'actualizacion_repartidor'}) async {
    if (!const {'reparto', 'entregar'}.contains(accion)) {
      throw const ApiException('Acción no disponible.');
    }
    final data = await request('POST', '/api/pedidos/$id/estado', body: {'accion': accion, 'motivo': motivo});
    final order = data['pedido'];
    if (order is! Map<String, dynamic>) throw const ApiException('Pedido no disponible.');
    return _order(order);
  }

  /// Historial propio del cliente. El servicio filtra por su sesión.
  Future<List<AppNotification>> notifications() async {
    final data = await request('GET', '/api/notificaciones');
    final items = data['items'];
    if (items is! List) throw const ApiException('Notificaciones no disponibles.');
    return items.whereType<Map<String, dynamic>>().map((item) => AppNotification(
      evento: item['evento'] as String? ?? '',
      canal: item['canal'] as String? ?? '',
      estado: item['estado'] as String? ?? '',
      asunto: item['asunto'] as String? ?? '',
      mensaje: item['mensaje'] as String? ?? '',
      creadaEn: item['creadaEn'] as String? ?? '',
    )).toList();
  }

  Future<Order> order(String id) async {
    final data = await request('GET', '/api/pedidos/$id');
    final order = data['pedido'];
    if (order is! Map<String, dynamic>) throw const ApiException('Pedido no disponible.');
    return _order(order);
  }

  /// null significa ausencia confirmada por 404; errores y timeouts no son ausencia.
  Future<Payment?> paymentForOrder(String id, {required String totalCentavos}) async {
    try {
      final data = await request('GET', '/api/pagos/pedido/${Uri.encodeComponent(id)}');
      final payment = data['pago'];
      const statesByMethod = <String, Set<String>>{
        'efectivo': {'preparado', 'incierto', 'pagado'},
        'transferencia': {'pendiente_comprobante', 'pendiente_revision', 'rechazado', 'incierto', 'pagado'},
      };
      int? cents(Object? value) {
        if (value is! int && value is! String) return null;
        final text = '$value';
        if (!RegExp(r'^\d+$').hasMatch(text)) return null;
        final parsed = int.tryParse(text);
        return parsed != null && parsed <= 9007199254740991 ? parsed : null;
      }
      if (payment is! Map<String, dynamic> || payment['pedidoId'] != id ||
          payment['id'] is! String || (payment['id'] as String).isEmpty ||
          !statesByMethod.containsKey(payment['metodo']) ||
          !statesByMethod[payment['metodo']]!.contains(payment['estado']) || cents(totalCentavos) == null ||
          cents(payment['importeCentavos']) == null || cents(payment['importeCentavos']) != cents(totalCentavos)) {
        throw const ApiException('Estado del pago no disponible.');
      }
      return Payment(metodo: payment['metodo'] as String, estado: payment['estado'] as String,
          importeCentavos: '${payment['importeCentavos']}');
    } on ApiException catch (error) {
      if (error.status == 404 && error.code == 'PAGO_NO_EXISTE') return null;
      rethrow;
    }
  }

  Future<Order> cancelOrder(String id) async {
    final data = await request('POST', '/api/pedidos/$id/cancelar', body: {'motivo': 'cancelacion_cliente'});
    final order = data['pedido'];
    if (order is! Map<String, dynamic>) throw const ApiException('Pedido no disponible.');
    return _order(order);
  }

  Order _order(Map<String, dynamic> data, {bool pendingReservation = false}) {
    final items = data['items'];
    final historial = data['historial'];
    return Order(
      id: data['id'] as String,
      estado: data['estado'] as String? ?? '',
      modalidad: data['modalidad'] as String? ?? '',
      totalCentavos: data['totalCentavos'] as String? ?? '',
      creadoEn: data['creadoEn'] as String? ?? '',
      direccion: data['direccion'] as String?,
      pendingReservation: pendingReservation,
      cobroProtegido: data['cobroProtegido'] == true,
      clienteId: data['clienteId'] as String?,
      repartidorId: data['repartidorId'] as String?,
      items: items is List ? items.whereType<Map<String, dynamic>>().map((item) => OrderItem(
        nombre: item['nombre'] as String? ?? 'Producto',
        cantidad: item['cantidad'] as int? ?? 0,
        precioCentavos: item['precioCentavos'] as String? ?? '',
      )).toList() : const [],
      historial: historial is List ? historial.whereType<Map<String, dynamic>>()
        .map((entry) => historyLabel(entry['accion'] as String? ?? '', entry['motivo'] as String? ?? '')).toList() : const [],
    );
  }
}

/// Etiquetas visibles de los estados del pedido; ninguna oculta un estado real.
const orderStates = <String, String>{
  'pendiente_confirmacion': 'Pendiente de confirmación',
  'pendiente_reconciliacion': 'Reserva por confirmar',
  'confirmado': 'Confirmado',
  'en_preparacion': 'En preparación',
  'listo_retiro': 'Listo para retiro',
  'en_reparto': 'En reparto',
  'entregado': 'Entregado',
  'cancelado': 'Cancelado',
};

String stateLabel(String estado) => orderStates[estado] ?? estado;

/// Acciones del historial que el cliente puede ver. Las acciones internas de
/// reserva y cobro se traducen; nunca se muestra el nombre técnico crudo.
const historyActions = <String, String>{
  'confirmar': 'Pedido confirmado',
  'preparar': 'Pedido en preparación',
  'listo': 'Pedido listo para retiro',
  'reparto': 'Pedido en reparto',
  'entregar': 'Pedido entregado',
  'cancelar': 'Pedido cancelado',
  'reconciliar': 'Reserva de inventario revisada',
  'preparar_reserva': 'Reserva de inventario solicitada',
  'reserva_incierta': 'Reserva de inventario por confirmar',
  'consumo_pendiente': 'Entrega registrada; inventario por confirmar',
  'cobro_retenido': 'Pago en efectivo registrado',
  'cobro_registrado': 'Pago en efectivo confirmado',
  'cobro_incierto': 'Pago en efectivo por confirmar',
};

/// Motivos técnicos conocidos. Un motivo libre escrito por la tienda se
/// conserva tal cual para no ocultar información al cliente.
const historyReasons = <String, String>{
  'solicitud_cliente': 'solicitud del cliente',
  'resultado_no_verificado': 'resultado pendiente de verificación',
  'cancelacion_solicitada': 'solicitud del cliente',
  'cancelacion_cliente': 'solicitud del cliente',
  'efectivo_recibido': 'efectivo recibido en tienda',
  'pedido_cancelado': 'pedido cancelado',
  'precio_cambiado': 'el precio cambió',
  'sin_existencias': 'sin existencias',
  'reserva_rechazada': 'reserva rechazada',
  'reserva_perdida': 'reserva vencida',
  'pedido_recibido': 'pedido recibido en tienda',
};

/// Texto legible del historial: título de la acción y, si se conoce, el motivo.
String historyLabel(String accion, String motivo) {
  final title = historyActions[accion] ?? 'Actualización del pedido';
  final reason = historyReasons[motivo] ?? motivo.trim();
  return reason.isEmpty ? title : '$title: $reason';
}
