import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/color.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../session/session_controller.dart';

/// The first screen of the prototype (spec 01 §2.1), laid out as in Figma
/// "QR assignment confirmation" (446:28265): a row of shapes with a scanning
/// tile in the middle, the name and one line under it, and the Start new
/// receiving button at the bottom.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});

  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen>
    with SingleTickerProviderStateMixin {
  /// The opening: the row fades in, then the name, the line under it and the
  /// button arrive one after another (R-S.28).
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // With reduced motion everything is simply there.
    if (Motion.reduced(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  /// [child] fades in and rises 14 px between [from] and [to] (0 to 1 of the opening).
  Widget _reveal(double from, double to, Widget child, {double rise = 14}) {
    final curve = CurvedAnimation(
      parent: _intro,
      curve: Interval(from, to, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curve,
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, rise * (1 - curve.value)),
          child: child,
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    // A Scaffold, so snackbars (batch saved) have a place to show.
    return Scaffold(
      backgroundColor: CameraColors.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // The shapes sit about 252 px down a 917 px screen, then the text.
            const Spacer(flex: 200),
            _Hero(intro: _intro),
            const SizedBox(height: 64),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 50),
              child: Column(
                children: [
                  _reveal(
                    0.25,
                    0.65,
                    Text(
                      'Dock Scanner',
                      textAlign: TextAlign.center,
                      style: CaptureType.headlineMedium.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _reveal(
                    0.4,
                    0.8,
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 312),
                      child: Text(
                        'Scan, photograph, and tag the items received with each order.',
                        textAlign: TextAlign.center,
                        style: designText(
                          14,
                          20,
                          400,
                        ).copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(flex: 330),
            _reveal(
              0.55,
              1.0,
              Padding(
                // 32 px from the sides and 40 px from the bottom edge.
                padding: EdgeInsets.fromLTRB(32, 0, 32, 40 + bottom),
                child: Material(
                  color: CameraColors.primary,
                  borderRadius: Corners.all(Corners.full),
                  child: InkWell(
                    borderRadius: Corners.all(Corners.full),
                    onTap: ref.read(sessionProvider.notifier).startNewReceiving,
                    child: SizedBox(
                      height: 96,
                      width: double.infinity,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Symbols.add_rounded,
                            size: 32,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              'Start',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: designText(
                                24,
                                32,
                                400,
                              ).copyWith(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The row of shapes (Figma 446:28265) as a conveyor of items: a yellow flower,
/// a green tile and a purple burst, 192 px apart, running off both edges. The
/// one in the middle is scanned: the white line fades in at its top, moves to
/// its bottom and fades out. When the scan is complete the whole row slides
/// right by one place and the next item is scanned (R-S.26).
class _Hero extends StatefulWidget {
  const _Hero({required this.intro});

  /// The opening of the page (0 to 1). The items arrive during it and the
  /// scanning starts once it is over (R-S.28).
  final Animation<double> intro;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  static const _yellow = Color(0xFFFFC52E);
  static const _purple = Color(0xFFC99BFF);
  static const _spacing = 192.0;

  /// One round: the scan (0 to 0.7 of it), then the slide to the next item.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  int _cycle = 0;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _cycle++;
        _c.forward(from: 0);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // With reduced motion the row stands still, as drawn.
    if (Motion.reduced(context)) return;
    // Scanning starts only when the whole page has arrived.
    if (widget.intro.isCompleted) {
      _c.forward();
    } else {
      widget.intro.addStatusListener(_onIntro);
    }
  }

  void _onIntro(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    widget.intro.removeStatusListener(_onIntro);
    _c.forward();
  }

  @override
  void dispose() {
    widget.intro.removeStatusListener(_onIntro);
    _c.dispose();
    super.dispose();
  }

  Widget _item(int j) {
    switch (((j % 3) + 3) % 3) {
      case 1:
        return _shape(MaterialShapes.flower, _yellow);
      case 2:
        return _shape(MaterialShapes.softBurst, _purple);
      default:
        return Container(
          width: 100,
          height: 100,
          margin: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: Corners.all(28),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFB9EDB9), Color(0xFF8FD08F)],
            ),
          ),
        );
    }
  }

  /// Top, height and width of the drawn object inside its 120 px box.
  (double, double, double) _bounds(int j) =>
      ((j % 3) + 3) % 3 == 0 ? (10, 100, 100) : (0, 120, 120);

  /// An item that is [done] of the way scanned: blurred below the line and
  /// sharp above it (Figma 694:22915), so it sharpens as the line passes.
  Widget _scanned(int j, double done) {
    if (done >= 1) return _item(j);
    // Padded, so the blur is not cut off at the edge of the 120 px box.
    final blurred = Positioned(
      left: -24,
      top: -24,
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: Padding(padding: const EdgeInsets.all(24), child: _item(j)),
      ),
    );
    if (done <= 0) {
      return SizedBox(
        width: 120,
        height: 120,
        child: Stack(clipBehavior: Clip.none, children: [blurred]),
      );
    }
    final (top, h, _) = _bounds(j);
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The blur stays only below the line: what the line has passed is
          // sharp, with no blur left around it.
          ClipRect(
            clipper: _BelowClip(top + h * done),
            child: SizedBox(
              width: 120,
              height: 120,
              child: Stack(clipBehavior: Clip.none, children: [blurred]),
            ),
          ),
          ClipRect(clipper: _TopClip(top + h * done), child: _item(j)),
        ],
      ),
    );
  }

  /// An item arriving as the page opens: it fades in and grows from 80%, the
  /// middle one first and the others a little later, further out the later.
  Widget _arrive(int ring, Widget child) {
    final t = Interval(
      0.1 * ring,
      0.5 + 0.1 * ring,
      curve: Curves.easeOutBack,
    ).transform(widget.intro.value);
    if (widget.intro.value >= 1) return child;
    return Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
    );
  }

  Widget _shape(RoundedPolygon shape, Color color) => Container(
    width: 120,
    height: 120,
    decoration: ShapeDecoration(
      shape: MaterialShapeBorder(shape: shape),
      color: color,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      width: double.infinity,
      child: LayoutBuilder(
        // Clipped at the sides only, so the blur is not cut off above or below.
        builder: (context, box) => ClipRect(
          clipper: const _SideClip(),
          child: AnimatedBuilder(
            animation: Listenable.merge([_c, widget.intro]),
            builder: (context, _) {
              final t = _c.value;
              // 0 to 1 over the scan, 0 to 1 over the slide.
              final scan = (t / 0.7).clamp(0.0, 1.0);
              final slide = Curves.easeInOutCubicEmphasized.transform(
                ((t - 0.7) / 0.3).clamp(0.0, 1.0),
              );
              final lineFade = scan <= 0 || scan >= 1
                  ? 0.0
                  : (scan < 0.14
                        ? scan / 0.14
                        : (scan > 0.86 ? (1 - scan) / 0.14 : 1.0));
              final cx = box.maxWidth / 2;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // The item in the middle is number -cycle; five of them are drawn, and
                  // the row moves right by one place while it slides.
                  for (var k = -2; k <= 2; k++)
                    Positioned(
                      left: cx + (k + slide) * _spacing - 60,
                      top: 0,
                      // Items still to scan are blurred, the one being scanned
                      // sharpens under the line, scanned ones are sharp.
                      child: _arrive(
                        k.abs(),
                        _scanned(k - _cycle, k < 0 ? 0 : (k == 0 ? scan : 1)),
                      ),
                    ),
                  // The scan line over the middle item (Figma: 123 x 6 px).
                  // It is 23 px wider than the object it scans (123 over 100).
                  Positioned(
                    left: cx - (_bounds(-_cycle).$3 + 23) / 2,
                    top: _bounds(-_cycle).$1 + _bounds(-_cycle).$2 * scan - 3,
                    child: Opacity(
                      opacity: lineFade,
                      child: Container(
                        width: _bounds(-_cycle).$3 + 23,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: Corners.all(4),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Shows only what is above [y] (and a margin around the sides).
class _TopClip extends CustomClipper<Rect> {
  const _TopClip(this.y);
  final double y;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, 0, size.width, y);

  @override
  bool shouldReclip(_TopClip old) => old.y != y;
}

/// Shows only what is below [y], with room for a blur around the sides.
class _BelowClip extends CustomClipper<Rect> {
  const _BelowClip(this.y);
  final double y;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-30, y, size.width + 30, size.height + 30);

  @override
  bool shouldReclip(_BelowClip old) => old.y != y;
}

/// Clips at the left and right edges but leaves room above and below.
class _SideClip extends CustomClipper<Rect> {
  const _SideClip();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -40, size.width, size.height + 40);

  @override
  bool shouldReclip(_SideClip old) => false;
}
