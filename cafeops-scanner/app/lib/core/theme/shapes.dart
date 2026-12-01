import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive corner scale.
abstract final class Corners {
  static const none = 0.0;
  static const extraSmall = 4.0;
  static const small = 8.0;
  static const medium = 12.0;
  static const large = 16.0;
  static const largeIncreased = 20.0;
  static const extraLarge = 28.0;
  static const extraLargeIncreased = 32.0;
  static const extraExtraLarge = 48.0;
  static const full = 999.0;

  static BorderRadius all(double r) => BorderRadius.all(Radius.circular(r));
  static RoundedRectangleBorder rounded(double r) =>
      RoundedRectangleBorder(borderRadius: all(r));
}

/// Pill at rest, squarer while pressed: the Expressive "shape morph" on press.
/// Animates because ButtonStyle lerps shapes between states.
WidgetStateProperty<OutlinedBorder> morphingButtonShape({
  double pressed = Corners.medium,
}) {
  return WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.pressed)) {
      return Corners.rounded(pressed);
    }
    return const StadiumBorder();
  });
}
