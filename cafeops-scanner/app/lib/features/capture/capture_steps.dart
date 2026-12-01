import '../../app/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// The 5 guided capture steps (spec 02 §4).
class CaptureStepInfo {
  const CaptureStepInfo({
    required this.n,
    required this.title,
    required this.short,
    required this.icon,
    required this.hint,
    required this.coaching,
    required this.frame,
    this.barTitle,
  });

  final int n;
  final String title;
  final String short;

  /// Title in the top bar when it is longer than [short] (Figma step 2).
  final String? barTitle;
  String get barLabel => barTitle ?? short;
  final IconData icon;

  /// Framing hint shown while aligning.
  final String hint;

  /// Step-specific coaching text (R-C.31), shown while its condition holds.
  final String coaching;

  /// Framing region as fractions (left, top, right, bottom).
  final EdgeInsets frame;

  /// The framing region in the layout in use: the alternative camera layout
  /// (R-C.84) has its own cut-out, which depends on the step because steps 1 and
  /// 2 have a row of pills under the camera and the others have none.
  EdgeInsets frameFor(bool alt) => !alt
      ? frame
      : switch (n) {
          1 => altFrame,
          2 || 4 || 5 => altFramePills,
          _ => altFrameNoPills,
        };
}

/// Figma 837:49430 and 703:40134: a 364 px square cut-out, 93.5 px from the top
/// of a 404 x 502 camera view (steps 1 and 2, with the pills under it).
const altFrame = EdgeInsets.fromLTRB(0.05, 0.1863, 0.05, 0.0886);

/// Figma 703:40134 and 703:40930 (steps 2 and 5): the cut-out 110 px from the top of
/// a 404 x 498 view, 24 px above its bottom.
const altFramePills = EdgeInsets.fromLTRB(0.05, 0.2209, 0.05, 0.0482);

/// Figma 837:49526: the same cut-out in the taller 404 x 548 view of steps 3 to 5.
const altFrameNoPills = EdgeInsets.fromLTRB(0.05, 0.1707, 0.05, 0.1651);

/// The camera layout (R-C.84): true is the alternative (the buttons over the
/// camera, Figma 631:123408), the default since R-C.86; false the original (the
/// buttons in a row under the camera). Kept while the app runs.
class CameraLayoutNotifier extends Notifier<bool> {
  /// Group B has the original layout (the Done button that appears); Group A,
  /// and the app before a group is picked, the alternative (R-S.30).
  @override
  bool build() => ref.watch(studyGroupProvider) != StudyGroup.b;
}

final cameraAltLayoutProvider = NotifierProvider<CameraLayoutNotifier, bool>(
  CameraLayoutNotifier.new,
);

const captureSteps = [
  CaptureStepInfo(
    n: 1,
    title: 'GTIN / Barcode',
    short: 'Barcode',
    icon: Symbols.barcode_rounded,
    hint: 'Center the barcode in the frame',
    coaching: 'Searching for barcode…',
    // Figma "Item scan - barcode": a 364 px square cutout in the 404 x 585 view.
    frame: EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19),
  ),
  CaptureStepInfo(
    n: 2,
    title: 'Lot & expiration',
    short: 'Lot & exp.',
    barTitle: 'Lot & expiration date',
    icon: Symbols.event_rounded,
    hint: 'Center the number in the frame',
    coaching: 'Move closer to the date stamp',
    frame: EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19),
  ),
  CaptureStepInfo(
    n: 3,
    title: 'Packaging condition',
    short: 'Packaging',
    icon: Symbols.inventory_2_rounded,
    hint: 'Center the packaging in the frame',
    coaching: 'Move back to fit the package',
    frame: EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19),
  ),
  CaptureStepInfo(
    n: 4,
    title: 'Ingredients panel',
    short: 'Ingredients',
    icon: Symbols.list_alt_rounded,
    hint: 'Center the information in the frame',
    coaching: 'Hold steady',
    frame: EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19),
  ),
  CaptureStepInfo(
    n: 5,
    title: 'Nutrition label',
    short: 'Nutrition',
    icon: Symbols.nutrition_rounded,
    hint: 'Center the information in the frame',
    coaching: 'Label edges cut off · move back',
    frame: EdgeInsets.fromLTRB(0.05, 0.188, 0.05, 0.19),
  ),
];

CaptureStepInfo stepInfo(int n) => captureSteps[n - 1];

/// How a step reported as not existing is named (R-C.123): on its thumbnail,
/// in the sheet that changes the answer and in the review.
String noneShort(int step) => switch (step) {
  1 => 'No barcode',
  2 => 'No lot code',
  4 => 'No ingredients',
  5 => 'No nutrition',
  _ => 'None',
};

/// The longer name used as a heading ("No Lot & expiration date").
String noneTitle(int step) => switch (step) {
  1 => 'No barcode',
  2 => 'No lot & expiration date',
  4 => 'No ingredients',
  5 => 'No nutrition facts',
  _ => 'None',
};

/// What the review and the sheet say about a step with no photo.
String noneText(int step) => switch (step) {
  1 => 'You chose the product from the catalog because there is no barcode.',
  2 => 'You said the package has no lot code or expiration date.',
  4 => 'You said the package has no ingredients list.',
  5 => 'You said the package has no nutrition label.',
  _ => 'You said this is not on the package.',
};

/// The question a step's photo is checked against, on the review page and, in
/// Group C, as the title of the drawer after the picture (R-C.125).
String reviewQuestion(int step) => switch (step) {
  1 => 'Is the barcode readable?',
  2 => 'Is the lot and expiration date readable?',
  3 => 'Is the whole packaging visible?',
  4 => 'Is the ingredients list readable?',
  5 => 'Is the nutrition table readable?',
  _ => 'Is the photo readable?',
};
