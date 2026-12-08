import 'package:material_ui/material_ui.dart';

/// Identidad visual autorizada para Flutter (etapa 3.1), coherente con AdminWeb:
/// azul corporativo, dorado, fondo claro y tarjetas blancas.
const brandPrimary = Color(0xFF102B46);
const brandPrimaryDeep = Color(0xFF0A1C2E);
const brandSecondary = Color(0xFF123B56);
const brandGold = Color(0xFFD6AD53);
const brandGoldLight = Color(0xFFF5D77A);
const brandGoldDark = Color(0xFFA9822F);
const brandBackground = Color(0xFFF3F5F9);
const brandCard = Color(0xFFFFFFFF);
const brandBorder = Color(0xFFDCE3EC);
const brandText = Color(0xFF17212E);
const brandTextMuted = Color(0xFF5A6A7F);
const brandError = Color(0xFFB3261E);
const brandErrorSurface = Color(0xFFFDECEA);

/// Radios y espaciados compartidos para no repetir números en cada pantalla.
abstract final class BrandRadius {
  static const double field = 14;
  static const double card = 20;
  static const double pill = 999;
}

abstract final class BrandSpacing {
  static const double xs = 6;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Tema único de la app. Los colores, tipografía, botones, campos, tarjetas y
/// bordes se definen aquí; las pantallas existentes los heredan sin cambios de
/// lógica.
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: brandPrimary,
    primary: brandPrimary,
    onPrimary: Colors.white,
    secondary: brandSecondary,
    onSecondary: Colors.white,
    tertiary: brandGold,
    onTertiary: brandPrimary,
    surface: brandCard,
    onSurface: brandText,
    error: brandError,
    onError: Colors.white,
  );

  const textTheme = TextTheme(
    headlineMedium: TextStyle(fontWeight: FontWeight.w800, color: brandPrimary, height: 1.2),
    headlineSmall: TextStyle(fontWeight: FontWeight.w700, color: brandPrimary, height: 1.25),
    titleLarge: TextStyle(fontWeight: FontWeight.w700, color: brandPrimary, height: 1.3),
    titleMedium: TextStyle(fontWeight: FontWeight.w700, color: brandText, height: 1.3),
    bodyLarge: TextStyle(color: brandText, height: 1.45),
    bodyMedium: TextStyle(color: brandText, height: 1.45),
    bodySmall: TextStyle(color: brandTextMuted, height: 1.4),
    labelLarge: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.2),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: brandBackground,
    // Inter es la tipografía del proyecto; si el dispositivo no la tiene
    // instalada, Flutter usa la fuente del sistema sin romper la composición.
    fontFamily: 'Inter',
    textTheme: textTheme,
    appBarTheme: const AppBarTheme(
      backgroundColor: brandPrimary,
      foregroundColor: Colors.white,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: brandCard,
      elevation: 0,
      height: 68,
      indicatorColor: brandGoldLight,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brandPrimary),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? brandPrimary : brandTextMuted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: brandGold,
        foregroundColor: brandPrimary,
        disabledBackgroundColor: const Color(0xFFE7D9B4),
        disabledForegroundColor: const Color(0xFF7A6A45),
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        elevation: 0,
        textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: 0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BrandRadius.field)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brandPrimary,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        side: const BorderSide(color: brandSecondary, width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BrandRadius.field)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: brandPrimary,
        minimumSize: const Size(44, 44),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brandCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(color: brandTextMuted),
      labelStyle: const TextStyle(color: brandTextMuted),
      floatingLabelStyle: const TextStyle(color: brandPrimary, fontWeight: FontWeight.w600),
      prefixIconColor: brandSecondary,
      suffixIconColor: brandSecondary,
      border: _fieldBorder(brandBorder),
      enabledBorder: _fieldBorder(brandBorder),
      disabledBorder: _fieldBorder(brandBorder),
      focusedBorder: _fieldBorder(brandPrimary, width: 1.6),
      errorBorder: _fieldBorder(brandError),
      focusedErrorBorder: _fieldBorder(brandError, width: 1.6),
    ),
    cardTheme: CardThemeData(
      color: brandCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: BrandSpacing.md, vertical: BrandSpacing.xs),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BrandRadius.card),
        side: const BorderSide(color: brandBorder),
      ),
    ),
    dividerTheme: const DividerThemeData(color: brandBorder, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: brandSecondary, textColor: brandText),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: brandPrimary),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: brandPrimary,
      contentTextStyle: const TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BrandRadius.field)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: brandCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BrandRadius.card)),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: brandPrimary,
      selectionColor: Color(0x33D6AD53),
      selectionHandleColor: brandPrimary,
    ),
  );
}

OutlineInputBorder _fieldBorder(Color color, {double width = 1}) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(BrandRadius.field),
      borderSide: BorderSide(color: color, width: width),
    );
