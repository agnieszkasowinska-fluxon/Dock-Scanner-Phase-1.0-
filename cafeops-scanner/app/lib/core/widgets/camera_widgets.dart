import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointMode;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/recognition/barcode_shape.dart';
import '../theme/color.dart';
import '../util/viewfinder_math.dart';
import '../theme/motion.dart';
import '../theme/shapes.dart';
import '../theme/type.dart';
import 'camera_layer.dart';
import 'expressive_loading_indicator.dart';

/// Shutter that morphs on press: circle at rest, a cookie shape while
/// pressed, and the loading indicator while the photo is checked.
class MorphingShutter extends StatefulWidget {
  const MorphingShutter({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.semanticLabel = 'Capture photo',
    this.icon,
    this.size = 80,
    this.width,
  });

  /// A wider button (the alternative camera layout, Figma 837:49430): [width]
  /// by [size], a pill instead of a circle.
  final double? width;
  final VoidCallback? onPressed;
  final bool busy;
  final String semanticLabel;
  final IconData? icon;
  final double size;

  @override
  State<MorphingShutter> createState() => _MorphingShutterState();
}

class _MorphingShutterState extends State<MorphingShutter> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final wide = widget.width != null && widget.width! > widget.size;
    final ShapeBorder shape = wide
        ? RoundedRectangleBorder(borderRadius: Corners.all(_down ? 22 : widget.size))
        : MaterialShapeBorder(
            shape: _down ? MaterialShapes.cookie12Sided : MaterialShapes.circle,
          );
    final curve = Motion.spatialFast;
    return Opacity(
      // A shutter that cannot be pressed (too dark, R-C.118) is dimmed.
      opacity: widget.onPressed == null && !widget.busy ? 0.38 : 1,
      child: Semantics(
      button: true,
      label: widget.semanticLabel,
      enabled: widget.onPressed != null && !widget.busy,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          if (!widget.busy) widget.onPressed?.call();
        },
        child: Container(
          width: widget.width ?? widget.size,
          height: widget.size,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: wide ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: wide ? Corners.all(widget.size) : null,
            border: Border.all(color: CameraColors.onCamera, width: 3),
          ),
          child: AnimatedContainer(
            duration: curve.duration,
            curve: curve,
            decoration: ShapeDecoration(
              shape: shape,
              color: widget.busy ? scheme.primaryContainer : CameraColors.onCamera,
            ),
            child: Center(
              child: widget.busy
                  ? ExpressiveLoadingIndicator(size: 44, color: scheme.onPrimaryContainer)
                  : widget.icon == null
                  ? null
                  : Icon(widget.icon, color: Colors.black, size: 30),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

enum PillTone { neutral, ready, warning, error }

/// The guidance pill over the viewfinder.
class GuidancePill extends StatelessWidget {
  const GuidancePill({
    super.key,
    required this.text,
    required this.icon,
    this.tone = PillTone.neutral,
  });

  final String text;
  final IconData icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    final scheme = context.colors;
    final (bg, fg) = switch (tone) {
      PillTone.neutral => (CameraColors.pill, CameraColors.onCamera),
      PillTone.ready => (status.successContainer, status.onSuccessContainer),
      PillTone.warning => (status.warningContainer, status.onWarningContainer),
      PillTone.error => (scheme.errorContainer, scheme.onErrorContainer),
    };
    final curve = Motion.effectsDefault;
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: curve.duration,
        curve: curve,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: ShapeDecoration(shape: const StadiumBorder(), color: bg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: fg, fill: 1),
            const SizedBox(width: 8),
            Flexible(
              child: Text(text, style: context.text.labelLarge?.copyWith(color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The framing region drawn over the viewfinder: the camera is dimmed
/// outside a rounded cutout (Figma "Barcode scanning guide"), with an
/// optional rule-of-thirds grid, a crosshair, and a highlight where the
/// barcode was found.
class ViewfinderFrame extends StatelessWidget {
  const ViewfinderFrame({
    super.key,
    required this.insets,
    required this.ready,
    this.grid = false,
    this.warning = false,
    this.crosshair = false,
    this.highlight = false,
    this.plain = false,
    this.barcode,
    this.frameAspect = 1,
    this.zoom = 1,
  });

  /// Fractions of width/height (left, top, right, bottom).
  final EdgeInsets insets;
  final bool ready;
  final bool grid;
  final bool warning;

  /// Step 1: the plus mark in the middle of the frame.
  final bool crosshair;

  /// Step 1: a blue box on the barcode once one is in view.
  final bool highlight;

  /// Figma "Item scan - barcode": a bare 16 px rounded cutout in the dimmed camera, no
  /// outline, crosshair or box.
  final bool plain;

  /// A barcode found by shape (upright or rotated), as fractions of the camera
  /// frame. Corner brackets follow its four corners: white inside the cutout,
  /// green when the picture is ready, warning-coloured when any part is
  /// outside (R-C.119).
  final BarcodeShape? barcode;
  final double frameAspect;

  /// Zoom of the preview about its centre (the simulated camera).
  final double zoom;

  /// The corners of [barcode] in view pixels.
  static List<Offset> barcodeCorners({
    required BarcodeShape barcode,
    required Size view,
    required double frameAspect,
    required double zoom,
  }) => [
    for (final c in barcode.corners) framePointInView(c, view, frameAspect, zoom: zoom),
  ];

  /// True when [barcode] lies fully inside the cutout of a view of [view]
  /// (all four corners).
  static bool barcodeInside({
    required BarcodeShape barcode,
    required Size view,
    required double frameAspect,
    required double zoom,
    required EdgeInsets insets,
  }) {
    final mask = Rect.fromLTRB(
      view.width * insets.left,
      view.height * insets.top,
      view.width * (1 - insets.right),
      view.height * (1 - insets.bottom),
    );
    return barcodeCorners(barcode: barcode, view: view, frameAspect: frameAspect, zoom: zoom)
        .every(mask.contains);
  }

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    final color = warning
        ? status.warning
        : ready
        ? status.success
        : CameraColors.onCamera;
    return LayoutBuilder(
      builder: (context, c) {
        final rect = Rect.fromLTRB(
          c.maxWidth * insets.left,
          c.maxHeight * insets.top,
          c.maxWidth * (1 - insets.right),
          c.maxHeight * (1 - insets.bottom),
        );
        final corners = plain && barcode != null
            ? barcodeCorners(
                barcode: barcode!,
                view: Size(c.maxWidth, c.maxHeight),
                frameAspect: frameAspect,
                zoom: zoom,
              )
            : null;
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DimPainter(
                  rect,
                  plain ? 16 : null,
                  plain ? CameraColors.dimCutout : null,
                ),
              ),
            ),
            if (grid) Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            if (corners != null)
              Positioned.fill(
                child: CustomPaint(
                  painter: _BracketsPainter(
                    corners,
                    !corners.every(rect.contains)
                        ? status.warning
                        : ready
                        ? status.success
                        : Colors.white,
                  ),
                ),
              ),
            if (!plain)
              Positioned.fromRect(
                rect: rect,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedContainer(
                        duration: Motion.effectsDefault.duration,
                        curve: Motion.effectsDefault,
                        decoration: BoxDecoration(
                          borderRadius: Corners.all(Corners.extraLargeIncreased),
                          border: Border.all(color: color, width: ready || warning ? 3 : 1),
                        ),
                      ),
                    ),
                    if (crosshair)
                      const Center(
                        child: CustomPaint(size: Size(86, 86), painter: _CrosshairPainter()),
                      ),
                    if (highlight)
                      Positioned(
                        left: rect.width * 0.51,
                        top: rect.height * 0.41,
                        width: rect.width * 0.37,
                        height: rect.height * 0.22,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: CameraColors.highlight.withValues(alpha: 0.18),
                            border: Border.all(color: CameraColors.highlight, width: 2),
                            borderRadius: Corners.all(Corners.extraSmall),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Corner brackets around a recognised barcode, turned with it when it is
/// rotated: white, green when ready, warning-coloured when partly outside.
class _BracketsPainter extends CustomPainter {
  _BracketsPainter(this.corners, this.color);

  /// The four corners in view pixels: top-left, top-right, bottom-right,
  /// bottom-left of the barcode.
  final List<Offset> corners;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(
      corners.fold<double>(0, (a, c) => a + c.dx) / 4,
      corners.fold<double>(0, (a, c) => a + c.dy) / 4,
    );
    // A little outside the bars.
    final pts = [
      for (final c in corners)
        () {
          final d = c - centre;
          return d.distance == 0 ? c : c + d / d.distance * 8;
        }(),
    ];
    final shortest = [
      for (var i = 0; i < 4; i++) (pts[(i + 1) % 4] - pts[i]).distance,
    ].reduce(math.min);
    final arm = math.min(22.0, shortest / 3);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 4; i++) {
      final c = pts[i];
      final a = pts[(i + 3) % 4] - c, b = pts[(i + 1) % 4] - c;
      if (a.distance == 0 || b.distance == 0) continue;
      final da = a / a.distance, db = b / b.distance;
      final path = Path()
        ..moveTo(c.dx + da.dx * arm, c.dy + da.dy * arm)
        ..lineTo(c.dx + da.dx * 6, c.dy + da.dy * 6)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + db.dx * 6, c.dy + db.dy * 6)
        ..lineTo(c.dx + db.dx * arm, c.dy + db.dy * arm);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _BracketsPainter old) =>
      old.color != color || !listEquals(old.corners, corners);
}

class _DimPainter extends CustomPainter {
  _DimPainter(this.hole, [this.radius, this.color]);
  final Rect hole;
  final double? radius;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    // drawDRRect, not Path.combine: the combined path showed no hole in the web build.
    canvas.drawDRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      RRect.fromRectAndRadius(hole, Radius.circular(radius ?? Corners.extraLargeIncreased)),
      Paint()..color = color ?? CameraColors.dim,
    );
  }

  @override
  bool shouldRepaint(covariant _DimPainter old) =>
      old.hole != hole || old.radius != radius || old.color != color;
}

class _CrosshairPainter extends CustomPainter {
  const _CrosshairPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xB3FFFFFF)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), p);
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x66FFFFFF)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = size.width * i / 3, y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Round icon button styled for the black camera chrome.
class CameraIconButton extends StatelessWidget {
  const CameraIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.color = CameraColors.onCamera,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      isSelected: selected,
      style: IconButton.styleFrom(
        foregroundColor: selected ? Colors.black : color,
        backgroundColor: selected ? CameraColors.onCamera : Colors.transparent,
        minimumSize: const Size(48, 48),
      ),
      icon: Icon(icon),
    );
  }
}

