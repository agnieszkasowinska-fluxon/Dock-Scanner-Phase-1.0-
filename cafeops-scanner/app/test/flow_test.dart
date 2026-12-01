import 'dart:typed_data';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:dock_scanner/core/widgets/masked_photo.dart';
import 'package:dock_scanner/app/snack.dart';
import 'package:dock_scanner/app/providers.dart';
import 'package:dock_scanner/core/widgets/camera_widgets.dart';
import 'package:dock_scanner/core/widgets/sheet_panel.dart';
import 'package:dock_scanner/domain/models.dart';
import 'package:dock_scanner/features/capture/capture_sheets.dart';
import 'package:dock_scanner/features/capture/capture_steps.dart';
import 'package:dock_scanner/features/review/review_screen.dart';
import 'package:dock_scanner/features/capture/manual_barcode_loop.dart';
import 'package:dock_scanner/features/session/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import 'support/test_app.dart';

/// Opens the camera in a batch without details. New receiving has no Skip any
/// more (R-S.26), so the tests start the batch directly.
Future<void> startCamera(WidgetTester tester, TestApp app) async {
  await tester.runAsync(
    () => app.session.startBatch(
      vendor: null,
      po: null,
      deliveryDate: DateTime.now(),
      invoicePhotoIds: const [],
      detailsSkipped: true,
    ),
  );
  await app.settle(tester);
}

/// Taps the blue Done button once it has grown from its dot (R-C.78).
Future<void> tapDone(WidgetTester tester, String label) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.tap(find.text(label));
}

