import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../theme.dart';
import '../widgets/brand_widgets.dart';

/// Registro candidato, accesible desde login solo cuando se habilita explícitamente.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _correo = TextEditingController();
  final _telefono = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirmation = true;
  bool _busy = false;
  bool _received = false;
  String? _message;

  @override
  void dispose() {
    _password.dispose();
    _nombre.dispose();
    _apellido.dispose();
    _correo.dispose();
    _telefono.dispose();
    super.dispose();
  }

  String? _required(String? value, String field) =>
      (value ?? '').trim().isEmpty ? 'Ingresa tu $field' : null;

  String? _validatePassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Ingresa tu contraseña';
    if (text.runes.length < 12) return 'Usa al menos 12 caracteres';
    if (utf8.encode(text).length > 72) return 'Usa como máximo 72 bytes UTF-8';
    if (!RegExp(r'[a-zA-Z]').hasMatch(text) || !RegExp(r'[0-9]').hasMatch(text)) {
      return 'Incluye letras y números';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy || _received) return;
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() { _busy = true; _message = null; });
    try {
      await widget.api.register(nombre: _nombre.text.trim(), apellido: _apellido.text.trim(),
        correo: _correo.text.trim(), telefono: _telefono.text.trim(), contrasena: _password.text);
      if (!mounted) return;
      setState(() { _received = true; _message = 'Registro recibido. Puedes intentar iniciar sesión.'; });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _message = switch (error.status) {
        400 => 'No pudimos completar el registro. Revisa tus datos e inténtalo de nuevo.',
        429 => 'Demasiados intentos. Inténtalo más tarde.',
        503 => 'El registro no está disponible. Inténtalo más tarde.',
        _ => 'No pudimos confirmar el registro. Inténtalo de nuevo.',
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = 'No pudimos confirmar el registro. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: BrandLogo(height: 54)),
                        const SizedBox(height: 12),
                        const Center(child: GoldRule()),
                        const SizedBox(height: 20),
                        const Text('Crear cuenta de cliente', style: TextStyle(color: brandPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        TextFormField(key: const Key('registro-nombre'), controller: _nombre, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Nombre', floatingLabelBehavior: FloatingLabelBehavior.always, prefixIcon: Icon(Icons.person_outline)), validator: (v) => _required(v, 'nombre')),
                        const SizedBox(height: 16),
                        TextFormField(key: const Key('registro-apellido'), controller: _apellido, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Apellido', floatingLabelBehavior: FloatingLabelBehavior.always, prefixIcon: Icon(Icons.person_outline)), validator: (v) => _required(v, 'apellido')),
                        const SizedBox(height: 16),
                        TextFormField(key: const Key('registro-correo'), controller: _correo, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Correo electrónico', floatingLabelBehavior: FloatingLabelBehavior.always, prefixIcon: Icon(Icons.alternate_email)), validator: (v) {
                          final required = _required(v, 'correo electrónico');
                          if (required != null) return required;
                          return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v!.trim()) ? null : 'Revisa el correo electrónico';
                        }),
                        const SizedBox(height: 16),
                        TextFormField(key: const Key('registro-telefono'), controller: _telefono, keyboardType: TextInputType.phone, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Teléfono', floatingLabelBehavior: FloatingLabelBehavior.always, prefixIcon: Icon(Icons.phone_outlined)), validator: (v) => _required(v, 'teléfono')),
                        const SizedBox(height: 16),
                        TextFormField(key: const Key('registro-contrasena'), controller: _password, obscureText: _hidePassword, autocorrect: false, enableSuggestions: false, smartDashesType: SmartDashesType.disabled, smartQuotesType: SmartQuotesType.disabled, textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: 'Contraseña', floatingLabelBehavior: FloatingLabelBehavior.always, helperText: 'Mínimo 12 caracteres, letras y números; máximo 72 bytes UTF-8.', helperMaxLines: 2, prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(key: const Key('registro-ver-contrasena'), tooltip: _hidePassword ? 'Mostrar contraseña' : 'Ocultar contraseña', onPressed: () => setState(() => _hidePassword = !_hidePassword), icon: Icon(_hidePassword ? Icons.visibility_off : Icons.visibility))), validator: _validatePassword),
                        const SizedBox(height: 16),
                        TextFormField(key: const Key('registro-confirmacion'), obscureText: _hideConfirmation, autocorrect: false, enableSuggestions: false, smartDashesType: SmartDashesType.disabled, smartQuotesType: SmartQuotesType.disabled, decoration: InputDecoration(labelText: 'Confirmar contraseña', floatingLabelBehavior: FloatingLabelBehavior.always, prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(key: const Key('registro-ver-confirmacion'), tooltip: _hideConfirmation ? 'Mostrar confirmación' : 'Ocultar confirmación', onPressed: () => setState(() => _hideConfirmation = !_hideConfirmation), icon: Icon(_hideConfirmation ? Icons.visibility_off : Icons.visibility))), validator: (v) {
                          if ((v ?? '').isEmpty) return 'Confirma tu contraseña';
                          return v != _password.text ? 'Las contraseñas no coinciden' : null;
                        }),
                        if (_message != null) ...[
                          const SizedBox(height: 16),
                          Semantics(liveRegion: true, child: BrandNote(message: _message!)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(key: const Key('registro-enviar'), onPressed: _busy || _received ? null : _submit, child: _busy ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Text('Enviando…')]) : const Text('Crear cuenta')),
                        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ya tengo cuenta. Iniciar sesión')),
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
}
