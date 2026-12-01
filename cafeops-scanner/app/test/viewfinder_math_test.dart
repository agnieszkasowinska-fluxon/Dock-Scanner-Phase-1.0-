import 'package:dock_scanner/core/util/viewfinder_math.dart';
import 'package:dock_scanner/core/widgets/camera_widgets.dart';
import 'package:dock_scanner/features/capture/capture_steps.dart';
import 'package:dock_scanner/services/recognition/barcode_shape.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mask = EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19);

  test('a barcode in the middle of the frame is inside the cutout', () {
    expect(
      ViewfinderFrame.barcodeInside(
        barcode: BarcodeShape.fromRect(const Rect.fromLTRB(0.4, 0.4, 0.6, 0.55)),
        view: const Size(404, 585),
        frameAspect: 1,
        zoom: 1,
        insets: mask,
      ),
      isTrue,
    );
  });

  test('a barcode at the edge or partly outside is not inside', () {
    bool inside(Rect r) => ViewfinderFrame.barcodeInside(
      barcode: BarcodeShape.fromRect(r),
      view: const Size(404, 585),
      frameAspect: 1,
      zoom: 1,
      insets: mask,
    );
    expect(inside(const Rect.fromLTRB(0.4, 0.02, 0.6, 0.12)), isFalse, reason: 'above the cutout');
    expect(inside(const Rect.fromLTRB(0.0, 0.4, 0.3, 0.5)), isFalse, reason: 'left edge');
    expect(
      inside(const Rect.fromLTRB(0.3, 0.4, 0.95, 0.5)),
      isFalse,
      reason: 'wider than the cutout',
    );
  });

  test('the mask crop of a square photo is the middle strip, cut by the mask', () {
    final crop = maskCropOfPhoto(1600, 1600, mask);
    // The 404 : 585 view shows the middle 69% of a square photo.
    expect(crop.left, closeTo(0.155 + 0.69 * 0.05, 0.01));
    expect(crop.right, closeTo(0.845 - 0.69 * 0.05, 0.01));
    expect(crop.top, closeTo(0.188, 0.01));
    expect(crop.bottom, closeTo(0.81, 0.01));
  });

  test('the mask crop is a square of pixels in every layout, for any photo shape', () {
    for (final insets in [mask, altFrame, altFramePills, altFrameNoPills]) {
      for (final (w, h) in [(1600, 1600), (4000, 3000), (3000, 4000), (1920, 1080)]) {
        final crop = maskCropOfPhoto(w, h, insets);
        expect(crop.width * w, closeTo(crop.height * h, 2), reason: '$insets on $w x $h');
      }
    }
  });
}
