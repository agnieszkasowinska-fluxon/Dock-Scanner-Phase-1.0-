import 'package:flutter/painting.dart';

/// The camera view shows each frame "cover": scaled to fill, centred, the
/// overflow cropped. These helpers move rectangles between frame, view and
/// photo coordinates.

/// Aspect (width / height) of the camera view on the reference layout (Figma
/// 404 x 585), used where the real view size is not at hand (thumbnails).
const referenceViewAspect = 404 / 585;

/// A rectangle given as fractions of the frame, in view pixels. [zoom] scales
/// the preview about its centre (the simulated camera zooms in a little).
Rect frameRectInView(Rect norm, Size view, double frameAspect, {double zoom = 1}) {
  final viewAspect = view.width / view.height;
  double w, h, dx = 0, dy = 0;
  if (frameAspect > viewAspect) {
    h = view.height;
    w = h * frameAspect;
    dx = (view.width - w) / 2;
  } else {
    w = view.width;
    h = w / frameAspect;
    dy = (view.height - h) / 2;
  }
  Offset toView(double nx, double ny) {
    final p = Offset(dx + nx * w, dy + ny * h);
    final c = Offset(view.width / 2, view.height / 2);
    return c + (p - c) * zoom;
  }

  final a = toView(norm.left, norm.top);
  final b = toView(norm.right, norm.bottom);
  return Rect.fromPoints(a, b);
}

/// The part of a photo the framing mask covers, as fractions of the photo.
/// [insets] are the mask's fractions of the camera view.
Rect maskCropOfPhoto(
  int photoWidth,
  int photoHeight,
  EdgeInsets insets, {
  double? viewAspect,
}) {
  // The mask is a square on screen, so the view's shape follows from the
  // insets: this holds in every layout (404 x 585, 502, 498 or 548 tall).
  viewAspect ??= (1 - insets.top - insets.bottom) / (1 - insets.left - insets.right);
  final photoAspect = photoWidth / photoHeight;
  // The visible part of the photo, as fractions of it.
  double vx = 0, vy = 0, vw = 1, vh = 1;
  if (photoAspect > viewAspect) {
    vw = viewAspect / photoAspect;
    vx = (1 - vw) / 2;
  } else {
    vh = photoAspect / viewAspect;
    vy = (1 - vh) / 2;
  }
  return Rect.fromLTRB(
    vx + vw * insets.left,
    vy + vh * insets.top,
    vx + vw * (1 - insets.right),
    vy + vh * (1 - insets.bottom),
  );
}

/// A point given as fractions of the frame, in view pixels (see
/// [frameRectInView]).
Offset framePointInView(Offset norm, Size view, double frameAspect, {double zoom = 1}) =>
    frameRectInView(Rect.fromLTWH(norm.dx, norm.dy, 0, 0), view, frameAspect, zoom: zoom).topLeft;