/// One quality check row in a review sheet ("Sharpness · Sharp").
class QualityCheckRow extends StatelessWidget {
  const QualityCheckRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.tone = PillTone.ready,
  });

  final IconData icon;
  final String label;
  final String value;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    final scheme = context.colors;
    final color = switch (tone) {
      PillTone.ready => status.success,
      PillTone.warning => status.warning,
      PillTone.error => scheme.error,
      PillTone.neutral => scheme.onSurfaceVariant,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: context.text.bodyMedium)),
          Text(value, style: context.text.labelLarge?.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// Top bar of the capture screen: close, the step's name and "Step n / 5"
/// (Figma "Top Bar": 64 px app bar, 32 px bottom corners, soft shadow).
class CaptureTopBar extends StatelessWidget {
  const CaptureTopBar({
    super.key,
    required this.title,
    this.step,
    this.onClose,
    this.leading,
    this.trailing,
    this.afterClose,
    this.closeTooltip = 'Exit camera',
  });

  /// Sits right after the close button (the camera layout switch on step 1).
  final Widget? afterClose;

  final String title;

  /// "Step N / 5" on the right; none on screens outside the 5 steps.
  final int? step;
  final VoidCallback? onClose;

  /// Replaces the close button (New receiving keeps its Skip button).
  final Widget? leading;

  /// Replaces "Step N / 5" on the right.
  final Widget? trailing;
  final String closeTooltip;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: CameraColors.surfaceContainer,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(Corners.extraLargeIncreased)),
        boxShadow: [
          BoxShadow(color: Color(0x1A000000), blurRadius: 2),
          BoxShadow(color: Color(0x0D000000), offset: Offset(0, 2), blurRadius: 4, spreadRadius: 1),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                left: 4,
                child:
                    leading ??
                    CameraIconButton(
                      icon: Symbols.close_rounded,
                      tooltip: closeTooltip,
                      onPressed: onClose,
                      color: CameraColors.onSurfaceVariant,
                    ),
              ),
              // Centred, at most 300 px, and never under "Step N / 5" or the
              // buttons: on a narrow screen a long title ends in "…".
              LayoutBuilder(
                builder: (context, c) {
                  final reserve = trailing == null && step != null ? 93.0 : 56.0;
                  final room = 2 * (c.maxWidth / 2 - reserve);
                  return SizedBox(
                    width: room.clamp(0.0, 300.0),
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CaptureType.titleLarge.copyWith(color: CameraColors.onSurfaceVariant),
                    ),
                  );
                },
              ),
              if (afterClose != null && leading == null) Positioned(left: 52, child: afterClose!),
              if (trailing != null)
                Positioned(right: 4, child: trailing!)
              else if (step != null)
                Positioned(
                  right: 20,
                  child: SizedBox(
                    width: 73,
                    child: Text(
                      'Step $step / 5',
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      style: CaptureType.titleSmall.copyWith(color: CameraColors.onSurfaceVariant),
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

/// The live guidance message at the top of the camera (Figma "Capture
/// readiness"): icon and Title Medium text, 43 px tall. Plain on the camera
/// while guiding; green when ready.
class CaptureReadiness extends StatelessWidget {
  const CaptureReadiness({
    super.key,
    required this.text,
    required this.icon,
    this.tone = PillTone.neutral,
  });

  final String text;
  final IconData icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    final scheme = context.colors;
    final (bg, fg) = switch (tone) {
      PillTone.neutral => (Colors.transparent, const Color(0xFFE3E3E3)),
      PillTone.ready => (CameraColors.readyContainer, CameraColors.onReadyContainer),
      PillTone.warning => (status.warningContainer, status.onWarningContainer),
      PillTone.error => (scheme.errorContainer, scheme.onErrorContainer),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        height: 43,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: ShapeDecoration(shape: const StadiumBorder(), color: bg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: fg),
            const SizedBox(width: 12),
            Flexible(
              child: Text(text, style: CaptureType.titleMedium.copyWith(color: fg)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The flash control at the bottom left (Figma "Retake button" holding a
/// 36 px pill): icon and mode, tap to cycle.
class FlashPill extends StatelessWidget {
  const FlashPill({super.key, required this.mode, required this.onPressed, this.inRow = false});

  final FlashMode mode;
  final VoidCallback onPressed;

  /// The alternative camera layout's action row (Figma 631:123446): 96 x 56,
  /// a 4 % white fill, instead of the small chip over the camera.
  final bool inRow;

  @override
  Widget build(BuildContext context) {
    final label = switch (mode) {
      FlashMode.off => 'Off',
      FlashMode.auto => 'Auto',
      FlashMode.on => 'On',
    };
    return Semantics(
      button: true,
      label: mode.label,
      excludeSemantics: true,
      child: Material(
        color: inRow ? CameraColors.surfaceContainer : const Color(0x1AFFFFFF),
        borderRadius: Corners.all(Corners.extraLargeIncreased),
        child: InkWell(
          borderRadius: Corners.all(Corners.extraLargeIncreased),
          onTap: onPressed,
          child: Container(
            width: inRow ? 96 : null,
            height: inRow ? 56 : null,
            alignment: inRow ? Alignment.center : null,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mode.icon, size: 24, color: Colors.white),
                const SizedBox(width: 4),
                Text(label, style: CaptureType.labelMedium.copyWith(color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A 48 x 81 icon button in the bottom row (Figma "Retake button").
class BottomBarIconButton extends StatelessWidget {
  const BottomBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: Corners.all(Corners.largeIncreased),
          onTap: onPressed,
          child: SizedBox(width: 48, height: 81, child: Icon(icon, size: 24, color: Colors.white)),
        ),
      ),
    );
  }
}

/// "Image looks good" row at the top of a review sheet, with the close X
/// (Figma "Review heading": Headline Medium, 24 px status icon, 36 px close).
class ReviewHeading extends StatelessWidget {
  const ReviewHeading({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.badgeColor,
  });

  final IconData icon;
  final Color color;
  final String title;

  /// A 24 px rounded badge of this colour behind a smaller [icon] (Figma
  /// error heading), instead of a bare icon.
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final badge = badgeColor != null;
    return SizedBox(
      height: badge ? 52 : 53,
      child: Row(
        crossAxisAlignment: badge ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: badge ? 0 : 2, top: badge ? 0 : 5),
            child: badgeColor == null
                ? Icon(icon, color: color, size: 24, fill: 1)
                : Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: badgeColor, borderRadius: Corners.all(12)),
                    child: Icon(icon, color: color, size: 16, weight: 600),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CaptureType.headlineMedium.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// The question that heads Group C's drawer after a picture: no badge, and it
/// folds into up to two lines to fit the width (R-C.125).
class QuestionHeading extends StatelessWidget {
  const QuestionHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 52),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: designText(24, 32, 400).copyWith(color: Colors.white),
        ),
      ),
    ),
  );
}

/// The big photo in a review sheet. It takes the space the sheet has left,
/// up to [maxHeight] (Figma "Image": 372 px wide, about 29 px corners), and
/// the photo fits inside it. A scaled, blurred, grainy copy of the photo
/// fills the shape wherever the photo doesn't reach.
class ReviewPhoto extends StatelessWidget {
  const ReviewPhoto({
    super.key,
    required this.jpeg,
    this.maxHeight = 379,
    this.blur = false,
    this.radius = 29.5,
  });

  final Uint8List? jpeg;
  final double maxHeight;

  /// Corner radius (Figma error sheets: 24).
  final double radius;

  /// Blurry captures are shown blurred (R-C.12).
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final bytes = jpeg;
    Widget image(BoxFit fit) => Image.memory(
      bytes!,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: Corners.all(radius),
          border: Border.all(color: Colors.black, width: 0.9),
        ),
        clipBehavior: Clip.antiAlias,
        child: bytes == null
            ? null
            : Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: ColorFiltered(
                      colorFilter: const ColorFilter.mode(Color(0x55000000), BlendMode.srcOver),
                      child: image(BoxFit.cover),
                    ),
                  ),
                  const CustomPaint(painter: _GrainPainter()),
                  ImageFiltered(
                    imageFilter: blur
                        ? ImageFilter.blur(sigmaX: 3, sigmaY: 3)
                        : ImageFilter.blur(sigmaX: 0.01, sigmaY: 0.01),
                    child: image(BoxFit.contain),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Film grain over the blurred backdrop: scattered light and dark pixels,
/// the same on every paint.
class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final count = (size.width * size.height / 6).round();
    final light = Float32List(count * 2);
    final dark = Float32List(count * 2);
    for (var i = 0; i < count * 2; i += 2) {
      light[i] = rnd.nextDouble() * size.width;
      light[i + 1] = rnd.nextDouble() * size.height;
      dark[i] = rnd.nextDouble() * size.width;
      dark[i + 1] = rnd.nextDouble() * size.height;
    }
    canvas.drawRawPoints(
      PointMode.points,
      light,
      Paint()
        ..color = const Color(0x2EFFFFFF)
        ..strokeWidth = 1.2,
    );
    canvas.drawRawPoints(
      PointMode.points,
      dark,
      Paint()
        ..color = const Color(0x38000000)
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Retake and Next step (Figma "button panel / highlight right"): a 96 px
/// replay button and a wide blue pill with the arrow in front of the label,
/// 4 px apart. Used by every photo sheet that can go on.
class ReviewActions extends StatelessWidget {
  const ReviewActions({
    super.key,
    required this.onRetake,
    required this.onNext,
    required this.nextLabel,
    required this.nextIcon,
  });

  final VoidCallback? onRetake;
  final VoidCallback? onNext;
  final String nextLabel;
  final IconData nextIcon;

  @override
  Widget build(BuildContext context) {
    final enabled = onNext != null;
    final label = Text(
      nextLabel,
      style: designText(
        24,
        32,
        400,
      ).copyWith(color: enabled ? Colors.white : CameraColors.tileLabel),
    );
    final icon = Icon(nextIcon, size: 32, color: enabled ? Colors.white : CameraColors.tileLabel);
    return Row(
      children: [
        Tooltip(
          message: 'Retake',
          child: Material(
            color: CameraColors.surfaceContainerHighest,
            borderRadius: Corners.all(Corners.largeIncreased),
            child: InkWell(
              borderRadius: Corners.all(Corners.largeIncreased),
              onTap: onRetake,
              child: const SizedBox(
                width: 96,
                height: 96,
                child: Icon(Symbols.replay_rounded, size: 32, color: CameraColors.rowText),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Material(
            color: enabled ? CameraColors.primary : CameraColors.tile,
            borderRadius: Corners.all(60),
            child: InkWell(
              borderRadius: Corners.all(60),
              onTap: onNext,
              child: SizedBox(
                height: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon,
                    const SizedBox(width: 12),
                    Flexible(child: label),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Actions of a failed capture (Figma "button panel / highlight left"): a wide
/// blue **Retake** pill and a disabled square next-arrow, 96 px, 4 px apart.
class ReviewRetakeActions extends StatelessWidget {
  const ReviewRetakeActions({super.key, required this.onRetake});

  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Material(
            color: CameraColors.primary,
            borderRadius: Corners.all(Corners.full),
            child: InkWell(
              borderRadius: Corners.all(Corners.full),
              onTap: onRetake,
              child: SizedBox(
                height: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Symbols.replay_rounded, size: 32, color: CameraColors.rowText),
                    const SizedBox(width: 12),
                    Text('Retake', style: designText(24, 32, 400).copyWith(color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: CameraColors.surfaceContainerHighest,
            borderRadius: Corners.all(Corners.largeIncreased),
          ),
          child: const Icon(Symbols.arrow_forward_rounded, size: 32, color: Color(0xFF8E918F)),
        ),
      ],
    );
  }
}

/// The two buttons of the barcode failure sheet as one pair that morphs
/// (R-C.112). Without a valid number: a wide blue **Retake** pill and a grey,
/// disabled arrow square. With one: a small grey retake square and a wide blue
/// **Next step** pill. Moving between the two changes each button's width,
/// colour, corner radius and label together, so the blue one seems to hand
/// over from the left button to the right.
class BarcodeFailedActions extends StatelessWidget {
  const BarcodeFailedActions({
    super.key,
    required this.canContinue,
    required this.onRetake,
    required this.onNext,
    required this.nextLabel,
    required this.nextIcon,
  });

  final bool canContinue;
  final VoidCallback onRetake;
  final VoidCallback onNext;
  final String nextLabel;
  final IconData nextIcon;

  static const _square = 96.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: canContinue ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
      builder: (context, t, _) {
        return LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth - _square - _gap;
            final leftW = _lerp(wide, _square, t);
            final rightW = _lerp(_square, wide, t);
            final label = designText(24, 32, 400);
            return Row(
              children: [
                _MorphButton(
                  tooltip: 'Retake',
                  width: leftW,
                  color: Color.lerp(
                    CameraColors.primary,
                    CameraColors.surfaceContainerHighest,
                    t,
                  )!,
                  radius: _lerp(60, Corners.largeIncreased, t),
                  onTap: onRetake,
                  icon: Symbols.replay_rounded,
                  iconColor: CameraColors.rowText,
                  label: t < 1 ? 'Retake' : null,
                  labelStyle: label.copyWith(color: Colors.white),
                  labelFactor: 1 - t,
                ),
                const SizedBox(width: _gap),
                _MorphButton(
                  tooltip: nextLabel,
                  width: rightW,
                  color: Color.lerp(
                    CameraColors.surfaceContainerHighest,
                    CameraColors.primary,
                    t,
                  )!,
                  radius: _lerp(Corners.largeIncreased, 60, t),
                  onTap: canContinue ? onNext : null,
                  icon: nextIcon,
                  iconColor: Color.lerp(const Color(0xFF8E918F), Colors.white, t)!,
                  label: t > 0 ? nextLabel : null,
                  labelStyle: label.copyWith(color: Colors.white),
                  labelFactor: t,
                ),
              ],
            );
          },
        );
      },
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}

class _MorphButton extends StatelessWidget {
  const _MorphButton({
    required this.tooltip,
    required this.width,
    required this.color,
    required this.radius,
    required this.onTap,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelStyle,
    required this.labelFactor,
  });

  final String tooltip;
  final double width;
  final Color color;
  final double radius;
  final VoidCallback? onTap;
  final IconData icon;
  final Color iconColor;
  final String? label;
  final TextStyle labelStyle;

  /// 0 hides the label (its width and opacity), 1 shows it.
  final double labelFactor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: width,
        height: 96,
        child: Material(
          color: color,
          borderRadius: Corners.all(radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ClipRect(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 32, color: iconColor),
                    if (label != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: labelFactor.clamp(0.0, 1.0),
                        child: Opacity(
                          opacity: labelFactor.clamp(0.0, 1.0),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(label!, maxLines: 1, softWrap: false, style: labelStyle),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An icon over a label in the action row (Figma "Camera navigation segment":
/// 24 px icon, Label Medium, on-surface-variant). [crossed] strikes the icon
/// through for the "No ..." actions.
class ActionSegment extends StatelessWidget {
  const ActionSegment({
    super.key,
    this.icon,
    this.glyph,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.crossed = false,
    this.horizontal = false,
  });

  /// Icon and label side by side (the alternative camera layout, Figma 631:123456).
  final bool horizontal;

  final IconData? icon;

  /// Text drawn in the icon's place, for a symbol the icon font lacks ("123").
  final String? glyph;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;
  final bool crossed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: Corners.all(16),
          onTap: onPressed,
          child: Flex(
            direction: horizontal ? Axis.horizontal : Axis.vertical,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CustomPaint(
                  foregroundPainter: crossed ? const StrikePainter() : null,
                  child: glyph != null
                      ? Center(
                          child: Text(
                            glyph!,
                            style: designText(
                              14,
                              20,
                              700,
                            ).copyWith(color: CameraColors.onSurfaceVariant),
                          ),
                        )
                      : Icon(icon, size: 24, color: CameraColors.onSurfaceVariant),
                ),
              ),
              SizedBox(width: horizontal ? 4 : 0, height: horizontal ? 0 : 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CaptureType.labelMedium.copyWith(color: CameraColors.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A step's icon with the diagonal stroke over it: the step was reported as
/// not existing (R-C.123).
class CrossedIcon extends StatelessWidget {
  const CrossedIcon(this.icon, {super.key, this.size = 24, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? CameraColors.onSurfaceVariant;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        foregroundPainter: StrikePainter(color: c),
        child: Icon(icon, size: size, color: c),
      ),
    );
  }
}

/// The diagonal stroke over a crossed-out icon.
class StrikePainter extends CustomPainter {
  const StrikePainter({this.color = CameraColors.onSurfaceVariant});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.12, size.height * 0.88),
      Offset(size.width * 0.88, size.height * 0.12),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
