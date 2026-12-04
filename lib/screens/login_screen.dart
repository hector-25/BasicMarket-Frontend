import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../debug_trace.dart';
import '../theme.dart';

/// Acceso de clientes ya registrados y verificados. No abre registro público:
/// si la cuenta no es de cliente, se cierra la sesión recién creada.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onSignedIn});

  final ApiClient api;
  final ValueChanged<SessionUser> onSignedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String _error = '';

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final correo = _correo.text.trim();
    final contrasena = _contrasena.text;
    if (correo.isEmpty || contrasena.isEmpty) {
      setState(() => _error = 'Ingresa tu correo y contraseña.');
      return;
    }
    setState(() { _busy = true; _error = ''; });
    try {
      final user = await widget.api.login(correo, contrasena);
      if (user.rol != 'cliente') {
        await widget.api.logout();
        if (!mounted) return;
        setState(() => _error = 'Esta aplicación es para clientes de BasicMarket.');
        return;
      }
      if (!mounted) return;
      widget.onSignedIn(user);
    } on ApiException catch (error) {
      if (!mounted) return;
      DebugTrace.log('login_rechazado', {'http': error.status});
      setState(() => _error = error.status == 401 ? 'Correo o contraseña incorrectos.' : error.message);
    } catch (error) {
      if (!mounted) return;
      DebugTrace.log('login_error', {'excepcion': error.runtimeType.toString()});
      setState(() => _error = 'No se pudo iniciar sesión. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [brandSecondary, brandPrimary], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20)),
                    ),
                    child: Column(children: [
                      Text('BasicMarket', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Container(width: 64, height: 3, color: brandGold),
                      const SizedBox(height: 16),
                      const Text('Compra lo esencial, recíbelo o retíralo en tienda.',
                        textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFE2E8F0), fontSize: 16)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(bottomLeft: Radius.circular(20), bottomRight: Radius.circular(20)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Iniciar sesión', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: brandPrimary)),
                      const SizedBox(height: 20),
                      TextField(
                        key: const Key('correo'),
                        controller: _correo,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Correo'),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        key: const Key('contrasena'),
                        controller: _contrasena,
                        obscureText: _obscure,
                        // Evita que el teclado altere la contraseña (mayúsculas
                        // automáticas, corrección o comillas tipográficas).
                        autocorrect: false,
                        enableSuggestions: false,
                        textCapitalization: TextCapitalization.none,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          suffixIcon: IconButton(
                            key: const Key('toggle-contrasena'),
                            tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                            icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                      ),
                      if (_error.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Semantics(liveRegion: true, child: Text(_error, style: const TextStyle(color: Color(0xFFB00020), fontWeight: FontWeight.w600))),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Entrar'),
                      ),
                      const SizedBox(height: 12),
                      const Text('El registro público no está disponible. Si olvidaste tu contraseña, contacta a la tienda.',
                        style: TextStyle(fontSize: 13, color: brandSecondary)),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
