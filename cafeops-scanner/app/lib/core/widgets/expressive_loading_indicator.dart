import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive loading indicator: a shape that morphs through the
/// Material shape set while it turns. Built in-house from `MaterialShapes`,
/// since `material_ui` has no LoadingIndicator yet.
class ExpressiveLoadingIndicator extends StatefulWidget {
  const ExpressiveLoadingIndicator({
    super.key,
    this.size = 48,
    this.color,
    this.contained = false,
  });

  final double size;
  final Color? color;

  /// Draws a circular container behind the shape.
  final bool contained;

  @override
  State<ExpressiveLoadingIndicator> createState() => _ExpressiveLoadingIndicatorState();
}

class _ExpressiveLoadingIndicatorState extends State<ExpressiveLoadingIndicator>
    with SingleTickerProviderStateMixin {
  static final _shapes = [
    MaterialShapes.softBurst,
    MaterialShapes.cookie9Sided,
    MaterialShapes.pentagon,
    MaterialShapes.pill,
    MaterialShapes.sunny,
    MaterialShapes.cookie4Sided,
    MaterialShapes.oval,
  ];
  static const _morph = Duration(milliseconds: 650);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _morph * _shapes.length,
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = widget.color ?? (widget.contained ? scheme.onPrimaryContainer : scheme.primary);
    final indicator = AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final pos = _c.value * _shapes.length;
        final i = pos.floor() % _shapes.length;
        final local = pos - pos.floor();
        // Spring-like: hold, then snap into the next shape with overshoot.
        final t = Curves.easeOutBack.transform(((local - 0.35) / 0.65).clamp(0.0, 1.0));
        final border = ShapeBorder.lerp(
          MaterialShapeBorder(shape: _shapes[i]),
          MaterialShapeBorder(shape: _shapes[(i + 1) % _shapes.length]),
          t,
        )!;
        return Transform.rotate(
          angle: _c.value * 2 * math.pi * 2,
          child: DecoratedBox(
            decoration: ShapeDecoration(shape: border, color: color),
            child: SizedBox.square(dimension: widget.size * (widget.contained ? 0.58 : 0.8)),
          ),
        );
      },
    );
    return Semantics(
      label: 'Loading',
      child: SizedBox.square(
        dimension: widget.size,
        child: widget.contained
            ? DecoratedBox(
                decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                child: Center(child: indicator),
              )
            : Center(child: indicator),
      ),
    );
  }
}
