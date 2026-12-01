import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// While a photo in a sheet is zoomed, or two fingers are on it, the sheet
/// must not be dragged down: panning the photo is not a dismiss (R-X.18).
class ZoomLock {
  ZoomLock._();

  static int _holders = 0;

  /// True while a [ZoomableView] is zoomed or being pinched.
  static bool get active => _holders > 0;

  static void acquire() => _holders++;

  static void release() => _holders = math.max(0, _holders - 1);
}

/// Lets [child] be zoomed in place: pinch with two fingers, or double-tap to
/// zoom in and out; a zoomed photo is moved with one finger. At normal size it
/// does nothing, so the sheet around it still drags down as before. The child
/// stays inside its own box (the caller clips it). Reads the raw pointers, so a
/// drag on the photo is not lost to the sheet's own drag.
class ZoomableView extends StatefulWidget {
  const ZoomableView({super.key, required this.child, this.maxScale = 5});

  final Widget child;
  final double maxScale;

  @override
  State<ZoomableView> createState() => _ZoomableViewState();
}

class _ZoomableViewState extends State<ZoomableView> {
  final _pointers = <int, Offset>{};
  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _size = Size.zero;
  bool _locked = false;

  // At the start of a pinch.
  double _startScale = 1;
  double _startDistance = 1;
  Offset _startFocal = Offset.zero;
  Offset _startOffset = Offset.zero;

  Offset _doubleTapAt = Offset.zero;

  @override
  void dispose() {
    _setLock(false);
    super.dispose();
  }

  void _setLock(bool on) {
    if (on == _locked) return;
    _locked = on;
    if (on) {
      ZoomLock.acquire();
    } else {
      ZoomLock.release();
    }
  }

  void _syncLock() => _setLock(_scale > 1.01 || _pointers.length >= 2);

  Offset _clamp(Offset o, double scale) => Offset(
    o.dx.clamp(_size.width * (1 - scale), 0.0),
    o.dy.clamp(_size.height * (1 - scale), 0.0),
  );

  void _beginPinch() {
    final pts = _pointers.values.toList();
    _startScale = _scale;
    _startOffset = _offset;
    _startDistance = math.max(1, (pts[0] - pts[1]).distance);
    _startFocal = (pts[0] + pts[1]) / 2;
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) _beginPinch();
    _syncLock();
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    final before = _pointers[e.pointer]!;
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length >= 2) {
      final pts = _pointers.values.toList();
      final focal = (pts[0] + pts[1]) / 2;
      final scale = (_startScale * (pts[0] - pts[1]).distance / _startDistance).clamp(
        1.0,
        widget.maxScale,
      );
      // The point of the photo that was under the fingers stays under them.
      final content = (_startFocal - _startOffset) / _startScale;
      setState(() {
        _scale = scale;
        _offset = _clamp(focal - content * scale, scale);
      });
    } else if (_scale > 1.01) {
      setState(() => _offset = _clamp(_offset + (e.localPosition - before), _scale));
    }
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length == 1) {
      // One finger stays after a pinch: carry on from here.
      _startOffset = _offset;
    }
    if (_scale < 1.05) {
      setState(() {
        _scale = 1;
        _offset = Offset.zero;
      });
    }
    _syncLock();
  }

  void _toggleZoom() {
    setState(() {
      if (_scale > 1.01) {
        _scale = 1;
        _offset = Offset.zero;
      } else {
        const scale = 2.5;
        _scale = scale;
        _offset = _clamp(_doubleTapAt - _doubleTapAt * scale, scale);
      }
    });
    _syncLock();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _size = Size(box.maxWidth, box.maxHeight);
        return Semantics(
          label: 'Photo. Pinch or double-tap to zoom',
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
              onDoubleTap: _toggleZoom,
              child: ClipRect(
                child: Transform(
                  alignment: Alignment.topLeft,
                  transform: Matrix4.identity()
                    ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
                    ..scaleByDouble(_scale, _scale, 1, 1),
                  child: SizedBox(width: box.maxWidth, height: box.maxHeight, child: widget.child),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
