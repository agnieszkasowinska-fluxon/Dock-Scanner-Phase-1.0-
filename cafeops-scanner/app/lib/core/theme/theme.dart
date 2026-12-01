import 'package:material_ui/material_ui.dart';

import 'color.dart';
import 'shapes.dart';
import 'type.dart';

/// The app's Material 3 Expressive theme. Dark is the only theme wired in;
/// [buildLightTheme] exists so light mode can be turned on later.
ThemeData buildDarkTheme() => _build(Brightness.dark);
ThemeData buildLightTheme() => _build(Brightness.light);

ThemeData _build(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = buildTextTheme(base.textTheme);

  final buttonShape = morphingButtonShape();
  const buttonPadding = WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 24, vertical: 16),
  );
  const buttonSize = WidgetStatePropertyAll(Size(64, 56));

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [StatusColors.from(scheme)],
    splashFactory: InkSparkle.splashFactory,
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: buttonShape,
        padding: buttonPadding,
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(text.titleMedium),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: buttonShape,
        padding: buttonPadding,
        minimumSize: buttonSize,
        textStyle: WidgetStatePropertyAll(text.titleMedium),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: buttonShape,
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        textStyle: WidgetStatePropertyAll(text.labelLarge),
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(
      variant: StyleVariant.material3Expressive,
    ),
    // Filled text fields with Expressive corners and an active indicator.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: UnderlineInputBorder(
        borderRadius: Corners.all(Corners.large),
        borderSide: BorderSide.none,
      ),
      enabledBorder: UnderlineInputBorder(
        borderRadius: Corners.all(Corners.large),
        borderSide: BorderSide.none,
      ),
      focusedBorder: UnderlineInputBorder(
        borderRadius: Corners.all(Corners.large),
        borderSide: BorderSide(color: scheme.primary, width: 3),
      ),
      errorBorder: UnderlineInputBorder(
        borderRadius: Corners.all(Corners.large),
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
      focusedErrorBorder: UnderlineInputBorder(
        borderRadius: Corners.all(Corners.large),
        borderSide: BorderSide(color: scheme.error, width: 3),
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainer,
      shape: Corners.rounded(Corners.largeIncreased),
      margin: EdgeInsets.zero,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      modalBackgroundColor: scheme.surfaceContainerLow,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Corners.extraLarge),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      shape: Corners.rounded(Corners.extraLarge),
      titleTextStyle: text.headlineSmall?.copyWith(color: scheme.onSurface),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: Corners.rounded(Corners.large),
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
      showCloseIcon: true,
      closeIconColor: scheme.onInverseSurface,
    ),
    chipTheme: ChipThemeData(shape: Corners.rounded(Corners.small)),
    listTileTheme: ListTileThemeData(
      shape: Corners.rounded(Corners.large),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
