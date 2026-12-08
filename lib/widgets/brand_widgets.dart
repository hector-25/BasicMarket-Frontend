import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Logotipo original de BasicMarket. Se muestra íntegro, sin recolorear ni
/// recortar, sobre una superficie clara. Si el asset no puede cargarse (por
/// ejemplo, en un entorno de pruebas), se usa el nombre de la marca como
/// respaldo accesible en lugar de dejar un hueco.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 56});

  static const assetPath = 'assets/images/logo.jpg';

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: 'Logotipo de BasicMarket',
      errorBuilder: (context, error, stackTrace) => Text(
        'BasicMarket',
        style: TextStyle(
          fontSize: height * 0.42,
          fontWeight: FontWeight.w800,
          color: brandPrimary,
          letterSpacing: -0.4,
        ),
      ),
    );
  }
}

/// Regla dorada usada como detalle de marca bajo títulos y logotipos.
class GoldRule extends StatelessWidget {
  const GoldRule({super.key, this.width = 56, this.height = 3});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: brandGold,
        borderRadius: BorderRadius.circular(BrandRadius.pill),
      ),
    );
  }
}

/// Mensaje de estado con lectura accesible inmediata. Los errores usan el rojo
/// de la paleta; el aviso neutro y el de éxito, el azul de marca. El llamador
/// lo envuelve en `Semantics(liveRegion: true)` cuando corresponde anunciarlo.
class BrandMessage extends StatelessWidget {
  const BrandMessage({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
    this.isError = false,
  });

  final String message;
  final IconData icon;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final iconColor = isError ? brandError : brandGoldDark;
    return Container(
      padding: const EdgeInsets.all(BrandSpacing.sm),
      decoration: BoxDecoration(
        color: isError ? brandErrorSurface : const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(BrandRadius.field),
        border: Border.all(color: isError ? const Color(0xFFF1C3BF) : brandBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: BrandSpacing.xs + 2),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError ? brandError : brandPrimary,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nota informativa breve: fondo claro, borde suave e icono con significado.
/// El texto es siempre real; no anuncia funciones deshabilitadas como activas.
class BrandNote extends StatelessWidget {
  const BrandNote({super.key, required this.message, this.icon = Icons.info_outline});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BrandSpacing.sm),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.circular(BrandRadius.field),
        border: Border.all(color: brandBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: brandSecondary),
          const SizedBox(width: BrandSpacing.xs + 2),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, height: 1.4, color: brandTextMuted),
            ),
          ),
        ],
      ),
    );
  }
}
