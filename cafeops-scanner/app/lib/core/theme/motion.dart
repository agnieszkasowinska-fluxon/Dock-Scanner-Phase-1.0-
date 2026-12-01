import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive motion springs (stiffness, damping ratio).
///
/// Spatial springs move things and may overshoot; effects springs change
/// color and opacity and never overshoot.
abstract final class Springs {
  static final spatialFast = _spring(800, 0.6);
  static final spatialDefault = _spring(380, 0.8);
  static final spatialSlow = _spring(200, 0.8);
  static final effectsFast = _spring(3800, 1.0);
  static final effectsDefault = _spring(1600, 1.0);
  static final effectsSlow = _spring(800, 1.0);

  static SpringDescription _spring(double stiffness, double ratio) =>
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: stiffness,
        ratio: ratio,
      );
}

/// A [Curve] that follows a spring from 0 to 1, for implicit animations.
class SpringCurve extends Curve {
  SpringCurve(this.spring) : _sim = SpringSimulation(spring, 0, 1, 0) {
    // Find when the spring settles so t=1 maps to the end of the motion.
    var t = 0.0;
    while (!_sim.isDone(t) && t < 3) {
      t += 1 / 120;
    }
    _settle = t == 0 ? 1 : t;
  }

  final SpringDescription spring;
  final SpringSimulation _sim;
  late final double _settle;

  /// How long the spring takes to settle; use as the animation duration.
  Duration get duration => Duration(milliseconds: (_settle * 1000).round());

  @override
  double transformInternal(double t) => _sim.x(t * _settle);
}

abstract final class Motion {
  static final spatialFast = SpringCurve(Springs.spatialFast);
  static final spatialDefault = SpringCurve(Springs.spatialDefault);
  static final spatialSlow = SpringCurve(Springs.spatialSlow);
  static final effectsFast = SpringCurve(Springs.effectsFast);
  static final effectsDefault = SpringCurve(Springs.effectsDefault);

  /// Use effects-only motion when the user asked for reduced motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
