import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import '../widgets/brand_widgets.dart';

/// Recuperación de contraseña en tres pasos dentro de una sola pantalla:
/// correo, código de seis dígitos y contraseña nueva.
///
/// La app no confirma si la cuenta existe: el servidor responde de forma
/// genérica. El código se valida en el servidor al restablecer la contraseña;
/// el paso intermedio solo comprueba el formato y conserva el correo.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _codePattern = RegExp(r'^\d{6}$');

  /// Segundos de espera antes de permitir otro envío del código.
  static const _cooldownSegundos = 60;

  final _correo = TextEditingController();
  final _codigo = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmacion = TextEditingController();

  Timer? _timer;
  int _step = 0;
  int _remaining = 0;
  bool _busy = false;
  bool _obscure = true;
  bool _obscureConfirmation = true;
  String _error = '';
  String _info = '';
  String _sentTo = '';

  @override
  void dispose() {
    _timer?.cancel();
    _correo.dispose();
    _codigo.dispose();
    _contrasena.dispose();
    _confirmacion.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _remaining = _cooldownSegundos);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = _remaining > 0 ? _remaining - 1 : 0;
      setState(() => _remaining = next);
      if (next == 0) timer.cancel();
    });
  }

  void _back() {
    if (_busy) return;
    if (_step == 0) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _step -= 1;
      _error = '';
      _info = '';
    });
  }

  Future<void> _sendCode({bool reenviar = false}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final correo = _correo.text.trim();
    if (!_emailPattern.hasMatch(correo)) {
      setState(() => _error = 'Revisa el correo electrónico.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });
    try {
      await widget.api.requestPasswordRecovery(correo);
      if (!mounted) return;
      setState(() {
        _sentTo = correo;
        if (!reenviar) _step = 1;
        // Texto genérico del servidor: nunca afirma que la cuenta existe.
        _info = 'Si la cuenta existe, recibirás un mensaje de recuperación.';
      });
      _startCooldown();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = _sendError(error));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No pudimos enviar el código. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _continue() {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!_codePattern.hasMatch(_codigo.text.trim())) {
      setState(() => _error = 'Ingresa el código de 6 dígitos.');
      return;
    }
    setState(() {
      _error = '';
      _info = '';
      _step = 2;
    });
  }

  Future<void> _reset() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!_codePattern.hasMatch(_codigo.text.trim())) {
      setState(() {
        _error = 'Ingresa el código de 6 dígitos.';
        _step = 1;
      });
      return;
    }
    final contrasena = _contrasena.text;
    final invalid = _validatePassword(contrasena);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    if (_confirmacion.text != contrasena) {
      setState(() => _error = 'Las contraseñas no coinciden');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });
    try {
      await widget.api.confirmPasswordRecovery(
        correo: _sentTo.isEmpty ? _correo.text.trim() : _sentTo,
        codigo: _codigo.text.trim(),
        contrasena: contrasena,
      );
      if (!mounted) return;
      // El acceso no se inicia automáticamente: se vuelve al login.
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = _confirmError(error));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No pudimos restablecer la contraseña. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Misma regla que el registro: 12 caracteres, máximo 72 bytes UTF-8 y al
  /// menos una letra y un número. El servidor vuelve a validarla.
  static String? _validatePassword(String value) {
    if (value.isEmpty) return 'Ingresa tu contraseña';
    if (value.runes.length < 12) return 'Usa al menos 12 caracteres';
    if (utf8.encode(value).length > 72) return 'Usa como máximo 72 bytes UTF-8';
    if (!RegExp(r'[a-zA-Z]').hasMatch(value) || !RegExp(r'[0-9]').hasMatch(value)) {
      return 'Incluye letras y números';
    }
    return null;
  }

  static String _sendError(ApiException error) => switch (error.status) {
        400 => 'Revisa el correo electrónico e inténtalo de nuevo.',
        429 => 'Demasiados intentos. Inténtalo más tarde.',
        503 => 'La recuperación no está disponible. Inténtalo más tarde.',
        _ => 'No pudimos enviar el código. Inténtalo de nuevo.',
      };

  static String _confirmError(ApiException error) => switch (error.status) {
        400 => 'Código inválido o vencido.',
        429 => 'Demasiados intentos. Inténtalo más tarde.',
        503 => 'La recuperación no está disponible. Inténtalo más tarde.',
        _ => 'No pudimos restablecer la contraseña. Inténtalo de nuevo.',
      };

  String get _title => switch (_step) {
        0 => 'Recupera tu contraseña',
        1 => 'Revisa tu correo',
        _ => 'Define tu contraseña nueva',
      };

  String get _description => switch (_step) {
        0 => 'Ingresa el correo con el que te registraste. Te enviaremos un código de 6 dígitos.',
        1 => 'Escribe el código de 6 dígitos que enviamos a $_sentTo.',
        _ => 'Crea una contraseña nueva para $_sentTo.',
      };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Recuperar contraseña'),
          leading: IconButton(
            key: const Key('recuperacion-atras'),
            tooltip: _step == 0 ? 'Volver al acceso' : 'Volver al paso anterior',
            icon: const Icon(Icons.arrow_back),
            onPressed: _busy ? null : _back,
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: BrandLogo(height: 54)),
                        const SizedBox(height: 12),
                        const Center(child: GoldRule()),
                        const SizedBox(height: 20),
                        Text(
                          'Paso ${_step + 1} de 3',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brandTextMuted, letterSpacing: 0.4),
                        ),
                        const SizedBox(height: 6),
                        Text(_title, style: const TextStyle(color: brandPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(_description, style: const TextStyle(color: brandTextMuted, height: 1.4)),
                        const SizedBox(height: 20),
                        ...switch (_step) {
                          0 => _correoStep(),
                          1 => _codigoStep(),
                          _ => _contrasenaStep(),
                        },
                        if (_error.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: BrandMessage(message: _error, icon: Icons.error_outline, isError: true),
                          ),
                        ],
                        if (_info.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: BrandMessage(message: _info, icon: Icons.mark_email_read_outlined),
                          ),
                        ],
                        const SizedBox(height: 20),
                        const BrandNote(
                          message: 'La recuperación automática requiere un correo verificado. '
                              'Si tu correo no está verificado, pide ayuda a la tienda.',
                        ),
                      ],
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

  List<Widget> _correoStep() => [
        TextField(
          key: const Key('recuperacion-correo'),
          controller: _correo,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendCode(),
          decoration: const InputDecoration(
            labelText: 'Correo electrónico',
            prefixIcon: Icon(Icons.alternate_email),
          ),
        ),
        const SizedBox(height: 20),
        _primaryButton(
          key: const Key('recuperacion-enviar-codigo'),
          label: 'Enviar código',
          busyLabel: 'Enviando…',
          onPressed: _busy ? null : _sendCode,
        ),
      ];

  List<Widget> _codigoStep() => [
        TextField(
          key: const Key('recuperacion-codigo'),
          controller: _codigo,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _continue(),
          decoration: const InputDecoration(
            labelText: 'Código de 6 dígitos',
            counterText: '',
            prefixIcon: Icon(Icons.confirmation_number_outlined),
          ),
        ),
        const SizedBox(height: 20),
        _primaryButton(
          key: const Key('recuperacion-continuar'),
          label: 'Continuar',
          busyLabel: 'Comprobando…',
          onPressed: _busy ? null : _continue,
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('recuperacion-reenviar'),
          onPressed: _busy || _remaining > 0 ? null : () => _sendCode(reenviar: true),
          child: Text(_remaining > 0 ? 'Reenviar en ${_remaining}s' : 'Reenviar código'),
        ),
        TextButton(
          key: const Key('recuperacion-cambiar-correo'),
          onPressed: _busy ? null : _back,
          child: const Text('Usar otro correo'),
        ),
      ];

  List<Widget> _contrasenaStep() => [
        TextField(
          key: const Key('recuperacion-contrasena'),
          controller: _contrasena,
          enabled: !_busy,
          obscureText: _obscure,
          // Igual que el acceso: el teclado no altera la contraseña.
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.none,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Contraseña nueva',
            helperText: 'Mínimo 12 caracteres, letras y números; máximo 72 bytes UTF-8.',
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              key: const Key('recuperacion-ver-contrasena'),
              tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
              icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('recuperacion-confirmacion'),
          controller: _confirmacion,
          enabled: !_busy,
          obscureText: _obscureConfirmation,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.none,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _reset(),
          decoration: InputDecoration(
            labelText: 'Confirmar contraseña',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              key: const Key('recuperacion-ver-confirmacion'),
              tooltip: _obscureConfirmation ? 'Mostrar confirmación' : 'Ocultar confirmación',
              icon: Icon(_obscureConfirmation ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureConfirmation = !_obscureConfirmation),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _primaryButton(
          key: const Key('recuperacion-restablecer'),
          label: 'Restablecer contraseña',
          busyLabel: 'Guardando…',
          onPressed: _busy ? null : _reset,
        ),
      ];

  Widget _primaryButton({
    required Key key,
    required String label,
    required String busyLabel,
    required VoidCallback? onPressed,
  }) {
    return FilledButton(
      key: key,
      onPressed: onPressed,
      child: _busy
          ? Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2, valueColor: AlwaysStoppedAnimation<Color>(brandPrimary)),
                ),
                const SizedBox(width: 10),
                Text(busyLabel),
              ],
            )
          : Text(label),
    );
  }
}
