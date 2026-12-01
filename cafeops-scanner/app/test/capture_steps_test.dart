import 'package:flutter_test/flutter_test.dart';

import 'package:dock_scanner/features/capture/capture_steps.dart';

void main() {
  test('every step crops to the same central square cutout (Figma, 404 x 585 view)', () {
    final first = captureSteps.first.frame;
    for (final s in captureSteps) {
      expect(s.frame, first, reason: 'step ${s.n}');
    }
    // 364 px wide square in the 404 x 585 view.
    expect(404 * (1 - first.left - first.right), closeTo(364, 1));
    expect(585 * (1 - first.top - first.bottom), closeTo(364, 1));
  });
}
