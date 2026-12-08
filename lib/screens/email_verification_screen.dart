import 'dart:async';

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import '../widgets/brand_widgets.dart';

/// Verificación voluntaria del correo del cliente autenticado.
///
/// El estado lo confirma siempre el servidor: al abrir se consulta y solo se
/// permite enviar código cuando la sesión indica que el correo no está
/// verificado. La app no marca el correo como verificado por sí sola.
class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  static final _codePattern = RegExp(r'^\d{6}$');
  static const _cooldownSegundos = 60;

  final _codigo = TextEditingController();
  Timer? _timer;
  bool _loading = true;
  bool? _verified;
  bool _busy = false;
  bool _sent = false;
  int _remaining = 0;
  String _error = '';
  String _info = '';

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    if (mounted) setState(() { _loading = true; _error = ''; });
    try {
      final verificado = await widget.api.verificationStatus();
      if (!mounted) return;
      setState(() => _verified = verificado);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.status == 401
          ? 'Tu sesión terminó. Inicia sesión de nuevo.'
          : 'No pudimos consultar el estado de tu correo.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No pudimos consultar el estado de tu correo.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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

  Future<void> _sendCode() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });
    try {
      await widget.api.requestEmailVerification();
      if (!mounted) return;
      setState(() {
        _sent = true;
        // Texto genérico del servidor: no revela si el correo lo requiere.
        _info = 'Si tu correo requiere verificación, recibirás un mensaje.';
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

  Future<void> _confirm() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (!_codePattern.hasMatch(_codigo.text.trim())) {
      setState(() => _error = 'Ingresa el código de 6 dígitos.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
      _info = '';
    });
    try {
      await widget.api.confirmEmailVerification(_codigo.text.trim());
      if (!mounted) return;
      setState(() {
        _verified = true;
        _info = 'Correo verificado.';
      });
      _timer?.cancel();
      setState(() => _remaining = 0);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = _confirmError(error));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No pudimos verificar el correo. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _sendError(ApiException error) => switch (error.status) {
        429 => 'Demasiados intentos. Inténtalo más tarde.',
        503 => 'La verificación no está disponible. Inténtalo más tarde.',
        _ => 'No pudimos enviar el código. Inténtalo de nuevo.',
      };

  static String _confirmError(ApiException error) => switch (error.status) {
        400 => 'Código inválido o vencido.',
        429 => 'Demasiados intentos. Inténtalo más tarde.',
        503 => 'La verificación no está disponible. Inténtalo más tarde.',
        401 => 'Tu sesión terminó. Inicia sesión de nuevo.',
        _ => 'No pudimos verificar el correo. Inténtalo de nuevo.',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verificar mi correo')),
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
                      ..._content(),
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
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content() {
    if (_loading) {
      return const [
        Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 24), child: CircularProgressIndicator())),
        SizedBox(height: 12),
        Text('Consultando el estado de tu correo…', textAlign: TextAlign.center, style: TextStyle(color: brandTextMuted)),
      ];
    }
    if (_verified == null) {
      return [
        const Text('Verificación de correo', style: TextStyle(color: brandPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text(
          'No pudimos confirmar el estado de tu correo. Vuelve a consultarlo antes de continuar.',
          style: TextStyle(color: brandTextMuted, height: 1.4),
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          key: const Key('verificacion-reintentar'),
          onPressed: _loadStatus,
          child: const Text('Reintentar'),
        ),
      ];
    }
    if (_verified == true) {
      return [
        const Row(
          children: [
            Icon(Icons.verified_outlined, color: brandPrimary),
            SizedBox(width: 10),
            Expanded(
              child: Text('Correo verificado', style: TextStyle(color: brandPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Tu correo ya está verificado. No necesitas enviar ningún código.',
          style: TextStyle(color: brandTextMuted, height: 1.4),
        ),
        const SizedBox(height: 20),
        OutlinedButton(
          key: const Key('verificacion-volver'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
      ];
    }
    return [
      const Text('Verifica tu correo', style: TextStyle(color: brandPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      const Text(
        'Verificar tu correo es voluntario. Con el correo verificado podrás recuperar tu contraseña sin ayuda de la tienda.',
        style: TextStyle(color: brandTextMuted, height: 1.4),
      ),
      const SizedBox(height: 20),
      if (!_sent) ...[
        FilledButton(
          key: const Key('verificacion-enviar'),
          onPressed: _busy ? null : _sendCode,
          child: _busy
              ? const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, valueColor: AlwaysStoppedAnimation<Color>(brandPrimary)),
                    ),
                    SizedBox(width: 10),
                    Text('Enviando…'),
                  ],
                )
              : const Text('Enviar código'),
        ),
      ] else ...[
        TextField(
          key: const Key('verificacion-codigo'),
          controller: _codigo,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (_) => _confirm(),
          decoration: const InputDecoration(
            labelText: 'Código de 6 dígitos',
            counterText: '',
            prefixIcon: Icon(Icons.confirmation_number_outlined),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('verificacion-verificar'),
          onPressed: _busy ? null : _confirm,
          child: _busy
              ? const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, valueColor: AlwaysStoppedAnimation<Color>(brandPrimary)),
                    ),
                    SizedBox(width: 10),
                    Text('Verificando…'),
                  ],
                )
              : const Text('Verificar'),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('verificacion-reenviar'),
          onPressed: _busy || _remaining > 0 ? null : _sendCode,
          child: Text(_remaining > 0 ? 'Reenviar en ${_remaining}s' : 'Reenviar código'),
        ),
      ],
    ];
  }
}
