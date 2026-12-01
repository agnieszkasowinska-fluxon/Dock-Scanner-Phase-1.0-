import 'package:material_ui/material_ui.dart';

import '../theme/color.dart';
import '../theme/shapes.dart';
import '../theme/type.dart';

/// Figma "Mobile Scanner App - Design" building blocks shared by the screens
/// outside the camera: New receiving, Review pictures, Assign QR tag and
/// Scan completed. Values are the design's (surface-dim page, 32 px
/// surfaces, 96 px action buttons).

/// Page background with the app bar on top (Figma "Top Bar") and a rounded
/// content card below it, 4 px from the sides and the bottom.
class FigmaPage extends StatelessWidget {
  const FigmaPage({
    super.key,
    required this.child,
    this.bottom,
    this.padded = true,
    this.color = CameraColors.bar,
    this.bottomMargin = 0,
  });

  /// Rounded surface body. Fills the space under the app bar.
  final Widget child;

  /// Pinned under [child], full width (the action panel).
  final Widget? bottom;

  /// 20 px inside the card; off when the card has its own layout.
  final bool padded;

  /// Card colour.
  final Color color;

  /// Space between the card and the bottom of the screen.
  final double bottomMargin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, 4, 4, bottomMargin),
      child: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: color,
                borderRadius: Corners.all(Corners.extraLargeIncreased),
              ),
              padding: padded ? const EdgeInsets.all(20) : EdgeInsets.zero,
              child: child,
            ),
          ),
          ?bottom,
        ],
      ),
    );
  }
}

/// Bottom action panel (Figma "button panel / highlight right"): a square
/// icon button and a 96 px pill beside it, on the #262627 bar with 32 px
/// top corners.
class FigmaActionPanel extends StatelessWidget {
  const FigmaActionPanel({
    super.key,
    required this.leadingIcon,
    required this.leadingTooltip,
    required this.onLeading,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color = CameraColors.bar,
  });

  /// The panel's fill; transparent when it sits inside another surface.
  final Color color;
  final IconData leadingIcon;
  final String leadingTooltip;
  final VoidCallback? onLeading;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Corners.extraLargeIncreased),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Tooltip(
                message: leadingTooltip,
                child: Material(
                  color: CameraColors.surfaceContainerHighest,
                  borderRadius: Corners.all(Corners.largeIncreased),
                  child: InkWell(
                    borderRadius: Corners.all(Corners.largeIncreased),
                    onTap: onLeading,
                    child: SizedBox(
                      width: 96,
                      height: 96,
                      child: Icon(leadingIcon, size: 32, color: CameraColors.rowText),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Material(
                  color: enabled ? CameraColors.primary : CameraColors.tile,
                  borderRadius: Corners.all(Corners.full),
                  child: InkWell(
                    borderRadius: Corners.all(Corners.full),
                    onTap: onPressed,
                    child: SizedBox(
                      height: 96,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            icon,
                            size: 32,
                            color: enabled ? Colors.white : CameraColors.tileLabel,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: designText(
                                24,
                                32,
                                400,
                              ).copyWith(color: enabled ? Colors.white : CameraColors.tileLabel),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Theme for the form on New receiving: Figma outlined 56 px text fields
/// (4 px corners, 1 px outline) and the 96 px primary button.
ThemeData figmaFormTheme(ThemeData base) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: Corners.all(Corners.extraSmall),
    borderSide: BorderSide(color: color, width: width),
  );
  final scheme = base.colorScheme;
  return base.copyWith(
    inputDecorationTheme: InputDecorationThemeData(
      filled: false,
      border: border(CameraColors.outline, 1),
      enabledBorder: border(CameraColors.outline, 1),
      focusedBorder: border(CameraColors.highlight, 2),
      errorBorder: border(scheme.error, 1),
      focusedErrorBorder: border(scheme.error, 3),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: CaptureType.bodyLarge.copyWith(color: CameraColors.onSurfaceVariant),
      floatingLabelStyle: designText(
        12,
        16,
        400,
        tracking: 0.1,
      ).copyWith(color: CameraColors.onSurfaceVariant),
      errorStyle: designText(12, 16, 400, tracking: 0.1).copyWith(color: scheme.error),
      helperStyle: designText(
        12,
        16,
        400,
        tracking: 0.1,
      ).copyWith(color: CameraColors.onSurfaceVariant),
      prefixIconColor: CameraColors.onSurfaceVariant,
      suffixIconColor: CameraColors.onSurfaceVariant,
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
    ),
  );
}
