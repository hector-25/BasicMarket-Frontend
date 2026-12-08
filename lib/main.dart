import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/caja_screen.dart';
import 'screens/repartidor_screen.dart';
import 'screens/notifications_screen.dart';
import 'theme.dart';

void main() {
  runApp(BasicMarketApp(api: ApiClient()));
}

class BasicMarketApp extends StatelessWidget {
  const BasicMarketApp({super.key, required this.api});

  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BasicMarket',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Gate(api: api),
    );
  }
}

/// Decide entre acceso y aplicación según la sesión real del servidor. No
/// guarda credenciales ni simula una sesión local.
class Gate extends StatefulWidget {
  const Gate({super.key, required this.api});

  final ApiClient api;

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  SessionUser? _user;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final user = await widget.api.session();
      if (!mounted) return;
      setState(() => _user = const {'cliente', 'cajero', 'repartidor'}.contains(user.rol) ? user : null);
      if (!const {'cliente', 'cajero', 'repartidor'}.contains(user.rol)) await widget.api.logout();
    } catch (_) {
      // Sin sesión previa: se muestra el acceso.
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final user = _user;
    if (user == null) {
      return LoginScreen(api: widget.api, onSignedIn: (value) => setState(() => _user = value));
    }
    if (user.rol == 'cajero') {
      return CajaScreen(api: widget.api, onSignedOut: () => setState(() => _user = null));
    }
    if (user.rol == 'repartidor') {
      return RepartidorScreen(api: widget.api, onLogout: () => setState(() => _user = null));
    }
    return HomeShell(api: widget.api, mostrarVerificacionCorreo: user.rol == 'cliente',
      onSignedOut: () => setState(() => _user = null));
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.api, required this.onSignedOut, this.mostrarVerificacionCorreo = false});

  final ApiClient api;
  final VoidCallback onSignedOut;

  /// Solo el rol cliente puede verificar su correo; cajero, repartidor y
  /// administrador no ven esta acción.
  final bool mostrarVerificacionCorreo;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  Future<void> _logout() async {
    await widget.api.logout();
    widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: switch (_index) {
        0 => CatalogScreen(api: widget.api, onLogout: _logout, onOrderCreated: () => setState(() => _index = 1),
          mostrarVerificacionCorreo: widget.mostrarVerificacionCorreo),
        1 => OrdersScreen(api: widget.api, onLogout: _logout),
        _ => NotificationsScreen(api: widget.api, onLogout: _logout),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Catálogo'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Mis pedidos'),
          NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'Notificaciones'),
        ],
      ),
    );
  }
}
