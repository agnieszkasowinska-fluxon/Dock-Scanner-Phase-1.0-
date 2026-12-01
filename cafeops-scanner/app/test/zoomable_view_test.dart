import 'package:dock_scanner/core/widgets/sheet_panel.dart';
import 'package:dock_scanner/core/widgets/zoomable_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _scaleOf(WidgetTester tester) => tester
    .widget<Transform>(find.descendant(of: find.byType(ZoomableView), matching: find.byType(Transform)))
    .transform
    .getMaxScaleOnAxis();

Widget _app({VoidCallback? onDismiss}) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.bottomCenter,
      child: DragSheetPanel(
        onDismiss: onDismiss ?? () {},
        child: const SizedBox(
          width: 300,
          height: 300,
          child: ZoomableView(child: ColoredBox(color: Colors.orange)),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('double-tap zooms in on the photo and again zooms out (R-X.18)', (tester) async {
    await tester.pumpWidget(_app());
    expect(_scaleOf(tester), 1);
    final c = tester.getCenter(find.byType(ZoomableView));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_scaleOf(tester), closeTo(2.5, 0.01));
    expect(ZoomLock.active, isTrue, reason: 'the sheet is held while zoomed');
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_scaleOf(tester), 1);
    expect(ZoomLock.active, isFalse);
  });

  testWidgets('pinching zooms and letting go at normal size snaps back (R-X.18)', (tester) async {
    await tester.pumpWidget(_app());
    final c = tester.getCenter(find.byType(ZoomableView));
    final a = await tester.startGesture(c - const Offset(20, 0), pointer: 1);
    final b = await tester.startGesture(c + const Offset(20, 0), pointer: 2);
    await tester.pump();
    await a.moveTo(c - const Offset(80, 0));
    await b.moveTo(c + const Offset(80, 0));
    await tester.pump();
    expect(_scaleOf(tester), greaterThan(2));
    await a.up();
    await b.up();
    await tester.pump();
    expect(_scaleOf(tester), greaterThan(2), reason: 'it stays zoomed');
    // Pinch back in: below normal size it snaps to 1.
    final a2 = await tester.startGesture(c - const Offset(80, 0), pointer: 3);
    final b2 = await tester.startGesture(c + const Offset(80, 0), pointer: 4);
    await tester.pump();
    await a2.moveTo(c - const Offset(5, 0));
    await b2.moveTo(c + const Offset(5, 0));
    await a2.up();
    await b2.up();
    await tester.pump();
    expect(_scaleOf(tester), 1);
    expect(ZoomLock.active, isFalse);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the sheet still drags down at normal size, but not while the photo is zoomed (R-X.18)', (tester) async {
    var dismissed = 0;
    await tester.pumpWidget(_app(onDismiss: () => dismissed++));
    final c = tester.getCenter(find.byType(ZoomableView));
    await tester.dragFrom(c, const Offset(0, 160));
    await tester.pump();
    expect(dismissed, 1, reason: 'a drag on the photo dismisses at normal size');

    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_scaleOf(tester), greaterThan(2));
    await tester.dragFrom(c, const Offset(0, 160));
    await tester.pump();
    expect(dismissed, 1, reason: 'zoomed: the drag moves the photo, not the sheet');
    await tester.pump(const Duration(seconds: 1));
  });
}
