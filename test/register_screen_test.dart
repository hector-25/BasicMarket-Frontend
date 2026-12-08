import 'dart:async';
import 'dart:convert';

import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/login_screen.dart';
import 'package:basicmarket/screens/register_screen.dart';
import 'package:basicmarket/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'api_client_test.dart' show FakeTransport, FailingTransport, json;

class PendingTransport implements Transport {
  final completer = Completer<ApiResponse>();
  int calls = 0;
  @override
  Future<ApiResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) {
    calls++;
    return completer.future;
  }
}

void main() {
  ApiClient api(Transport transport) => ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);
  Future<void> fill(WidgetTester tester, String key, String value) async {
    final field = find.byKey(Key(key));
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
  }
  Future<void> validForm(WidgetTester tester) async {
    await fill(tester, 'registro-nombre', 'Ana');
    await fill(tester, 'registro-apellido', 'Pérez');
    await fill(tester, 'registro-correo', 'ana@example.com');
    await fill(tester, 'registro-telefono', '123');
    await fill(tester, 'registro-contrasena', 'abcdefghijk1');
    await fill(tester, 'registro-confirmacion', 'abcdefghijk1');
  }
  Future<void> submit(WidgetTester tester) async {
    final button = find.byKey(const Key('registro-enviar'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets('acceso oculto por defecto y candidato sin red hasta enviar', (tester) async {
    final transport = FakeTransport([]);
    final client = api(transport);
    Widget login({bool enabled = false}) => MaterialApp(theme: buildTheme(), home: LoginScreen(api: client, onSignedIn: (_) => fail('No debe iniciar sesión'), mostrarRegistroCandidato: enabled));
    await tester.pumpWidget(login());
    expect(find.byKey(const Key('abrir-registro')), findsNothing);
    await tester.pumpWidget(login(enabled: true));
    await tester.ensureVisible(find.byKey(const Key('abrir-registro')));
    await tester.tap(find.byKey(const Key('abrir-registro')));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(transport.calls, isEmpty);
  });

  testWidgets('201 envía solo contrato y muestra mensaje genérico sin sesión', (tester) async {
    final transport = FakeTransport([json(201, {'mensaje': 'Registro recibido. Puedes intentar iniciar sesión.'}, cookies: ['bm_access=ignorar'])]);
    final client = api(transport);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: RegisterScreen(api: client)));
    await validForm(tester);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(transport.calls.single.method, 'POST');
    expect(transport.calls.single.url.path, '/api/auth/register');
    expect(jsonDecode(transport.calls.single.body!), {'nombre': 'Ana', 'apellido': 'Pérez', 'correo': 'ana@example.com', 'telefono': '123', 'contrasena': 'abcdefghijk1'});
    expect(find.text('Registro recibido. Puedes intentar iniciar sesión.'), findsOneWidget);
    expect(client.hasSession, isFalse);
  });

  testWidgets('validación impide envío inválido, incluidos bytes UTF-8', (tester) async {
    final transport = FakeTransport([]);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: RegisterScreen(api: api(transport))));
    await submit(tester);
    expect(find.text('Ingresa tu nombre'), findsOneWidget);
    await validForm(tester);
    await fill(tester, 'registro-contrasena', 'é' * 36 + 'a1');
    await fill(tester, 'registro-confirmacion', 'é' * 36 + 'a1');
    await submit(tester);
    expect(find.text('Usa como máximo 72 bytes UTF-8'), findsOneWidget);
    await fill(tester, 'registro-contrasena', 'abcdefghijk1');
    await fill(tester, 'registro-confirmacion', 'diferente');
    await submit(tester);
    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
    expect(transport.calls, isEmpty);
  });

  for (final entry in {400: 'No pudimos completar el registro. Revisa tus datos e inténtalo de nuevo.', 429: 'Demasiados intentos. Inténtalo más tarde.', 503: 'El registro no está disponible. Inténtalo más tarde.', 200: 'No pudimos confirmar el registro. Inténtalo de nuevo.'}.entries) {
    testWidgets('respuesta ${entry.key} no simula éxito ni expone error interno', (tester) async {
      final transport = FakeTransport([json(entry.key, {'error': 'detalle interno'})]);
      await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: RegisterScreen(api: api(transport))));
      await validForm(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('detalle interno'), findsNothing);
      expect(find.text('Registro recibido. Puedes intentar iniciar sesión.'), findsNothing);
    });
  }

  testWidgets('sin conexión no afirma éxito', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: RegisterScreen(api: api(FailingTransport(TimeoutException('timeout'))))));
    await validForm(tester);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.text('No pudimos confirmar el registro. Inténtalo de nuevo.'), findsOneWidget);
  });

  testWidgets('bloquea doble envío y muestra carga', (tester) async {
    final transport = PendingTransport();
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: RegisterScreen(api: api(transport))));
    await validForm(tester);
    await submit(tester);
    expect(find.text('Enviando…'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('registro-enviar'))).onPressed, isNull);
    expect(transport.calls, 1);
    transport.completer.complete(json(201, {'mensaje': 'Registro recibido. Puedes intentar iniciar sesión.'}));
    await tester.pumpAndSettle();
  });
}
