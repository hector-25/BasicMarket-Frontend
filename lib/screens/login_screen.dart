import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../debug_trace.dart';
import '../theme.dart';
import '../widgets/brand_widgets.dart';
import 'password_recovery_screen.dart';
import 'register_screen.dart';

/// El acceso candidato permanece oculto hasta su aprobación y configuración.
const bool registroCandidatoVisible = true;

/// La recuperación de contraseña está construida y se muestra; el servidor
/// decide con sus flags si atiende la operación.
const bool recuperacionVisible = true;

/// Acceso de clientes, cajeros y repartidores; el administrador usa AdminWeb.
/// La autenticación, la sesión y la navegación por rol no cambian en esta
/// etapa: solo se renueva la presentación.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.api, required this.onSignedIn,
    this.mostrarRegistroCandidato = registroCandidatoVisible,
    this.mostrarRecuperacion = recuperacionVisible});

  final ApiClient api;
  final ValueChanged<SessionUser> onSignedIn;
  final bool mostrarRegistroCandidato;
  final bool mostrarRecuperacion;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String _error = '';
  String _notice = '';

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
    setState(() { _busy = true; _error = ''; _notice = ''; });
    try {
      final user = await widget.api.login(correo, contrasena);
      if (!const {'cliente', 'cajero', 'repartidor'}.contains(user.rol)) {
        await widget.api.logout();
        if (!mounted) return;
        setState(() => _error = 'Esta cuenta no tiene acceso a esta aplicación.');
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

  /// Abre la recuperación de contraseña. El acceso no se inicia solo: al
  /// volver con éxito únicamente se muestra un aviso.
  Future<void> _openRecovery() async {
    final restored = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => PasswordRecoveryScreen(api: widget.api)),
    );
    if (!mounted || restored != true) return;
    setState(() {
      _error = '';
      _notice = 'Contraseña actualizada. Inicia sesión con tu contraseña nueva.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final wide = viewport.width >= 900;

    return Scaffold(
      backgroundColor: brandBackground,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDF2F8), brandBackground],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              // El desplazamiento evita desbordes cuando aparece el teclado.
              padding: EdgeInsets.only(bottom: keyboard),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 40 : 20,
                    vertical: 28,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 1020 : 460),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Expanded(flex: 6, child: _BrandPanel()),
                                const SizedBox(width: 40),
                                Expanded(flex: 5, child: _formCard(context)),
                              ],
                            )
                          : _formCard(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _formCard(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: brandCard,
        borderRadius: BorderRadius.circular(BrandRadius.card + 4),
        border: Border.all(color: brandBorder),
        boxShadow: const [
          BoxShadow(color: Color(0x1410283F), blurRadius: 32, offset: Offset(0, 18)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
            child: Column(
              children: const [BrandLogo(height: 54), SizedBox(height: 12), GoldRule(width: 64)],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [brandSecondary, brandPrimary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Bienvenido de nuevo',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, height: 1.2),
                ),
                SizedBox(height: 4),
                Text(
                  'Ingresa con tu cuenta para continuar.',
                  style: TextStyle(fontSize: 14, color: Color(0xFFD8E3EE)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('correo'),
                    controller: _correo,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Correo',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const Key('contrasena'),
                    controller: _contrasena,
                    enabled: !_busy,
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
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        key: const Key('toggle-contrasena'),
                        tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                        icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: BrandMessage(message: _error, icon: Icons.error_outline, isError: true),
                    ),
                  ],
                  if (_notice.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: BrandMessage(message: _notice, icon: Icons.check_circle_outline),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(brandPrimary),
                                ),
                              ),
                              SizedBox(width: 10),
                              Text('Ingresando…'),
                            ],
                          )
                        : const Text('Entrar'),
                  ),
                  const SizedBox(height: 18),
                  if (widget.mostrarRecuperacion)
                    TextButton(
                      key: const Key('abrir-recuperacion'),
                      onPressed: _busy ? null : _openRecovery,
                      child: const Text('¿Olvidaste tu contraseña?'),
                    ),
                  if (widget.mostrarRegistroCandidato)
                    TextButton(
                      key: const Key('abrir-registro'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => RegisterScreen(api: widget.api)),
                      ),
                      child: const Text('Crear cuenta'),
                    ),
                  BrandNote(
                    message: widget.mostrarRecuperacion
                        ? 'Recupera tu contraseña desde este acceso. Si tu correo no está verificado, pide ayuda a la tienda.'
                        : widget.mostrarRegistroCandidato
                            ? 'Si olvidaste tu contraseña, contacta a la tienda.'
                            : 'El registro público no está disponible. Si olvidaste tu contraseña, contacta a la tienda.',
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Acceso para clientes, cajeros y repartidores.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: brandTextMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Presentación de marca para pantallas amplias; se oculta en móvil para no
/// competir con el formulario.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [brandSecondary, brandPrimary, brandPrimaryDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(BrandRadius.card + 4),
        boxShadow: const [
          BoxShadow(color: Color(0x1F10283F), blurRadius: 40, offset: Offset(0, 24)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(BrandRadius.field),
            ),
            child: const BrandLogo(height: 56),
          ),
          const SizedBox(height: 28),
          const GoldRule(width: 72),
          const SizedBox(height: 20),
          const Text(
            'Todo lo esencial,\nen un solo lugar.',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white, height: 1.18),
          ),
          const SizedBox(height: 12),
          const Text(
            'Compra lo esencial, recíbelo o retíralo en tienda.',
            style: TextStyle(fontSize: 15, color: Color(0xFFCBD9E6), height: 1.45),
          ),
          const SizedBox(height: 28),
          const _BrandFeature(icon: Icons.storefront_outlined, label: 'Catálogo de productos básicos'),
          const SizedBox(height: 14),
          const _BrandFeature(icon: Icons.local_shipping_outlined, label: 'Retiro en tienda o entrega a domicilio'),
          const SizedBox(height: 14),
          const _BrandFeature(icon: Icons.payments_outlined, label: 'Pago en efectivo coordinado con la tienda'),
        ],
      ),
    );
  }
}

class _BrandFeature extends StatelessWidget {
  const _BrandFeature({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(color: Color(0x1FD6AD53), shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: brandGoldLight),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14.5, color: Color(0xFFE7EEF5), height: 1.35),
          ),
        ),
      ],
    );
  }
}
