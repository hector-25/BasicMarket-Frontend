import 'dart:convert';

import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/login_screen.dart';
import 'package:basicmarket/screens/password_recovery_screen.dart';
import 'package:basicmarket/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'api_client_test.dart' show FakeTransport, json;

void main() {
  ApiClient api(Transport transport) => ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);

  Future<void> fill(WidgetTester tester, String key, String value) async {
    final field = find.byKey(Key(key));
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
  final button = find.byKey(Key(key));

  await tester.pumpAndSettle();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();

  await tester.tap(button);
  await tester.pump();
}

  Future<void> showScreen(WidgetTester tester, Transport transport) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: PasswordRecoveryScreen(api: api(transport)),
    ));
    await tester.pump();
  }

  /// El código se solicita para el paso 2 en todos los escenarios siguientes.
  Map<String, Object> genericResponse() =>
      {'mensaje': 'Si la cuenta existe, recibirás un mensaje de recuperación.'};

  testWidgets('el acceso abre la recuperación sin llamar al servidor', (tester) async {
    final transport = FakeTransport([]);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: LoginScreen(api: api(transport), onSignedIn: (_) => fail('No debe iniciar sesión')),
    ));
    expect(find.byKey(const Key('abrir-recuperacion')), findsOneWidget);
    await tapKey(tester, 'abrir-recuperacion');
    await tester.pumpAndSettle();
    expect(find.byType(PasswordRecoveryScreen), findsOneWidget);
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(transport.calls, isEmpty);
  });

  testWidgets('la recuperación se oculta cuando el acceso la deshabilita', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: LoginScreen(api: api(FakeTransport([])), onSignedIn: (_) {}, mostrarRecuperacion: false),
    ));
    expect(find.byKey(const Key('abrir-recuperacion')), findsNothing);
    expect(find.textContaining('contacta a la tienda'), findsOneWidget);
  });

  testWidgets('rechaza un correo inválido sin llamar al servidor', (tester) async {
    final transport = FakeTransport([]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'correo-sin-arroba');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    expect(find.text('Revisa el correo electrónico.'), findsOneWidget);
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(transport.calls, isEmpty);
  });

  testWidgets('el paso del código exige seis dígitos numéricos', (tester) async {
    final transport = FakeTransport([json(202, genericResponse())]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'cliente@example.com');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    expect(transport.calls.single.url.path, '/api/auth/password-recovery/request');
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(find.textContaining('cliente@example.com'), findsOneWidget);

    // El campo solo admite dígitos y recorta a seis.
    await fill(tester, 'recuperacion-codigo', '12ab34');
    expect(tester.widget<TextField>(find.byKey(const Key('recuperacion-codigo'))).controller?.text, '1234');

    await fill(tester, 'recuperacion-codigo', '123');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el código de 6 dígitos.'), findsOneWidget);
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(transport.calls, hasLength(1));

    await fill(tester, 'recuperacion-codigo', '123456');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);
    expect(find.textContaining('cliente@example.com'), findsOneWidget);
    // Deja agotar el contador de reenvío antes de cerrar la prueba.
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('la contraseña nueva se valida y debe coincidir con la confirmación', (tester) async {
    final transport = FakeTransport([json(202, genericResponse())]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'cliente@example.com');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-codigo', '123456');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();

    await fill(tester, 'recuperacion-contrasena', 'corta1');
    await fill(tester, 'recuperacion-confirmacion', 'corta1');
    await tapKey(tester, 'recuperacion-restablecer');
    await tester.pumpAndSettle();
    expect(find.text('Usa al menos 12 caracteres'), findsOneWidget);

    await fill(tester, 'recuperacion-contrasena', 'clave-nueva-01');
    await fill(tester, 'recuperacion-confirmacion', 'clave-nueva-02');
    await tapKey(tester, 'recuperacion-restablecer');
    await tester.pumpAndSettle();
    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
    expect(transport.calls, hasLength(1));
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('un código rechazado no cierra el flujo ni simula éxito', (tester) async {
    final transport = FakeTransport([
      json(202, genericResponse()),
      json(400, {'error': 'Código inválido o vencido.'}),
    ]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'cliente@example.com');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-codigo', '000000');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-contrasena', 'clave-nueva-01');
    await fill(tester, 'recuperacion-confirmacion', 'clave-nueva-01');
    await tapKey(tester, 'recuperacion-restablecer');
    await tester.pumpAndSettle();
    expect(find.text('Código inválido o vencido.'), findsOneWidget);
    expect(find.byType(PasswordRecoveryScreen), findsOneWidget);
    expect(transport.calls.last.url.path, '/api/auth/password-recovery/confirm');
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('restablecer vuelve al acceso con aviso y sin iniciar sesión', (tester) async {
    final transport = FakeTransport([
      json(202, genericResponse()),
      json(200, {'mensaje': 'Contraseña actualizada. Vuelve a iniciar sesión.'}),
    ]);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: LoginScreen(api: api(transport), onSignedIn: (_) => fail('No debe iniciar sesión')),
    ));
    await tapKey(tester, 'abrir-recuperacion');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-correo', ' cliente@example.com ');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-codigo', '123456');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-contrasena', 'clave-nueva-01');
    await fill(tester, 'recuperacion-confirmacion', 'clave-nueva-01');
    await tapKey(tester, 'recuperacion-restablecer');
    await tester.pumpAndSettle();

    expect(find.byType(PasswordRecoveryScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Contraseña actualizada. Inicia sesión con tu contraseña nueva.'), findsOneWidget);
    expect(transport.calls.last.url.path, '/api/auth/password-recovery/confirm');
    expect(jsonDecode(transport.calls.last.body!), {
      'correo': 'cliente@example.com', 'codigo': '123456', 'contrasena': 'clave-nueva-01',
    });
    // Ningún rol se autenticó durante la recuperación.
    expect(transport.calls.map((call) => call.url.path), isNot(contains('/api/auth/login')));
  });

  testWidgets('el reenvío espera sesenta segundos y luego se habilita', (tester) async {
    final transport = FakeTransport([json(202, genericResponse()), json(202, genericResponse())]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'cliente@example.com');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    // Sin avanzar el reloj: el contador debe empezar en sesenta.
    await tester.pump();

    TextButton resend() =>
        tester.widget<TextButton>(find.byKey(const Key('recuperacion-reenviar')));
    expect(find.text('Reenviar en 60s'), findsOneWidget);
    expect(resend().onPressed, isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Reenviar en 59s'), findsOneWidget);

    await tester.pump(const Duration(seconds: 59));
    expect(find.text('Reenviar código'), findsOneWidget);
    expect(resend().onPressed, isNotNull);

    await tapKey(tester, 'recuperacion-reenviar');
    await tester.pump();
    expect(transport.calls, hasLength(2));
    expect(transport.calls.last.url.path, '/api/auth/password-recovery/request');
    expect(find.text('Reenviar en 60s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('permite volver entre pasos sin perder el correo', (tester) async {
    final transport = FakeTransport([json(202, genericResponse())]);
    await showScreen(tester, transport);
    await fill(tester, 'recuperacion-correo', 'cliente@example.com');
    await tapKey(tester, 'recuperacion-enviar-codigo');
    await tester.pumpAndSettle();
    await fill(tester, 'recuperacion-codigo', '123456');
    await tapKey(tester, 'recuperacion-continuar');
    await tester.pumpAndSettle();
    expect(find.text('Paso 3 de 3'), findsOneWidget);

    await tapKey(tester, 'recuperacion-atras');
    await tester.pumpAndSettle();
    expect(find.text('Paso 2 de 3'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('recuperacion-codigo'))).controller?.text, '123456');

    await tapKey(tester, 'recuperacion-atras');
    await tester.pumpAndSettle();
    expect(find.text('Paso 1 de 3'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('recuperacion-correo'))).controller?.text, 'cliente@example.com');
    await tester.pump(const Duration(seconds: 60));
  });
}
