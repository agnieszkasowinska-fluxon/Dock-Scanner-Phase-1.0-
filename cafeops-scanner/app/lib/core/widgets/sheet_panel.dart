import 'package:material_ui/material_ui.dart';

import '../theme/color.dart';
import '../theme/motion.dart';
import '../theme/shapes.dart';
import 'zoomable_view.dart';

/// A sheet surface with a drag handle; dragging it down runs [onDismiss]
/// (R-X.11: drag-down equals the secondary action).
class DragSheetPanel extends StatefulWidget {
  const DragSheetPanel({
    super.key,
    required this.child,
    required this.onDismiss,
    this.color,
    this.handleColor,
    this.handleWidth = 32,
    this.radius = Corners.extraLarge,
    this.handleMargin = 16,
  });
  final Widget child;
  final VoidCallback onDismiss;

  /// Overrides for the capture screen's sheets (Figma review frame).
  final Color? color;
  final Color? handleColor;
  final double handleWidth;
  final double radius;

  /// Space above and below the handle.
  final double handleMargin;

  @override
  State<DragSheetPanel> createState() => _DragSheetPanelState();
}

class _DragSheetPanelState extends State<DragSheetPanel> {
  double _dy = 0;

  @override
  Widget build(BuildContext context) {
    final curve = Motion.spatialDefault;
    return GestureDetector(
      // A zoomed photo is panned, not dragged away (R-X.18).
      onVerticalDragUpdate: (d) {
        if (ZoomLock.active) return;
        setState(() => _dy = (_dy + d.delta.dy).clamp(0, 400));
      },
      onVerticalDragEnd: (_) {
        if (_dy > 80) widget.onDismiss();
        setState(() => _dy = 0);
      },
      child: AnimatedContainer(
        duration: _dy == 0 ? curve.duration : Duration.zero,
        curve: curve,
        transform: Matrix4.translationValues(0, _dy, 0),
        decoration: BoxDecoration(
          color: widget.color ?? context.colors.surfaceContainerLow,
          borderRadius: BorderRadius.vertical(top: Radius.circular(widget.radius)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'Drag down to dismiss',
              child: Container(
                margin: EdgeInsets.symmetric(vertical: widget.handleMargin),
                width: widget.handleWidth,
                height: 4,
                decoration: BoxDecoration(
                  color:
                      widget.handleColor ?? context.colors.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: Corners.all(Corners.full),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

/// Slides its child up from the bottom edge when it first appears. Uses an
/// effects spring (no overshoot), so the sheet never lifts off the edge;
/// with reduced motion it just appears.
class SlideUpSheet extends StatelessWidget {
  const SlideUpSheet({super.key, required this.child});
  final Widget child;

  static final _curve = SpringCurve(Springs.effectsSlow);

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _curve.duration,
      curve: _curve,
      builder: (context, v, child) =>
          FractionalTranslation(translation: Offset(0, 1 - v), child: child),
      child: child,
    );
  }
}

/// The content of a sheet that holds an input. It is laid out in what the
/// keyboard leaves of the screen, scrolls when it does not fit, and scrolls the
/// focused input into view when the keyboard opens (R-X.15). Put it inside the
/// sheet's surface, below any padding for the keyboard.
class KeyboardSheetBody extends StatefulWidget {
  const KeyboardSheetBody({super.key, required this.child, this.reserved = 40});

  final Widget child;

  /// Height the sheet uses around this body (drag handle and margins).
  final double reserved;

  @override
  State<KeyboardSheetBody> createState() => _KeyboardSheetBodyState();
}

class _KeyboardSheetBodyState extends State<KeyboardSheetBody> {
  double _keyboard = 0;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_reveal);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reveal);
    super.dispose();
  }

  /// Scrolls the focused input to the middle of what is visible, once the
  /// keyboard animation has settled.
  void _reveal() {
    for (final delay in const [60, 350]) {
      Future<void>.delayed(Duration(milliseconds: delay), () {
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (!mounted || ctx == null || !ctx.mounted) return;
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.viewInsets.bottom != _keyboard) {
      _keyboard = mq.viewInsets.bottom;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
    final available = mq.size.height - mq.viewInsets.bottom - mq.padding.top - widget.reserved;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: available < 160 ? 160 : available),
      child: SingleChildScrollView(child: widget.child),
    );
  }
}
