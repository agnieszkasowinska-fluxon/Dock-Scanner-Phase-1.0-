import 'package:material_ui/material_ui.dart';

/// CafeOps brand colors, taken from the logo in the design export.
abstract final class BrandColors {
  static const seed = Color(0xFF448AFF); // CafeOps blue
  static const green = Color(0xFF44A148);
  static const amber = Color(0xFFFFC108);
}

/// Status colors the Material scheme doesn't have.
///
/// success: Ready / "Image looks good" / "Page found".
/// warning: Glare / Low light.
/// Errors ("Retake needed") use the scheme's error roles.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  factory StatusColors.from(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    ColorScheme tone(Color seed) => ColorScheme.fromSeed(
          seedColor: seed,
          brightness: scheme.brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        );
    final s = tone(BrandColors.green);
    final w = tone(BrandColors.amber);
    return StatusColors(
      success: dark ? s.primary : s.primary,
      onSuccess: s.onPrimary,
      successContainer: s.primaryContainer,
      onSuccessContainer: s.onPrimaryContainer,
      warning: w.primary,
      onWarning: w.onPrimary,
      warningContainer: w.primaryContainer,
      onWarningContainer: w.onPrimaryContainer,
    );
  }

  @override
  StatusColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
  }) =>
      StatusColors(
        success: success ?? this.success,
        onSuccess: onSuccess ?? this.onSuccess,
        successContainer: successContainer ?? this.successContainer,
        onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
        warning: warning ?? this.warning,
        onWarning: onWarning ?? this.onWarning,
        warningContainer: warningContainer ?? this.warningContainer,
        onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer: Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
    );
  }
}

/// Camera screens always sit on black, whatever the app theme.
abstract final class CameraColors {
  static const background = Color(0xFF000000);
  static const scrim = Color(0xCC000000);

  // The capture screen's chrome, from the Figma file "Mobile Scanner App -
  // Design" (surface-dim and its 8/10% white state layers, M3 primary).
  static const surface = Color(0xFF131314);
  static const bar = Color(0xFF262627);

  /// Top bar and strip tiles (Figma md.sys.color.surface-container and -high, 2026-11).
  static const surfaceContainer = Color(0xFF1E1F20);
  static const surfaceContainerHigh = Color(0xFF282A2C);

  /// New receiving card (Figma 216:19555: slightly darker than the app bar).
  static const setupCard = Color(0xFF242424);
  static const tile = Color(0xFF2B2B2C);
  static const primary = Color(0xFF0B57D0);
  static const primaryContainer = Color(0xFFD3E3FD);
  static const highlight = Color(0xFF4C8DF6);
  static const dim = Color(0x99000000);

  /// Darker overlay (70% black), so the square cutout reads as the crop (Figma 216:18091).
  static const dimCutout = Color(0xB3000000);
  static const tileLabel = Color(0x80E1E3E1);
  static const readyContainer = Color(0xFFBEEFBB);
  static const onReadyContainer = Color(0xFF1F1F1F);
  static const checkOk = Color(0xFF80DA88);
  static const rowText = Color(0xFFF2F2F2);
  static const rowLine = Color(0xFF444746);
  static const handle = Color(0xFF7A7E7A);

  /// Focused field border and label (Figma md.sys.color.primary on dark).
  static const focusRing = Color(0xFFA8C7FA);
  static const secondaryButton = Color(0x1AE1E3E1);
  static const onCamera = Color(0xFFF2F2F2);
  static const pill = Color(0xE6303030);
  static const surfaceContainerHighest = Color(0xFF333537);
  static const outline = Color(0xFF8E918F);
  static const onSurfaceVariant = Color(0xFFC4C7C5);
}

extension StatusColorsX on BuildContext {
  StatusColors get status => Theme.of(this).extension<StatusColors>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}