void main() {
  testWidgets('New receiving: date, vendor and PO are required, no invoice photo (R-S.8)', (tester) async {
    final app = await TestApp.pump(tester);
    expect(find.text('New receiving'), findsOneWidget);

    await tester.tap(find.text('Start receiving'));
    await tester.pump();
    expect(find.text('Photograph the invoice'), findsNothing);
    expect(find.text('Enter the vendor to continue'), findsOneWidget);
    expect(find.text('Enter the PO number to continue'), findsOneWidget);
    expect(app.state.screen, AppScreen.setup);
  });

  testWidgets('PO number uses the standard keyboard (its own 123 key) and takes letters, digits and - (R-S.29)', (tester) async {
    await TestApp.pump(tester);
    final field = find.widgetWithText(TextField, 'PO number');
    expect(tester.widget<TextField>(field).keyboardType, TextInputType.text);
    expect(find.byTooltip('Switch to letter keyboard'), findsNothing, reason: 'no switch icon in the field');
    await tester.enterText(field, 'po-4500 x/2479');
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'PO-4500X2479',
        reason: 'letters, digits and - only, uppercased');
  });

  testWidgets('The first page asks for Group A or Group B; the landing page follows (R-S.30)', (tester) async {
    final app = await TestApp.pump(tester, groupPage: true, altLayout: null);
    expect(app.state.screen, AppScreen.group);
    expect(find.text('Choose your group'), findsOneWidget);
    expect(find.bySemanticsLabel('Group A'), findsOneWidget);
    expect(find.bySemanticsLabel('Group B'), findsOneWidget);
    expect(find.bySemanticsLabel('Group C'), findsOneWidget);
    expect(find.text('Start'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Group B'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(app.state.screen, AppScreen.landing);
    expect(app.container.read(studyGroupProvider), StudyGroup.b);
    // Group B: the original camera layout and the scrolling review.
    expect(app.container.read(cameraAltLayoutProvider), isFalse);
    expect(app.container.read(reviewScrollLayoutProvider), isTrue);
    expect(find.text('Start'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Group C: one picture per step, a drawer after each with Retake and Correct, and a summary as the review (R-S.31, R-C.124)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    app.container.read(studyGroupProvider.notifier).choose(StudyGroup.c);
    await startCamera(tester, app);
    expect(find.bySemanticsLabel('Next'), findsNothing, reason: 'no Next button: Correct moves on');
    expect(tester.getSize(find.byType(MorphingShutter)).width, 80, reason: 'the round capture button of Group B, not the wide one');

    // Step 1: after the picture a drawer shows it with Retake and Correct.
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Is the barcode readable?'), findsOneWidget, reason: 'the drawer asks the question of the step');
    expect(find.text('Image looks good!'), findsNothing);
    expect(find.text('Correct'), findsOneWidget);
    expect(find.byIcon(Symbols.replay_rounded), findsWidgets, reason: 'Retake');
    expect(app.state.draft!.photoIds[0], isNull, reason: 'not kept until Correct');
    expect(app.state.draft!.step, 1);

    // Retake: back to the camera, nothing kept.
    await tester.tap(find.byTooltip('Retake'));
    await app.settle(tester);
    expect(find.text('Is the barcode readable?'), findsNothing);
    expect(app.state.draft!.photoIds[0], isNull);

    // Take it again and Correct: on to step 2 at once.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(app.state.draft!.photoIds[0], isNotNull);
    expect(app.state.draft!.step, 2);
    expect(find.text('Is the barcode readable?'), findsNothing);

    // Steps 2 to 5 the same; after the fifth Correct the summary opens.
    for (var step = 2; step <= 5; step++) {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
      expect(find.text(reviewQuestion(step)), findsOneWidget, reason: 'drawer on step $step asks its question');
      await tester.pump(const Duration(seconds: 1)); // the drawer has slid up
      await tester.tap(find.text('Correct'));
      await app.settle(tester);
      await tester.pump(const Duration(seconds: 1)); // the buttons under the camera change
      expect(app.state.screen == AppScreen.review || app.state.draft!.step == step + 1, isTrue, reason: 'Correct moved on from step $step');
    }
    expect(app.state.screen, AppScreen.review);
    expect(app.state.draft!.photoIds.every((id) => id != null), isTrue);
    // Only the summary: no photo pages, no Back; Assign tag goes on.
    expect(find.text('All photos approved'), findsOneWidget);
    expect(find.textContaining('Tap a photo to look at it again'), findsOneWidget);
    expect(find.byTooltip('Back to the photos'), findsNothing);
    // The bottom panel of the design: ready title, the switch, no banner (R-C.129).
    expect(find.textContaining('is ready!'), findsOneWidget);
    expect(find.text('I have more items like this.'), findsOneWidget);
    expect(find.text('Are you adding many identical items?'), findsNothing);
    expect(find.text('01 / 05'), findsNothing);
    await tester.tap(find.text('Assign tag'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
  });

  testWidgets('Group C: Add in the drawer takes an extra picture for steps 2 to 5, not for the barcode (R-C.126)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    app.container.read(studyGroupProvider.notifier).choose(StudyGroup.c);
    await startCamera(tester, app);

    // The barcode drawer has one wide Correct and no Add.
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Is the barcode readable?'), findsOneWidget);
    expect(find.text('Add'), findsNothing);
    expect(find.byTooltip('Retake'), findsOneWidget, reason: 'the round Retake over the photo');
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.step, 2);

    // Step 2: Add keeps this picture and opens the camera for one more.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('Correct'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.step, 2, reason: 'still on the step');
    expect(app.state.draft!.photoIds[1], isNotNull, reason: 'the first picture is kept');
    expect(find.text('Is the lot and expiration date readable?'), findsNothing, reason: 'back on the camera');
    expect(find.byIcon(Symbols.add_a_photo_rounded), findsOneWidget, reason: 'a placeholder tile for the next picture, active');

    // The second picture: its drawer again; Correct ends the step with both.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Is the lot and expiration date readable?'), findsOneWidget);
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.step, 3);
    expect(app.state.draft!.extraPhotos[2], hasLength(1), reason: 'the extra picture of step 2');
    expect(find.byIcon(Symbols.add_a_photo_rounded), findsNothing, reason: 'no placeholder once the step is done');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Group A has the alternative camera layout and the paged review (R-S.30)', (tester) async {
    final app = await TestApp.pump(tester, groupPage: true, altLayout: null);
    await tester.tap(find.bySemanticsLabel('Group A'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(app.container.read(studyGroupProvider), StudyGroup.a);
    expect(app.container.read(cameraAltLayoutProvider), isTrue);
    expect(app.container.read(reviewScrollLayoutProvider), isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('The landing page comes first and Start new receiving opens New receiving (R-S.24)', (tester) async {
    final app = await TestApp.pump(tester, landing: true);
    expect(app.state.screen, AppScreen.landing);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('New receiving'), findsNothing);

    await tester.tap(find.text('Start'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.setup);
    expect(find.text('New receiving'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  testWidgets('Tapping a vendor suggestion fills the field (spec 01 §3.4)', (tester) async {
    final app = await TestApp.pump(tester);
    await tester.tap(find.widgetWithText(TextField, 'Vendor name'));
    await app.settle(tester);
    await tester.tap(find.text('Sysco Foods'));
    await app.settle(tester);
    expect(find.widgetWithText(TextField, 'Sysco Foods'), findsOneWidget);
  });

  testWidgets('The update notice offers Reload and stays until acted on', (tester) async {
    await TestApp.pump(tester);

    var reloaded = false;
    showAppSnack('A new version is ready', actionLabel: 'Reload', onAction: () => reloaded = true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('A new version is ready'), findsOneWidget, reason: 'stays until acted on');
    await tester.tap(find.text('Reload'));
    expect(reloaded, isTrue);
  });

  testWidgets('The landing page fades its text in when it opens (R-S.28)', (tester) async {
    await TestApp.pump(tester, landing: true);
    double opacityOf(String text) => tester
        .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pump(const Duration(milliseconds: 100));
    expect(opacityOf('Dock Scanner'), lessThan(1));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(opacityOf('Dock Scanner'), 1);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('The X on New receiving goes to the landing page (R-S.26)', (tester) async {
    final app = await TestApp.pump(tester);
    expect(find.byTooltip('Skip'), findsNothing, reason: 'there is no Skip any more');
    await tester.tap(find.byTooltip('Close'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.landing);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('Step 1: a read barcode shows the product; none opens "Scanning barcode failed"', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);

    // No barcode seen → "Scanning barcode failed" with its own GTIN field (R-C.32).
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Scanning barcode failed'), findsOneWidget);
    expect(find.text('Enter number under the barcode'), findsOneWidget);
    // No X in the drawer; a wide blue Retake while no number is typed (R-C.111).
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.text('Next step'), findsNothing);

    await tester.tap(find.text('Retake'));
    await app.settle(tester);
    expect(find.text('Scanning barcode failed'), findsNothing);

    // Typing a valid GTIN of a known product continues and keeps the photo (R-C.13).
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'GTIN / UPC'), '036000291452');
    await app.settle(tester);
    expect(find.text('Facial Tissue 3-pack'), findsNothing, reason: 'no product name on the sheet (R-C.112)');
    expect(find.text('Retake'), findsNothing, reason: 'a small retake button and Next step take over (R-C.111)');
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(app.state.draft!.step, 1, reason: 'every step waits for Done (R-C.95)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.draft!.photoIds[0], isNotNull);
    app.session.retakeItem();
    await app.settle(tester);

    // A valid UPC read by the camera → product found, no review sheet: on to step 2 (R-C.54).
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image looks good'), findsNothing);
    expect(find.text('Step 1 / 5'), findsOneWidget, reason: 'every step waits for Done (R-C.95)');
    expect(find.text('Image was captured'), findsOneWidget);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(find.text('Step 2 / 5'), findsOneWidget);
    expect(app.state.draft!.name, 'Facial Tissue 3-pack');
  });

  Future<TestApp> atStep2(WidgetTester tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    // Every step waits for Done (R-C.95).
    expect(app.state.draft!.step, 1);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    return app;
  }

  testWidgets('A good photo moves on without the review sheet flashing up (R-C.54)', (tester) async {
    final app = await atStep2(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    var sheetSeen = false;
    // Many short steps, so a sheet that is up for only an instant is caught.
    for (var i = 0; i < 400; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      await tester.pump(const Duration(milliseconds: 5));
      if (find.text('Image looks good!').evaluate().isNotEmpty) sheetSeen = true;
    }
    expect(app.state.draft!.photoIds[1], isNotNull, reason: 'the lot photo was accepted');
    expect(app.state.draft!.step, 2, reason: 'step 2 waits for Done (R-C.72)');
    expect(find.text('Done \u2022 1'), findsOneWidget);
    expect(sheetSeen, isFalse, reason: 'no sheet at any moment while the photo was saved');
  });

  testWidgets('Step 2 has no lot or date input: no keyboard sheet, no No lot number sheet (R-C.105)', (tester) async {
    final app = await atStep2(tester);
    expect(find.byTooltip('Enter lot and date manually'), findsNothing);
    expect(find.byTooltip('No lot number?'), findsNothing);
    expect(find.text('No lot number'), findsNothing);
    expect(find.text('Add manually'), findsNothing);
    expect(find.widgetWithText(TextField, 'Lot number'), findsNothing);
    expect(find.text('Expiration date'), findsNothing);
    expect(app.state.draft!.step, 2);
  });

  testWidgets('With the keyboard up the typed input stays in the viewport (R-X.15)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    // A tall keyboard: 1000 of 2340 physical pixels.
    tester.view.viewInsets = const FakeViewPadding(bottom: 1000);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(find.byTooltip('Enter barcode manually'));
    await app.settle(tester);
    var visibleBottom = (2340 - 1000) / 2.7;
    var field = tester.getRect(find.widgetWithText(TextField, 'GTIN / UPC'));
    expect(field.bottom, lessThanOrEqualTo(visibleBottom), reason: 'the barcode field sits above the keyboard');
    expect(field.top, greaterThanOrEqualTo(0));
    expect(find.text('Next step'), findsOneWidget, reason: 'the actions stay reachable');
    await tester.tap(find.byTooltip('Cancel'));
    await app.settle(tester);

    await tester.pump(const Duration(seconds: 1)); // let the focus timers run out
  });

  testWidgets('A captured barcode with no product is accepted without the sheet; the sheet opens from the thumbnail (R-C.43, R-C.100)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);

    // A real barcode CafeOps does not know: the photo is kept, no sheet.
    app.camera.emitCode('5012345678900', 'ean_13');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsNothing, reason: 'the sheet opens only from the thumbnail');
    expect(app.state.draft!.photoIds[0], isNotNull);
    expect(app.state.draft!.gtin, '05012345678900');
    expect(app.state.draft!.name, startsWith('Item '));
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);

    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    expect(find.byIcon(Symbols.inventory_2_rounded), findsNothing, reason: 'no product name under the GTIN (R-C.106)');
    expect(find.text('05012345678900'), findsOneWidget);
  });

  testWidgets('A photo just taken opens its sheet from the thumbnail while the step is still the current one (R-C.113)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.emitCode('5012345678900', 'ean_13');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.draft!.step, 1, reason: 'still on the barcode step');
    expect(find.text('Image looks good!'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    // Save closes it; the step is unchanged.
    await tester.tap(find.text('Save'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsNothing);
    expect(app.state.draft!.step, 1);
    expect(app.state.draft!.photoIds[0], isNotNull);
  });

  testWidgets('The number printed on the sample photo is accepted as its product', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'GTIN / UPC'), '0007874235182');
    await app.settle(tester);
    expect(find.textContaining("doesn't add up"), findsNothing);
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(app.state.draft!.step, 1, reason: 'every step waits for Done (R-C.95)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.draft!.gtin, '00078742351827');
  });

  testWidgets('A typed barcode is kept and the label photo is still required (R-C.60)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);

    // An unknown but valid number: accepted, and the item stays on step 1.
    await tester.tap(find.byTooltip('Enter barcode manually'));
    await app.settle(tester);
    expect(find.text('Next step'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'GTIN / UPC'), '5012345678900');
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(find.text('Enter barcode manually'), findsNothing);
    expect(app.state.draft!.step, 1, reason: 'the photo of the barcode is still needed');

    // A camera read of another code does not replace the typed number.
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.draft!.gtin, '05012345678900');
    expect(app.state.draft!.photoIds[0], isNotNull, reason: 'the label photo is kept');
    expect(app.state.draft!.name, startsWith('Item '), reason: 'no product: named from the batch');
  });

  testWidgets('A blurry capture needs a retake (R-C.12)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.nextBlurry = true;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image looks blurry'), findsOneWidget);
    expect(find.text('Sharpness'), findsNothing, reason: 'no check rows under the photo');
    expect(find.text('Retake'), findsWidgets);
  });

  testWidgets('The header names light before sharpness, and quality before a failed scan (R-C.61)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);

    // Dark and blurry: the message is about light.
    app.camera.nextDark = true;
    app.camera.nextBlurry = true;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image is too dark'), findsOneWidget);
    expect(find.text('Image looks blurry'), findsNothing);
    await tester.tap(find.text('Retake'));
    await app.settle(tester);

    // Blurry and no barcode: the message is about quality, not the scan.
    app.camera.nextBlurry = true;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image looks blurry'), findsOneWidget);
    expect(find.text('Scanning barcode failed'), findsNothing);
    await tester.tap(find.text('Retake'));
    await app.settle(tester);

    // A sharp, bright photo with no barcode: the scan failed.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Scanning barcode failed'), findsOneWidget);
  });

  testWidgets('Photo sheets have no close X; Retake and Next step close them (R-C.63, R-C.114)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.nextBlurry = true;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image looks blurry'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing, reason: 'no X in any bottom sheet');
    await tester.tap(find.text('Retake'));
    await app.settle(tester);
    expect(find.text('Image looks blurry'), findsNothing);
    expect(app.state.draft!.step, 1);

    // A good photo opened from its tile has no X either; Next step closes it.
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsNothing);
    expect(app.state.draft!.step, 2);
  });

  testWidgets('A too-dark capture shows an error and asks for a retake (R-C.55)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.nextDark = true;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Image is too dark'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.text('Sharpness'), findsNothing);
    expect(find.text('Brightness'), findsNothing);
    expect(app.state.draft!.step, 1, reason: 'a dark photo does not advance');
  });

  testWidgets('Step 1 shows the keyboard and help icons; both open their sheets (R-C.15, R-C.44)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);

    await tester.tap(find.byTooltip('Enter barcode manually'));
    await app.settle(tester);
    expect(find.text('Enter barcode manually'), findsWidgets);
    expect(find.text('Enter number under the barcode'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
      reason: 'the keypad opens by itself (R-C.59)',
    );
    await tester.tap(find.byTooltip('Cancel'));
    await app.settle(tester);
    expect(app.state.draft!.step, 1, reason: 'cancel leaves the item where it was (R-C.41)');

    await tester.tap(find.byTooltip('No barcode? Find in ingredient catalog'));
    await app.settle(tester);
    expect(find.text('Find in ingredient catalog'), findsOneWidget);
  });

  testWidgets('Step 2 sheet shows only the photo, with no lot and date fields (R-C.105)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 3);

    await tester.ensureVisible(find.bySemanticsLabel('Show Lot & exp. photo'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Show Lot & exp. photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    expect(find.text('Automatically filled data'), findsNothing, reason: 'step 2 has no lot and date fields (R-C.105)');
    expect(find.text('Lot number'), findsNothing);
    expect(find.text('Expiration date'), findsNothing);
    expect(find.text('Step 2 · Lot & exp.'), findsNothing, reason: 'the old heading is gone');
    expect(find.byTooltip('Retake'), findsOneWidget);

    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsNothing);
  });

  testWidgets('A finished step opens from its tile and can be retaken (R-C.45, R-C.46)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(find.text('Step 2 / 5'), findsOneWidget);

    // Step 1's tile now shows its photo; later tiles do nothing.
    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    expect(find.text('Automatically filled data'), findsOneWidget);
    expect(find.text('Facial Tissue 3-pack'), findsNothing, reason: 'no product name under the GTIN (R-C.106)');
    expect(find.text('00036000291452'), findsOneWidget);

    // Next step goes back to where the item is.
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsNothing);
    expect(find.text('Step 2 / 5'), findsOneWidget);

    // Retake repeats step 1 and, once kept, returns to step 2 with step 1's data replaced.
    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    await tester.tap(find.byTooltip('Retake'));
    await app.settle(tester);
    expect(find.text('Step 1 / 5'), findsOneWidget);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Keep photo'), findsNothing, reason: 'a good retake is kept without the sheet');
    expect(app.state.draft!.step, 2, reason: 'the item stays on the step it was on');
    expect(find.text('Step 2 / 5'), findsOneWidget);
  });

  testWidgets('The single-photo sheet has a trash that goes back to the camera (R-C.85)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.draft!.photoIds[0], isNotNull);

    await tester.tap(find.bySemanticsLabel('Show Barcode photo'));
    await app.settle(tester);
    expect(find.text('Image looks good!'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Delete Barcode photo'));
    await app.settle(tester);

    // The sheet is closed, step 1's camera is back and its thumbnail is gone.
    expect(find.text('Image looks good!'), findsNothing);
    expect(find.text('Step 1 / 5'), findsOneWidget);
    expect(app.state.draft!.photoIds[0], isNull);
    expect(find.bySemanticsLabel('Show Barcode photo'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('A review sheet slides up from the bottom edge and settles in place', (tester) async {
    const key = Key('sheet');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          bottomSheet: SlideUpSheet(child: SizedBox(key: key, height: 300, width: 200)),
        ),
      ),
    );
    final bottom = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    await tester.pump(const Duration(milliseconds: 30));
    expect(tester.getTopLeft(find.byKey(key)).dy, greaterThan(bottom - 300), reason: 'still below');
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byKey(key)).dy, closeTo(bottom, 0.5));
  });

  Future<TestApp> atTagScreen(WidgetTester tester) async {
    final app = await TestApp.pump(tester);
    await tester.runAsync(() async {
      await app.session.startBatch(
        vendor: 'Sysco Foods',
        po: '4500-2479',
        deliveryDate: DateTime(2026, 10, 23),
        invoicePhotoIds: const ['p'],
      );
      await app.session.updateDraft(app.state.draft!.copyWith(
        name: 'Facial Tissue 3-pack',
        gtin: '00036000291452',
        lot: 'L1',
        bestBy: '10/24/2026',
        step: 5,
      ));
      await app.session.goToTag();
    });
    await app.settle(tester);
    expect(find.text('Assign QR tag'), findsOneWidget);
    return app;
  }

  testWidgets('Review photos: Good on every photo opens the list, Assign tag goes on (R-C.89)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    expect(find.text('Review Photos'), findsOneWidget);
    expect(find.text('01 / 05'), findsOneWidget);
    expect(find.text('Is the barcode readable?'), findsOneWidget);
    expect(find.text('GTIN / UPC'), findsOneWidget, reason: 'step 1 shows the GTIN under the photo');
    expect(find.text('Retake'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget);
    expect(find.text('Assign tag'), findsNothing, reason: 'the list comes after every photo is approved');

    for (var i = 2; i <= 5; i++) {
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 700));
      await app.settle(tester);
      expect(find.text('0$i / 05'), findsOneWidget, reason: 'Good moves on to the next photo');
    }
    await tester.tap(find.text('Good'));
    await tester.pump(const Duration(milliseconds: 700));
    await app.settle(tester);
    expect(find.text('All photos approved'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget, reason: 'the header says Done, no check badge (R-C.96)');
    expect(find.text('Swipe back to check any photo, then assign a tag.'), findsOneWidget);
    expect(find.text('GTIN 00036000291452'), findsOneWidget);
    expect(find.text('LOT L1 · EXP Oct 24, 2026'), findsOneWidget);
    expect(find.text('Are you adding many identical items?'), findsOneWidget);
    expect(find.text('Assign tag'), findsOneWidget);

    await tester.tap(find.text('Assign tag'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    expect(app.state.draft!.many, isFalse);
  });

  testWidgets('Retaking all pictures removes every photo and goes to step 1 (R-C.51)', (tester) async {
    final app = await atTagScreen(tester);
    late List<String?> ids;
    late String extra;
    await tester.runAsync(() async {
      ids = [];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      extra = await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64);
      await app.session.updateDraft(
        app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, extraPhotos: {2: [extra]}),
      );
      app.session.goToReview();
    });
    await app.settle(tester);

    // Review photos has no button for it any more (R-C.89); the session still does.
    await tester.runAsync(() => app.session.retakeItem());
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(app.state.draft!.step, 1);
    expect(app.state.draft!.photoIds, [null, null, null, null, null]);
    expect(app.state.draft!.extraPhotos, isEmpty);
    expect(app.state.draft!.name, 'Facial Tissue 3-pack', reason: 'the data is kept');
    await tester.runAsync(() async {
      for (final id in [...ids, extra]) {
        expect(await app.repo.getPhoto(id!), isNull, reason: 'the old photos are deleted');
      }
    });
  });

  testWidgets('A real camera never renumbers: a tag scanned twice is refused and the number stays the one on the tag (R-C.108)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 700));
      await app.settle(tester);
    }
    expect(find.text('Assign tag'), findsOneWidget);

    // The checkbox turns the button into Assign tags.
    await tester.ensureVisible(find.text('Are you adding many identical items?'));
    await tester.pump();
    await tester.tap(find.text('Are you adding many identical items?'));
    await app.settle(tester);
    expect(find.text('Assign tags'), findsOneWidget);
    await tester.tap(find.text('Assign tags'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    expect(app.state.draft!.many, isTrue);
    expect(find.text('Done'), findsNothing, reason: 'the panel shows after the first tag');

    // The number saved is the number on the tag.
    app.camera.emitCode('QR-104501', 'qr_code');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await tester.pump(const Duration(milliseconds: 300));
    await app.settle(tester);
    expect(app.state.assignedTags, ['QR-104501']);
    await tester.pump(const Duration(seconds: 6));
    await app.settle(tester);

    // The same tag again: refused, not turned into QR-104502.
    app.camera.emitCode('QR-104501', 'qr_code');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await tester.pump(const Duration(milliseconds: 300));
    await app.settle(tester);
    expect(app.state.assignedTags, ['QR-104501']);
    expect(find.textContaining('QR-104501 is already scanned for this delivery'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));

    // A different tag is saved exactly as printed.
    app.camera.emitCode('QR-104777', 'qr_code');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await tester.pump(const Duration(milliseconds: 300));
    await app.settle(tester);
    expect(app.state.assignedTags, ['QR-104501', 'QR-104777']);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Many identical items: tags are scanned until Done (R-C.89, R-C.90)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 700));
      await app.settle(tester);
    }
    expect(find.text('Assign tag'), findsOneWidget);

    // The checkbox turns the button into Assign tags.
    await tester.ensureVisible(find.text('Are you adding many identical items?'));
    await tester.pump();
    await tester.tap(find.text('Are you adding many identical items?'));
    await app.settle(tester);
    expect(find.text('Assign tags'), findsOneWidget);
    await tester.tap(find.text('Assign tags'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    expect(app.state.draft!.many, isTrue);
    expect(find.text('Done'), findsNothing, reason: 'the panel shows after the first tag');

    app.camera.simulated = true; // only the simulated camera renumbers (R-C.108)
    // The same tag in front of the camera each time: every snapshot gets the
    // next free number (R-C.82). The camera stays until Done.
    for (var i = 0; i < 3; i++) {
      app.camera.emitCode('QR-104501', 'qr_code');
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await tester.pump(const Duration(milliseconds: 300));
      if (i == 0) expect(find.text('QR-104501 detected'), findsOneWidget, reason: 'the hint says the tag was detected (R-T.22)');
      await app.settle(tester);
      expect(app.state.screen, AppScreen.tag, reason: 'the camera stays for the next tag');
      await tester.pump(const Duration(seconds: 6)); // the snackbar goes
      await app.settle(tester);
    }
    expect(app.state.assignedTags, ['QR-104501', 'QR-104502', 'QR-104503']);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('tags assigned'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Tag 1 of')), findsNothing, reason: 'no strip of tiles any more');

    // Dragging the panel up opens the list of tags; dragging down closes it.
    await tester.drag(find.text('tags assigned'), const Offset(0, -120));
    await app.settle(tester);
    expect(find.text('QR-104502'), findsOneWidget);
    expect(find.text('#4500-2479 · 3 items'), findsOneWidget);
    expect(find.bySemanticsLabel('Done, 3 items'), findsOneWidget);
    await tester.drag(find.text('tags assigned'), const Offset(0, 120));
    await app.settle(tester);
    expect(find.text('QR-104502'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Done'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tagAssigned);
    expect(find.text('3 QR-tags assigned'), findsOneWidget);
    expect(find.text('QR-104501'), findsOneWidget);
    expect(find.text('QR-104503'), findsOneWidget);

    // Swiping a card left drops its tag; Undo brings it back (R-T.21).
    tester.view.physicalSize = const Size(412, 917);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.text('QR-104502'), const Offset(-500, 0));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(app.state.assignedTags, ['QR-104501', 'QR-104503']);
    expect(find.text('2 QR-tags assigned'), findsOneWidget);
    tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.state.assignedTags, ['QR-104501', 'QR-104502', 'QR-104503']);

    // Finish saves one item per tag.
    await tester.tap(find.byTooltip('Finish scanning'));
    await app.settle(tester);
    await tester.runAsync(() async {
      for (final tag in ['QR-104501', 'QR-104502', 'QR-104503']) {
        expect(await app.repo.itemByTag(tag), isNotNull, reason: '$tag has its item');
      }
    });
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Swiping back from the list shows the photos again and Good stays approved (R-C.89)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 700));
      await app.settle(tester);
    }
    expect(find.text('All photos approved'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to the photos'));
    await tester.pump(const Duration(milliseconds: 500));
    await app.settle(tester);
    expect(find.text('05 / 05'), findsOneWidget);
    expect(find.text('Is the nutrition table readable?'), findsOneWidget);
    expect(app.state.reviewApproved, hasLength(5), reason: 'the approvals are kept');
  });

  testWidgets('"Start new" in the resume prompt keeps the landing page as the first screen (R-S.24)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() => app.session.discardInterrupted());
    await app.settle(tester);
    expect(app.state.screen, AppScreen.landing);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('Tapping a photo on Review item opens it in a bottom sheet (R-C.68)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Open Barcode/GTIN photo')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    expect(find.text('Step 1 \u2022 Barcode'), findsOneWidget);
    expect(app.state.screen, AppScreen.review);
    // The picture is a square, as in Figma 871:56305, and there is no close X.
    final box = tester.getSize(find.descendant(of: find.byType(SquareFrame), matching: find.byType(AspectRatio)));
    expect(box.width, box.height);
    expect(find.byTooltip('Close'), findsNothing);
    await tester.tap(find.text('Save'));
    await app.settle(tester);
    expect(find.text('Step 1 \u2022 Barcode'), findsNothing);
  });

  testWidgets('A single photo can be retaken from Review item and the screen comes back (R-C.69)', (tester) async {
    final app = await atTagScreen(tester);
    late List<String?> before;
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      before = ids;
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('Open Barcode/GTIN photo')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    expect(find.text('Save'), findsOneWidget);

    // Save just closes the sheet.
    await tester.tap(find.text('Save'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);

    // Replay opens the camera at that step only.
    await tester.tap(find.bySemanticsLabel(RegExp('Open Barcode/GTIN photo')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    await tester.tap(find.byTooltip('Retake'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(find.text('Step 1 / 5'), findsOneWidget);

    // A good new photo is saved and the review comes back.
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture, reason: 'the user decides when the retake is done (R-C.97)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);
    expect(app.state.draft!.photoIds[0], isNot(before[0]), reason: 'the photo was replaced');
    expect(app.state.draft!.photoIds[1], before[1], reason: 'the others are kept');
    expect(app.state.draft!.step, 5, reason: 'the item stays where it was');
    expect(app.state.retakeStep, isNull);
  });

  testWidgets('Retake opens the camera; a good new photo returns to that photo, unapproved (R-C.70)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    await tester.tap(find.text('Good'));
    await tester.pump(const Duration(milliseconds: 700));
    await app.settle(tester);
    expect(app.state.reviewApproved, {0});

    // Retake the photo on page 2.
    await tester.tap(find.text('Retake'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(find.text('Step 2 / 5'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture, reason: 'the user decides when the retake is done (R-C.97)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);
    expect(app.state.reviewFocus, isNull, reason: 'the focus is used once and cleared');
    expect(find.text('02 / 05'), findsOneWidget, reason: 'back on the retaken photo');
    expect(app.state.reviewApproved, {0}, reason: 'the first approval is kept, the retaken one is not set');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Flash starts Off; when too dark the shutter is blocked and the hint says to turn on the flash (R-C.118)', (tester) async {
    final app = await TestApp.pump(tester);
    await startCamera(tester, app);
    expect(find.byIcon(Symbols.flash_off_rounded), findsWidgets, reason: 'the flash starts Off');

    for (var i = 0; i < 6; i++) {
      app.camera.emitFrame(dark: true);
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Too dark \u00b7 turn on the camera flash'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Capture photo'), warnIfMissed: false);
    await app.settle(tester);
    expect(app.state.draft!.photoIds[0], isNull, reason: 'no picture while it is too dark');
    expect(find.text('Scanning barcode failed'), findsNothing);

    // The light comes back (flash on): the shutter works again.
    for (var i = 0; i < 6; i++) {
      app.camera.emitFrame();
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('Too dark \u00b7 turn on the camera flash'), findsNothing);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.draft!.photoIds[0], isNotNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('The alternative camera layout is Group A\'s (R-C.86, R-S.30)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    await startCamera(tester, app);
    expect(find.byTooltip('Show buttons under the camera'), findsNothing, reason: 'there is no layout switch any more');
    expect(find.text('No barcode'), findsOneWidget);
    expect(find.text('Add manually'), findsOneWidget);
    expect(find.byType(FlashPill), findsOneWidget);
    expect(tester.getSize(find.byType(MorphingShutter)).width, 128, reason: 'Group A keeps the wide capture button');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('The pills fade away between steps and Nutrition has one, No nutrition (R-C.88)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    Future<void> shootAndNext() async {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
      await tester.tap(find.bySemanticsLabel('Next'));
      await app.settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await shootAndNext(); // step 1
    await shootAndNext(); // step 2
    expect(app.state.draft!.step, 3);
    expect(find.text('Add manually'), findsNothing, reason: 'the row is gone on step 3');
    expect(find.text('No lot number'), findsNothing);
    await shootAndNext(); // step 3
    expect(app.state.draft!.step, 4);
    await shootAndNext(); // step 4
    expect(find.text('Step 5 / 5'), findsOneWidget);
    expect(find.text('No nutrition'), findsOneWidget);
    expect(find.text('Add manually'), findsNothing, reason: 'one pill on the last step');

    await tester.tap(find.byTooltip('No nutrition label?'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);
    expect(app.state.draft!.photoIds[4], isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('No lot code and No ingredients end their step without a photo (R-C.115)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    Future<void> shootAndNext() async {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
      await tester.tap(find.bySemanticsLabel('Next'));
      await app.settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await shootAndNext(); // step 1
    expect(app.state.draft!.step, 2);
    expect(find.text('No lot code'), findsOneWidget);
    // A photo was taken first: it is thrown away with the flag.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.draft!.photoIds[1], isNotNull);
    await tester.tap(find.byTooltip('No lot code on the package?'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.noLot, isTrue);
    expect(app.state.draft!.photoIds[1], isNull);
    expect(app.state.draft!.lot, '');
    expect(app.state.draft!.step, 3, reason: 'on to Packaging');

    await shootAndNext(); // step 3
    expect(app.state.draft!.step, 4);
    expect(find.text('No ingredients'), findsOneWidget);
    await tester.tap(find.byTooltip('No ingredients list?'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.photoIds[3], isNull);
    expect(app.state.draft!.step, 5, reason: 'on to Nutrition');
    expect(find.text('No nutrition'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('A step reported as missing has its own thumbnail; it opens a sheet to change the answer and take a picture (R-C.123)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    await startCamera(tester, app);
    app.camera.emitCode('036000291452', 'upc_a');
    Future<void> shootAndNext() async {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
      await tester.tap(find.bySemanticsLabel('Next'));
      await app.settle(tester);
      await tester.pump(const Duration(seconds: 1));
    }

    await shootAndNext(); // step 1
    await tester.tap(find.byTooltip('No lot code on the package?'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.noneSteps, {2});
    expect(app.state.draft!.step, 3);
    // The tile of step 2 says so, in place of the step's name.
    expect(find.bySemanticsLabel('No lot code. Change the answer'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('No lot code. Change the answer'));
    await app.settle(tester);
    expect(find.text('No lot & expiration date'), findsOneWidget);
    expect(find.textContaining('If it is there after all'), findsOneWidget);

    // Keep: the sheet closes and nothing changes.
    await tester.tap(find.text('Keep'));
    await app.settle(tester);
    expect(find.text('No lot & expiration date'), findsNothing);
    expect(app.state.draft!.noneSteps, {2});

    // Take a picture: the camera opens at step 2 and the photo ends the "none".
    await tester.tap(find.bySemanticsLabel('No lot code. Change the answer'));
    await app.settle(tester);
    await tester.tap(find.text('Take a picture'));
    await app.settle(tester);
    expect(find.text('Lot & expiration date'), findsWidgets, reason: 'the camera is at step 2');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(app.state.draft!.photoIds[1], isNotNull);
    expect(app.state.draft!.noneSteps, isEmpty, reason: 'it exists after all');
    expect(app.state.draft!.noLot, isFalse);
    expect(app.state.draft!.step, 3, reason: 'back where the user was');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Review shows a step reported as missing: "No Lot & expiration date" (R-C.123)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      ids[1] = null;
      ids[3] = null;
      await app.session.updateDraft(app.state.draft!.copyWith(
        phase: DraftPhase.capture, photoIds: ids, noneSteps: {2, 4}, noLot: true, gtin: '00036000291452'));
      app.session.goToReview();
    });
    await app.settle(tester);
    // Paged review (Group A): photo 1, then the missing step 2.
    expect(find.text('01 / 05'), findsOneWidget, reason: 'the missing steps count as pages');
    await tester.tap(find.text('Good'));
    await app.settle(tester);
    expect(find.text('No lot & expiration date'), findsWidgets);
    expect(find.text('Is it right that this is missing?'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget, reason: 'Retake becomes Add');
    await tester.tap(find.text('Add'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(app.state.retakeStep, 2);
  });

  testWidgets('Group B review shows a missing step as a card with Take a picture and Correct (R-C.123)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      ids[4] = null;
      await app.session.updateDraft(app.state.draft!.copyWith(
        phase: DraftPhase.capture, photoIds: ids, noneSteps: {5}, gtin: '00036000291452'));
      app.container.read(studyGroupProvider.notifier).choose(StudyGroup.b);
      app.session.goToReview();
    });
    await app.settle(tester);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Correct'));
      await app.settle(tester);
    }
    expect(find.text('Done'), findsOneWidget, reason: 'the missing Nutrition is the last card');
    expect(find.text('No nutrition facts'), findsWidgets);
    expect(find.bySemanticsLabel('Take a picture'), findsOneWidget);
    expect(find.byTooltip('Delete No nutrition facts photo'), findsNothing, reason: 'no photo to delete');
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(find.textContaining('is ready!'), findsOneWidget, reason: 'the drawer opens as for a photo');
  });

  testWidgets('Group A camera: pills, flash, shutter and Next, with no layout switch (R-C.84, R-S.30)', (tester) async {
    final app = await TestApp.pump(tester, altLayout: true);
    await startCamera(tester, app);
    expect(find.byTooltip('Show buttons over the camera'), findsNothing);
    expect(find.byTooltip('Show buttons under the camera'), findsNothing);
    expect(find.text('No barcode'), findsOneWidget);
    expect(find.text('Add manually'), findsOneWidget);
    expect(find.byType(FlashPill), findsOneWidget);

    // The choice goes on to step 2, which has no switch; Done sits at the right
    // and Add manually is gone on step 2 (R-C.98).
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Next'));
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(find.byTooltip('Show buttons under the camera'), findsNothing);
    expect(find.byTooltip('Show buttons over the camera'), findsNothing);
    expect(find.text('No lot number'), findsNothing, reason: 'step 2 has no pills (R-C.105)');
    // Next is there but grey until a photo is taken (R-C.84).
    expect(find.bySemanticsLabel('Next'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Next')).flagsCollection.isEnabled.toBoolOrNull(), isFalse);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(tester.getSemantics(find.bySemanticsLabel('Next')).flagsCollection.isEnabled.toBoolOrNull(), isTrue);
    expect(find.text('Done \u2022 1'), findsNothing, reason: 'the alternative layout says Next');
    expect(find.text('Add manually'), findsNothing, reason: 'step 2 has no pills in this layout (R-C.105)');
    await tester.tap(find.bySemanticsLabel('Next'));
    await app.settle(tester);
    expect(app.state.draft!.step, 3);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('A long title ends in dots instead of running into Step N / 5', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await atStep2(tester);
    final title = tester.getRect(find.text('Lot & expiration date'));
    final step = tester.getRect(find.text('Step 2 / 5'));
    expect(title.right, lessThanOrEqualTo(step.left + 0.5), reason: 'the title stays clear of the step label');
    final paragraph = tester.renderObject<RenderParagraph>(find.text('Lot & expiration date'));
    expect(paragraph.didExceedMaxLines, isTrue, reason: 'it is cut with dots on a 360 px screen');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Packaging takes several photos too; the numbered tiles sit between dividers (R-C.95)', (tester) async {
    final app = await atStep2(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 3);

    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.draft!.step, 3, reason: 'the step waits for Done');
    expect(app.state.draft!.extraPhotos[3], hasLength(1));
    expect(find.text('Done \u2022 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Show Packaging photo'), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 3));
    await tapDone(tester, 'Done \u2022 2');
    await app.settle(tester);
    expect(app.state.draft!.step, 4);
  });

  testWidgets('Steps 2 and 4 take several photos and wait for Done (R-C.72)', (tester) async {
    final app = await atStep2(tester);
    expect(find.text('Add manually'), findsNothing, reason: 'step 2 has no manual entry (R-C.105)');
    expect(find.textContaining('Done'), findsNothing, reason: 'no photo yet');

    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Done \u2022 1'), findsOneWidget);
    expect(app.state.draft!.step, 2);

    // A second photo is added; the lot and date of the first are kept.
    final lot = app.state.draft!.lot;
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Done \u2022 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Show Lot & exp. photo'), findsNWidgets(2), reason: 'each photo is a tile of its own (R-C.95)');
    expect(app.state.draft!.extraPhotos[2], hasLength(1));
    expect(app.state.draft!.lot, lot);
    expect(app.state.draft!.step, 2);

    // A 3rd and a 4th photo repeat the tile's move (R-C.75).
    for (final n in [3, 4]) {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Done \u2022 $n'), findsOneWidget);
      expect(find.bySemanticsLabel('Show Lot & exp. photo'), findsNWidgets(n));
    }
    expect(app.state.draft!.extraPhotos[2], hasLength(3));

    await tapDone(tester, 'Done \u2022 4');
    await app.settle(tester);
    expect(app.state.draft!.step, 3);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Tapping a tile with several photos opens them all in a sheet (R-C.77)', (tester) async {
    final app = await atStep2(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Done \u2022 2'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Show Lot & exp. photo').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    expect(find.text('Images looks good'), findsOneWidget);
    expect(find.bySemanticsLabel('Delete Lot & exp. photo 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Delete Lot & exp. photo 2'), findsOneWidget);

    // Save just closes the sheet.
    await tester.tap(find.text('Save'));
    await app.settle(tester);
    expect(find.text('Images looks good'), findsNothing);
    expect(app.state.draft!.photoCount(2), 2);

    // Delete on one image removes just that photo and keeps the sheet.
    final first = app.state.draft!.photoIds[1];
    await tester.tap(find.bySemanticsLabel('Show Lot & exp. photo').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    expect(find.bySemanticsLabel('Delete Lot & exp. photo 1'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Delete Lot & exp. photo 2'));
    await app.settle(tester);
    expect(app.state.draft!.photoCount(2), 1);
    expect(app.state.draft!.photoIds[1], first, reason: 'the first photo is kept');
    expect(find.text('Images looks good'), findsOneWidget, reason: 'the sheet stays for the photo that is left');

    // Deleting the last photo closes the sheet and goes back to the camera
    // with the thumbnail cleared and no Done button.
    await tester.tap(find.bySemanticsLabel('Delete Lot & exp. photo 1'));
    await app.settle(tester);
    expect(find.text('Images looks good'), findsNothing);
    expect(app.state.draft!.photoIds[1], isNull);
    expect(app.state.draft!.extraPhotos[2] ?? const [], isEmpty);
    expect(app.state.draft!.step, 2);
    expect(find.textContaining('Done'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Lot & exp.*photo')), findsNothing, reason: 'the strip tile is clean');
    await tester.runAsync(() async {
      expect(await app.repo.getPhoto(first!), isNull, reason: 'the photo was deleted from storage');
    });

    // A new picture can be taken.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Done \u2022 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));

    // The big replay starts the step again: Done hides until a new photo is in.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 2));
    // The big replay starts the step again: Done hides until a new photo is in.
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.bySemanticsLabel('Show Lot & exp. photo').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    await tester.tap(find.byTooltip('Retake'));
    await app.settle(tester);
    expect(find.textContaining('Done'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.draft!.extraPhotos[2] ?? const [], isEmpty, reason: 'the extra photos were dropped');
    expect(find.text('Done \u2022 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Deleting every photo of a finished step goes back to its camera (R-C.77)', (tester) async {
    final app = await atStep2(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.bySemanticsLabel('Capture photo'));
      await app.settle(tester);
    }
    await tapDone(tester, 'Done \u2022 2');
    await app.settle(tester);
    expect(app.state.draft!.step, 3);
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(find.bySemanticsLabel('Show Lot & exp. photo').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Delete Lot & exp. photo 1'));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Delete Lot & exp. photo 1'));
    await app.settle(tester);

    // Step 2's camera is back, its thumbnail is gone, the item stays on step 3.
    expect(find.text('Step 2 / 5'), findsOneWidget);
    expect(app.state.draft!.step, 3);
    expect(app.state.draft!.photoIds[1], isNull);
    expect(find.bySemanticsLabel(RegExp('Lot & exp.*photo')), findsNothing);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Step 3 / 5'), findsOneWidget, reason: 'the new picture is saved and the item goes on');
    expect(app.state.draft!.photoIds[1], isNotNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('An extra photo can be retaken from Review item in place (R-C.73)', (tester) async {
    final app = await atTagScreen(tester);
    late List<String?> ids;
    late String extra;
    await tester.runAsync(() async {
      ids = [];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      extra = await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64);
      await app.session.updateDraft(
        app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, extraPhotos: {2: [extra]}),
      );
      app.session.goToReview();
    });
    await app.settle(tester);
    expect(find.text('01 / 06'), findsOneWidget, reason: 'every photo is a page of its own');
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await app.settle(tester);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await app.settle(tester);
    expect(find.text('03 / 06'), findsOneWidget);
    expect(find.text('Lot & expiration date • photo 2'), findsOneWidget);
    expect(find.byTooltip('Delete Lot & expiration date • photo 2 photo'), findsOneWidget, reason: 'an extra photo has a trash (R-C.96)');

    await tester.tap(find.text('Retake'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(find.text('Step 2 / 5'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture, reason: 'the user decides when the retake is done (R-C.97)');
    await tapDone(tester, 'Done \u2022 2');
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);
    expect(app.state.draft!.extraPhotos[2], hasLength(1));
    expect(app.state.draft!.extraPhotos[2]!.first, isNot(extra), reason: 'the extra photo was replaced');
    expect(app.state.draft!.photoIds[1], ids[1], reason: 'the first photo is kept');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Swiping a row of the list left deletes the photo, with Undo (R-C.91)', (tester) async {
    final app = await atTagScreen(tester);
    late String extra;
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      extra = await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64);
      await app.session.updateDraft(
        app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, extraPhotos: {2: [extra]}),
      );
      app.session.goToReview();
    });
    await app.settle(tester);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.text('Good'));
      await tester.pump(const Duration(milliseconds: 700));
      await app.settle(tester);
    }
    expect(find.text('LOT & Exp date 2'), findsOneWidget);

    // An extra photo goes at once; Undo brings it back.
    await tester.drag(find.text('LOT & Exp date 2'), const Offset(-500, 0));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('LOT & Exp date 2'), findsNothing);
    expect(app.state.draft!.extraPhotos, isEmpty);
    for (var k = 0; k < 3; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.state.draft!.extraPhotos[2], [extra]);

    // The only photo of a step opens that step's camera.
    await tester.pump(const Duration(seconds: 6));
    await app.settle(tester);
    await tester.drag(find.text('Packaging'), const Offset(-500, 0));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await app.settle(tester);
    expect(app.state.draft!.photoIds[2], isNull);
    expect(app.state.screen, AppScreen.capture);
    expect(find.text('Step 3 / 5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('The trash on a second photo deletes it, and Good shows the green check (R-C.96)', (tester) async {
    final app = await atTagScreen(tester);
    late String extra;
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      extra = await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64);
      await app.session.updateDraft(
        app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, extraPhotos: {2: [extra]}),
      );
      app.session.goToReview();
    });
    await app.settle(tester);
    expect(find.byTooltip(RegExp('^Delete')), findsNothing, reason: 'the first photo of a step has no trash');
    expect(find.bySemanticsLabel(RegExp('Photo approved')), findsNothing);
    await tester.tap(find.text('Good'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel(RegExp('Photo approved')), findsOneWidget, reason: 'the green check appears');
    await tester.pump(const Duration(milliseconds: 700));
    await app.settle(tester);
    await tester.tap(find.text('Good'));
    await tester.pump(const Duration(milliseconds: 700));
    await app.settle(tester);
    expect(find.text('03 / 06'), findsOneWidget);
    await tester.tap(find.byTooltip(RegExp('^Delete')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.state.draft!.extraPhotos, isEmpty);
    expect(find.text('Photo deleted'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('The X on a camera step asks "Leave review?"; Cancel stays, Leave discards the item (R-X.16)', (tester) async {
    final app = await atStep2(tester);
    await tester.tap(find.byTooltip('Exit camera'));
    await app.settle(tester);
    expect(find.text('Leave review?'), findsOneWidget);
    expect(find.text('Leaving at this step will erase your progress and delete the images.'), findsOneWidget);
    expect(app.state.screen, AppScreen.capture, reason: 'nothing happens until the user chooses');

    await tester.tap(find.text('Cancel'));
    await app.settle(tester);
    expect(find.text('Leave review?'), findsNothing);
    expect(app.state.screen, AppScreen.capture);
    expect(app.state.draft!.step, 2);

    await tester.tap(find.byTooltip('Exit camera'));
    await app.settle(tester);
    await tester.tap(find.text('Leave'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.landing);
    expect(app.state.draft, isNull, reason: 'the item and its photos are erased');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('The scrolling review: Correct approves a photo and moves on; after the last one the drawer opens (R-C.116, R-C.122)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, gtin: '00036000291452'));
      // Group B has the scrolling review (R-S.30).
      app.container.read(studyGroupProvider.notifier).choose(StudyGroup.b);
      app.session.goToReview();
    });
    await app.settle(tester);
    expect(find.text('Is the barcode correct and readable?'), findsOneWidget);
    expect(find.text('00036000291452'), findsOneWidget);
    expect(find.text('01 / 05'), findsOneWidget);
    expect(find.text('Correct'), findsOneWidget);
    expect(find.bySemanticsLabel('Retake photo'), findsOneWidget);
    expect(find.byTooltip('Delete Barcode photo'), findsOneWidget, reason: 'a trash over the photo');
    expect(find.text('Assign tag'), findsNothing, reason: 'Assign tag is in the drawer');
    expect(app.state.reviewApproved, isEmpty, reason: 'nothing is approved by just looking');

    // Correct on each photo approves it and moves to the next.
    for (var page = 1; page <= 4; page++) {
      await tester.tap(find.text('Correct'));
      await app.settle(tester);
      expect(app.state.reviewApproved.length, page);
      // The last photo shows Done where the count was (Figma 1136:87981).
      expect(find.text(page == 4 ? 'Done' : '0${page + 1} / 05'), findsOneWidget, reason: 'on to photo ${page + 1}');
    }
    expect(find.text('I have more items like this.'), findsNothing);

    // Correct on the last photo opens the drawer.
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(app.state.reviewApproved.length, 5);
    expect(find.text('Done'), findsOneWidget);
    expect(find.textContaining('is ready!'), findsOneWidget);
    expect(find.text('I have more items like this.'), findsOneWidget);
    expect(find.text('Assign tag'), findsOneWidget);

    await tester.tap(find.text('Assign tag'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
  });

  testWidgets('Group B review: the first card rises in with a fade, and nothing nudges the page afterwards (R-C.121)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids, gtin: '00036000291452'));
      app.container.read(studyGroupProvider.notifier).choose(StudyGroup.b);
      app.session.goToReview();
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    double opacityOfPages() => tester.widget<Opacity>(find.ancestor(of: find.byType(PageView), matching: find.byType(Opacity)).first).opacity;
    expect(opacityOfPages(), lessThan(1), reason: 'the card starts faded out');
    await tester.pump(const Duration(milliseconds: 900));
    expect(opacityOfPages(), 1, reason: 'and has faded in');

    double offset() => tester
        .state<ScrollableState>(find.descendant(of: find.byType(PageView), matching: find.byType(Scrollable)).first)
        .position
        .pixels;
    for (var t = 0; t < 6000; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(offset(), 0, reason: 'no scroll hint: the page stays on the first card');
  });

  testWidgets('Group C: a picture deleted in the review is retaken with the drawer, and Add stays on the same step (R-C.128)', (tester) async {
    final app = await atTagScreen(tester);
    app.container.read(studyGroupProvider.notifier).choose(StudyGroup.c);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      ids[2] = null; // the Packaging picture was deleted in the review
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, step: 5, photoIds: ids, gtin: '00036000291452'));
      app.session.goToReview();
    });
    await app.settle(tester);
    // The review is the summary; the deleted step makes the user retake it.
    app.session.retakePhoto(3);
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Packaging'), findsWidgets, reason: 'the camera is at step 3');

    // After the picture the drawer shows it, with Add and Correct.
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Is the whole packaging visible?'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));

    // The camera is still on step 3 (not on the step the item was at).
    expect(app.state.screen, AppScreen.capture);
    expect(find.text('Packaging'), findsWidgets);
    expect(find.byIcon(Symbols.add_a_photo_rounded), findsOneWidget, reason: 'the placeholder tile');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Is the whole packaging visible?'), findsOneWidget, reason: 'the drawer for the extra');
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1));

    // Back in the review with both pictures on step 3.
    expect(app.state.screen, AppScreen.review);
    expect(app.state.draft!.photoIds[2], isNotNull);
    expect(app.state.draft!.extraPhotos[3], hasLength(1));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('The X on Review Photos asks "Leave review?" too (R-X.16)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
    });
    await app.settle(tester);
    expect(find.text('Review Photos'), findsOneWidget);
    await tester.tap(find.byTooltip('Exit camera'));
    await app.settle(tester);
    expect(find.text('Leave review?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await app.settle(tester);
    expect(find.text('Review Photos'), findsOneWidget);
    expect(app.state.draft, isNotNull);

    await tester.tap(find.byTooltip('Exit camera'));
    await app.settle(tester);
    await tester.tap(find.text('Leave'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.landing);
    expect(app.state.draft, isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Closing the camera during a single retake keeps the old photo (R-C.69)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.runAsync(() async {
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.session.updateDraft(app.state.draft!.copyWith(phase: DraftPhase.capture, photoIds: ids));
      app.session.goToReview();
      app.session.retakePhoto(3);
    });
    await app.settle(tester);
    expect(find.text('Step 3 / 5'), findsOneWidget);
    await tester.tap(find.byTooltip('Exit camera'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.review);
  });

  testWidgets('Enter QR-tag manually follows the design: title, number field, close and Check (Figma 469:34103; no X since R-C.114)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.tap(find.byTooltip('Enter tag manually'));
    await app.settle(tester);
    expect(find.text('Enter QR-tag manually'), findsOneWidget);
    expect(find.text('Check'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing, reason: 'no X in the title (R-C.114)');
    expect(find.byTooltip('Cancel'), findsWidgets, reason: 'the square close button');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
      reason: 'the keypad opens by itself',
    );

    // An empty number is refused; a number assigns the tag.
    await tester.tap(find.text('Check'));
    await app.settle(tester);
    expect(find.text('Enter the tag number to continue'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '104500');
    await tester.tap(find.text('Check'));
    await app.settle(tester);
    expect(find.text('QR-104500 assigned'), findsOneWidget);
  });

  testWidgets('Tag read → Tag Assigned → back ignored → Finish saves (R-T.1, R-T.20, R-T.12)', (tester) async {
    final app = await atTagScreen(tester);
    app.camera.emitCode('QR-104500', 'qr_code');
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('QR-104500 assigned'), findsOneWidget);
    expect(find.text('saved locally'), findsNothing, reason: 'no chip on Scan completed (R-T.23)');

    // System back is ignored on Tag Assigned.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('QR-104500 assigned'), findsOneWidget);

    await tester.tap(find.byTooltip('Finish scanning'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.landing, reason: 'finishing returns to the landing page (R-S.24)');
    expect(find.text('Sysco Foods batch saved. 1 item saved to local cache.'), findsOneWidget);
    final saved = await tester.runAsync(() => app.repo.itemByTag('QR-104500'));
    expect(saved!.name, 'Facial Tissue 3-pack');
  });

  testWidgets('A QR tag in view is not read until the user takes the picture (R-T.1)', (tester) async {
    final app = await atTagScreen(tester);
    app.camera.emitCode('QR-104500', 'qr_code');
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag, reason: 'seeing the tag is not enough');
    expect(find.text('Ready — tap to capture'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tagAssigned);
    expect(find.text('QR-104500 assigned'), findsOneWidget);
  });

  testWidgets('Taking the picture with no tag in view says so (R-T.1)', (tester) async {
    final app = await atTagScreen(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    expect(find.text('No QR tag found. Center the tag in the frame.'), findsOneWidget);
  });

  testWidgets('A tag already in use only asks for a different tag (R-T.7)', (tester) async {
    final app = await atTagScreen(tester);
    app.camera.emitCode('QR-104118', 'qr_code'); // seeded CafeOps history
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('QR-104118 is already in use'), findsOneWidget);
    expect(find.text('Use a different tag'), findsOneWidget);
    expect(find.text('Re-assign tag'), findsNothing);
    expect(app.state.screen, AppScreen.tag);
  });

  testWidgets('Scan next item saves and starts step 1 with a snackbar (R-T.11)', (tester) async {
    final app = await atTagScreen(tester);
    app.camera.emitCode('104600', 'qr_code');
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.text('Scan next item'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.capture);
    expect(app.state.draft!.step, 1);
    expect(app.state.draft!.savedThisSession, 1);
    expect(find.text('Item saved with QR-104600. Scan the next item.'), findsOneWidget);
  });

  test('Manual barcode loop (spec 02 §7.1)', () {
    final loop = ManualBarcodeLoop(
      (g) => g == '00036000291452' ? const Product(gtin: '00036000291452', name: 'Tissue') : null,
    );
    expect((loop.check('') as ManualCheckError).message, ManualBarcodeLoop.msgEmpty);
    expect((loop.check('123') as ManualCheckError).message, ManualBarcodeLoop.msgLength);
    expect((loop.check('036000291453') as ManualCheckError).message, ManualBarcodeLoop.msgCheckDigit);
    expect(loop.offerCatalog, isTrue, reason: 'after 3 failed checks (R-C.40)');
    final unknown = loop.check('4006381333931') as ManualCheckAccepted;
    expect(unknown.gtin, '04006381333931');
    expect(unknown.product, isNull, reason: 'an unknown product is accepted (R-C.43)');
    expect(loop.offerCatalog, isFalse, reason: 'a success resets the count');
    final found = loop.check('036000291452') as ManualCheckAccepted;
    expect(found.product!.name, 'Tissue');
  });

  testWidgets('The match sheet asks if the lot and date are the same: Incorrect or Correct (R-C.16)', (tester) async {
    final item = Item(
      id: 'i1',
      batchId: 'b1',
      name: 'Provolone Cheese 5lb Bag',
      gtin: '00078742351827',
      lot: 'B8491',
      bestBy: '10/24/2026',
      photoIds: const [null, null, null, null, null],
      qrTag: 'QR-1',
      scannedAt: DateTime.now(),
    );
    MatchChoice? choice;
    tester.view.physicalSize = const Size(412, 917);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => choice = await showDuplicateMatchSheet(context, match: item),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Is the lot code correct?'), findsOneWidget);
    expect(find.text('B8491'), findsNothing, reason: 'no lot or date on the sheet (R-C.94)');
    expect(find.text('Assign QR tag'), findsNothing);
    await tester.tap(find.text('Incorrect'));
    await tester.pumpAndSettle();
    expect(choice, MatchChoice.keepScanning);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Correct'));
    await tester.pumpAndSettle();
    expect(choice, MatchChoice.reuse);
  });

  Future<TestApp> withScannedItem(WidgetTester tester) async {
    final app = await TestApp.pump(tester);
    await tester.runAsync(() async {
      await app.session.startBatch(
        vendor: 'Sysco Foods',
        po: '4500-2479',
        deliveryDate: DateTime(2026, 10, 23),
        invoicePhotoIds: const [],
      );
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.repo.commitItem(
        draft: app.state.draft!.copyWith(
          name: 'Facial Tissue 3-pack',
          gtin: '00036000291452',
          lot: 'L1',
          bestBy: '10/24/2026',
          photoIds: ids,
        ),
        qrTag: 'QR-100001',
        vendor: 'Sysco Foods',
      );
    });
    await app.settle(tester);
    return app;
  }

  testWidgets('The same barcode scanned before opens "There is a match" after step 1 (R-C.16)', (tester) async {
    final app = await withScannedItem(tester);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Is the lot code correct?'), findsOneWidget);

    // Close keeps scanning: on to step 2 as usual.
    await tester.tap(find.text('Incorrect'));
    await app.settle(tester);
    expect(find.text('Is the lot code correct?'), findsNothing);
    expect(app.state.draft!.step, 1, reason: 'Done moves on (R-C.95)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.screen, AppScreen.capture);
  });

  testWidgets('Group B words the match sheet "There is a match!" (R-C.120)', (tester) async {
    final app = await withScannedItem(tester);
    app.container.read(studyGroupProvider.notifier).choose(StudyGroup.b);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('There is a match!'), findsOneWidget);
    expect(find.text('Is the lot code correct?'), findsNothing);
    expect(
      find.text('Compare the lot code in the picture with the product you are scanning. If the Lot code is the same, you can reuse the pictures and assign the tag.'),
      findsOneWidget,
    );
    expect(find.text('Correct'), findsOneWidget);
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
  });

  testWidgets('A new receiving starts clean: no match for the first item (R-C.16)', (tester) async {
    final app = await withScannedItem(tester);
    // A new receiving: the earlier batch stays saved but does not count.
    await tester.runAsync(() async {
      await app.session.startBatch(
        vendor: 'Other Vendor',
        po: '999',
        deliveryDate: DateTime(2026, 11, 4),
        invoicePhotoIds: const [],
      );
    });
    await app.settle(tester);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Is the lot code correct?'), findsNothing);
    expect(app.state.draft!.step, 1, reason: 'the step waits for Done (R-C.95)');
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2, reason: 'on to step 2 as usual');
  });

  testWidgets('Correct on the match reuses the lot, date and photos 2-5 and goes to the tag (R-C.17)', (tester) async {
    final app = await withScannedItem(tester);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    final d = app.state.draft!;
    expect(d.lot, 'L1');
    expect(d.bestBy, '10/24/2026');
    expect(d.photosReused, isTrue);
    expect(d.photoIds.every((id) => id != null), isTrue);
    expect(find.text('Assign QR tag'), findsOneWidget);
  });

  testWidgets('Correct on the match goes to the tag in one step, even when the matched item has no lot or nutrition photo (R-C.110)', (tester) async {
    final app = await TestApp.pump(tester);
    await tester.runAsync(() async {
      await app.session.startBatch(vendor: 'Sysco Foods', po: '4500-2479', deliveryDate: DateTime(2026, 10, 23), invoicePhotoIds: const []);
      final ids = <String?>[];
      for (var i = 0; i < 5; i++) {
        ids.add(i == 4 ? null : await app.repo.savePhoto(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), width: 64, height: 64));
      }
      await app.repo.commitItem(
        draft: app.state.draft!.copyWith(name: 'Facial Tissue 3-pack', gtin: '00036000291452', photoIds: ids),
        qrTag: 'QR-100001',
        vendor: 'Sysco Foods',
      );
    });
    await app.settle(tester);
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    await tester.tap(find.text('Correct'));
    await app.settle(tester);
    expect(app.state.screen, AppScreen.tag);
    expect(find.text('Assign QR tag'), findsOneWidget);
    expect(tester.takeException(), isNull);
    app.camera.emitCode('QR-200001', 'qr_code');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('No Wifi: step 1 fails to read and is typed; step 2 goes on with the photo (R-C.56, R-C.105)', (tester) async {
    final app = await TestApp.pump(tester);
    app.container.read(demoProvider).noWifi = true;
    await startCamera(tester, app);

    // Step 1: even a barcode the camera sees opens "Scanning barcode failed".
    app.camera.emitCode('036000291452', 'upc_a');
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Scanning barcode failed'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'GTIN / UPC'), '036000291452');
    await app.settle(tester);
    expect(find.text('Retake'), findsNothing, reason: 'a small retake button and Next step take over (R-C.111)');
    await tester.tap(find.text('Next step'));
    await app.settle(tester);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 2);
    expect(app.state.draft!.name, 'Item 01', reason: 'no PO after Skip: Item NN');

    // Step 2: nothing is read, and that is not an error: the photo is enough (R-C.105).
    await tester.tap(find.bySemanticsLabel('Capture photo'));
    await app.settle(tester);
    expect(find.text('Scanning text failed'), findsNothing);
    expect(find.text('Image looks good!'), findsNothing);
    expect(app.state.draft!.photoIds[1], isNotNull);
    await tapDone(tester, 'Done \u2022 1');
    await app.settle(tester);
    expect(app.state.draft!.step, 3);
    expect(app.state.draft!.lot, isEmpty);
  });
}
