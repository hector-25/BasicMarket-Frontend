import 'package:basicmarket/api_client.dart';
import 'package:basicmarket/screens/catalog_screen.dart';
import 'package:basicmarket/screens/email_verification_screen.dart';
import 'package:basicmarket/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'api_client_test.dart' show FakeTransport, json;
import 'catalog_screen_test.dart' show CatalogTransport;

void main() {
  ApiClient api(Transport transport) => ApiClient(baseUrl: Uri.parse('http://127.0.0.1:4000'), transport: transport);

  Future<void> showScreen(WidgetTester tester, Transport transport) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: EmailVerificationScreen(api: api(transport)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final button = find.byKey(Key(key));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets('con el correo ya verificado no ofrece enviar código', (tester) async {
    final transport = FakeTransport([json(200, {'verificado': true})]);
    await showScreen(tester, transport);
    expect(transport.calls.single.method, 'GET');
    expect(transport.calls.single.url.path, '/api/auth/email-verifications/status');
    expect(find.text('Correo verificado'), findsOneWidget);
    expect(find.byKey(const Key('verificacion-enviar')), findsNothing);
    expect(find.byKey(const Key('verificacion-codigo')), findsNothing);
    expect(find.text('Enviar código'), findsNothing);
  });

  testWidgets('un correo sin verificar envía código, cuenta 60 s y confirma', (tester) async {
    final transport = FakeTransport([
      json(200, {'verificado': false}),
      json(202, {'mensaje': 'Si tu correo requiere verificación, recibirás un mensaje.'}),
      json(200, {'mensaje': 'Correo verificado.'}),
    ]);
    await showScreen(tester, transport);
    expect(find.byKey(const Key('verificacion-enviar')), findsOneWidget);
    expect(find.text('Correo verificado'), findsNothing);

    await tapKey(tester, 'verificacion-enviar');
    await tester.pump();
    expect(transport.calls.last.url.path, '/api/auth/email-verifications/resend');
    expect(transport.calls.last.body, isNull);
    expect(find.text('Si tu correo requiere verificación, recibirás un mensaje.'), findsOneWidget);
    expect(find.text('Reenviar en 60s'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byKey(const Key('verificacion-reenviar'))).onPressed, isNull);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Reenviar en 59s'), findsOneWidget);

    await tapKey(tester, 'verificacion-verificar');
    await tester.pumpAndSettle();
    expect(find.text('Ingresa el código de 6 dígitos.'), findsOneWidget);
    expect(transport.calls, hasLength(2));

    await tester.enterText(find.byKey(const Key('verificacion-codigo')), '123456');
    await tapKey(tester, 'verificacion-verificar');
    await tester.pumpAndSettle();
    expect(transport.calls.last.url.path, '/api/auth/email-verifications/confirm');
    expect(find.text('Correo verificado'), findsOneWidget);
    expect(find.byKey(const Key('verificacion-codigo')), findsNothing);
  });

  testWidgets('sin conexión no afirma que el correo está verificado', (tester) async {
    final transport = FakeTransport([
      json(200, {'verificado': false}),
      json(503, {'error': 'no disponible'}),
    ]);
    await showScreen(tester, transport);
    await tapKey(tester, 'verificacion-enviar');
    await tester.pumpAndSettle();
    expect(find.text('La verificación no está disponible. Inténtalo más tarde.'), findsOneWidget);
    expect(find.text('Correo verificado'), findsNothing);
    expect(find.byKey(const Key('verificacion-codigo')), findsNothing);
    expect(find.byKey(const Key('verificacion-enviar')), findsOneWidget);
  });

  testWidgets('si el estado no se puede consultar permite reintentar', (tester) async {
    final transport = FakeTransport([
      json(401, {'error': 'Sesión inválida'}),
      json(200, {'verificado': true}),
    ]);
    await showScreen(tester, transport);
    expect(find.text('Tu sesión terminó. Inicia sesión de nuevo.'), findsOneWidget);
    expect(find.text('Correo verificado'), findsNothing);

    await tapKey(tester, 'verificacion-reintentar');
    await tester.pumpAndSettle();
    expect(find.text('Correo verificado'), findsOneWidget);
    expect(transport.calls, hasLength(2));
  });

  testWidgets('la acción de verificar correo solo aparece para el cliente', (tester) async {
    final transport = CatalogTransport();
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: CatalogScreen(api: api(transport), mostrarVerificacionCorreo: true),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Verificar mi correo'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: CatalogScreen(api: api(transport)),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Verificar mi correo'), findsNothing);
  });
}
