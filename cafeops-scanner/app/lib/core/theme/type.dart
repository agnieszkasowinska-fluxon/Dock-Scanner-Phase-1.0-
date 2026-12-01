import 'package:material_ui/material_ui.dart';

abstract final class Fonts {
  static const sans = 'GoogleSansFlex';
  static const code = 'GoogleSansCode';
}

/// Applies weight through the variable-font axes, so it renders the same in
/// CanvasKit (which doesn't always map fontWeight to the `wght` axis).
TextStyle _w(TextStyle s, double weight, {double round = 0}) => s.copyWith(
      fontFamily: Fonts.sans,
      fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      fontVariations: [
        FontVariation('wght', weight),
        if (round > 0) FontVariation('ROND', round),
      ],
    );

/// Material 3 Expressive type: baseline roles plus emphasized display,
/// headline and title weights.
TextTheme buildTextTheme(TextTheme base) {
  return base.copyWith(
    displayLarge: _w(base.displayLarge!, 500, round: 50),
    displayMedium: _w(base.displayMedium!, 500, round: 50),
    displaySmall: _w(base.displaySmall!, 500, round: 50),
    headlineLarge: _w(base.headlineLarge!, 600, round: 40),
    headlineMedium: _w(base.headlineMedium!, 600, round: 40),
    headlineSmall: _w(base.headlineSmall!, 600, round: 40),
    titleLarge: _w(base.titleLarge!, 600, round: 30),
    titleMedium: _w(base.titleMedium!, 600),
    titleSmall: _w(base.titleSmall!, 600),
    bodyLarge: _w(base.bodyLarge!, 400),
    bodyMedium: _w(base.bodyMedium!, 400),
    bodySmall: _w(base.bodySmall!, 400),
    labelLarge: _w(base.labelLarge!, 600),
    labelMedium: _w(base.labelMedium!, 600),
    labelSmall: _w(base.labelSmall!, 600),
  );
}

/// Monospaced style with tabular figures for GTIN, lot and QR IDs.
TextStyle codeStyle(TextStyle base, {double weight = 500}) => base.copyWith(
      fontFamily: Fonts.code,
      fontVariations: [FontVariation('wght', weight)],
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: 0.4,
    );

/// A text style from a Figma text token (size, line height, weight and
/// tracking as in the design). Google Sans Text, Google Sans and Inter are
/// not bundled, so every token renders in Google Sans Flex with its rounding
/// axis off, the closest face available.
TextStyle designText(double size, double lineHeight, double weight, {double tracking = 0}) => TextStyle(
      fontFamily: Fonts.sans,
      fontSize: size,
      height: lineHeight / size,
      letterSpacing: tracking,
      fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      fontVariations: [FontVariation('wght', weight), const FontVariation('ROND', 0)],
    );

/// The text roles used on the capture screen, from the Figma file
/// "Mobile Scanner App - Design".
abstract final class CaptureType {
  static final titleLarge = designText(22, 28, 400);
  static final headlineMedium = designText(28, 36, 400);
  static final titleMedium = designText(16, 24, 500);
  static final titleSmall = designText(14, 20, 500);
  static final labelMedium = designText(12, 16, 500, tracking: 0.1);
  static final bodyLarge = designText(16, 24, 400);
  static final bodyLargeEmphasized = designText(16, 24, 500);
  static final button = designText(20, 24, 500);
}
