import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_screen.dart';
import 'screens/orders_screen.dart';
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
      setState(() => _user = user.rol == 'cliente' ? user : null);
      if (user.rol != 'cliente') await widget.api.logout();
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
    return HomeShell(api: widget.api, onSignedOut: () => setState(() => _user = null));
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.api, required this.onSignedOut});

  final ApiClient api;
  final VoidCallback onSignedOut;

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
      body: _index == 0
        ? CatalogScreen(api: widget.api, onLogout: _logout, onOrderCreated: () => setState(() => _index = 1))
        : OrdersScreen(api: widget.api, onLogout: _logout),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Catálogo'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Mis pedidos'),
        ],
      ),
    );
  }
}
