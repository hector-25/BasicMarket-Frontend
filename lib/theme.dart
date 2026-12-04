import 'package:material_ui/material_ui.dart';

/// Identidad oficial aprobada: azul oscuro, azul secundario, dorado y fondo claro.
const brandPrimary = Color(0xFF0B2239);
const brandSecondary = Color(0xFF123B56);
const brandGold = Color(0xFFD4AF37);
const brandGoldLight = Color(0xFFF5D77A);
const brandBackground = Color(0xFFF1F5F9);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandPrimary,
    primary: brandPrimary,
    secondary: brandSecondary,
    tertiary: brandGold,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: brandBackground,
    fontFamily: 'Inter',
    appBarTheme: const AppBarTheme(
      backgroundColor: brandPrimary,
      foregroundColor: Colors.white,
      centerTitle: false,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: brandGoldLight,
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: brandGold,
        foregroundColor: brandPrimary,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brandPrimary,
        side: const BorderSide(color: brandSecondary),
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6), elevation: 0),
    textTheme: const TextTheme(headlineSmall: TextStyle(fontWeight: FontWeight.w700, color: brandPrimary)),
  );
}
