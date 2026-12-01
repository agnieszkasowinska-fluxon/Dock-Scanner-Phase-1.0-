import 'dart:math' as math;

import 'package:flutter/services.dart'
    show LengthLimitingTextInputFormatter, SystemChannels;
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/color.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../../core/util/input_formatters.dart';
import '../../core/widgets/figma_chrome.dart';
import '../../core/widgets/masked_photo.dart';
import '../../core/widgets/sheet_panel.dart';
import '../../domain/models.dart';
import 'capture_steps.dart';
import 'manual_barcode_loop.dart';

/// What the manual barcode sheet ended with.
sealed class ManualBarcodeOutcome {
  const ManualBarcodeOutcome();
}

/// The typed barcode passed the checks: [gtin] is the padded 14 digits and
/// [product] the match in CafeOps, if any.
class ManualBarcodeEntered extends ManualBarcodeOutcome {
  const ManualBarcodeEntered(this.gtin, this.product);
  final String gtin;
  final Product? product;
}

class ManualOpenCatalog extends ManualBarcodeOutcome {
  const ManualOpenCatalog();
}

/// "Enter barcode manually" with the validation loop (spec 02 §7.1).
/// Returns null on Cancel (R-C.41).
Future<ManualBarcodeOutcome?> showManualBarcodeSheet(
  BuildContext context,
  ManualBarcodeLoop loop,
) {
  return showModalBottomSheet<ManualBarcodeOutcome>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x80000000),
    builder: (context) => _ManualBarcodeSheet(loop: loop),
  );
}

class _ManualBarcodeSheet extends StatefulWidget {
  const _ManualBarcodeSheet({required this.loop});
  final ManualBarcodeLoop loop;

  @override
  State<_ManualBarcodeSheet> createState() => _ManualBarcodeSheetState();
}

class _ManualBarcodeSheetState extends State<_ManualBarcodeSheet> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  String? _error;

  @override
  void initState() {
    super.initState();
    // Typing clears the message (R-C.14).
    _input.addListener(() => setState(() => _error = null));
    _showKeyboard();
  }

  /// Opens the number keypad as soon as the sheet is up (R-C.59). `autofocus`
  /// alone is not enough on a phone browser, which only raises the keyboard
  /// for a focus request made shortly after the tap that opened the sheet.
  void _showKeyboard() {
    void focus() {
      if (!mounted) return;
      _focus.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => focus());
    Future<void>.delayed(const Duration(milliseconds: 350), focus);
  }

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  void _check() {
    final result = widget.loop.check(_input.text);
    setState(() {
      switch (result) {
        case ManualCheckError(:final message):
          _error = message;
        case ManualCheckAccepted(:final gtin, :final product):
          Navigator.pop(context, ManualBarcodeEntered(gtin, product));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: DragSheetPanel(
        onDismiss: () => Navigator.pop(context),
        color: CameraColors.bar,
        handleColor: CameraColors.handle,
        handleWidth: 50,
        handleMargin: 8,
        radius: Corners.extraLargeIncreased,
        child: KeyboardSheetBody(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              keyboard > 0 ? 12 : 12 + mq.padding.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Enter barcode manually',
                    style: CaptureType.headlineMedium.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  child: Theme(
                    data: _fieldTheme(Theme.of(context)),
                    child: TextField(
                      controller: _input,
                      focusNode: _focus,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        digitsOnlyFormatter,
                        LengthLimitingTextInputFormatter(14),
                      ],
                      style: CaptureType.bodyLarge.copyWith(
                        color: CameraColors.rowText,
                      ),
                      onSubmitted: (_) => _check(),
                      decoration: InputDecoration(
                        labelText: 'GTIN / UPC',
                        prefixIcon: const Icon(Symbols.barcode_rounded),
                        helperText: 'Enter number under the barcode',
                        errorText: _error,
                        errorMaxLines: 3,
                      ),
                    ),
                  ),
                ),
                if (widget.loop.offerCatalog)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, const ManualOpenCatalog()),
                      icon: const Icon(Symbols.search_rounded),
                      label: const Text('Find in catalog instead'),
                    ),
                  ),
                const SizedBox(height: 8),
                ManualSheetActions(
                  onCancel: () => Navigator.pop(context),
                  onNext: _check,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Figma 408:26762: the field is outlined with a 3 px primary border while
  /// focused and a primary floating label.
  ThemeData _fieldTheme(ThemeData base) {
    final form = figmaFormTheme(base);
    final decoration = form.inputDecorationTheme;
    OutlineInputBorder focused() => OutlineInputBorder(
      borderRadius: Corners.all(Corners.extraSmall),
      borderSide: const BorderSide(color: CameraColors.focusRing, width: 3),
    );
    return form.copyWith(
      inputDecorationTheme: decoration.copyWith(
        focusedBorder: focused(),
        floatingLabelStyle: designText(
          12,
          16,
          400,
          tracking: 0.1,
        ).copyWith(color: CameraColors.focusRing),
      ),
    );
  }
}

/// Figma "button panel / highlight right": a 96 px square close button and a
/// wide blue pill (by default **Next step** with an arrow), 4 px apart.
class ManualSheetActions extends StatelessWidget {
  const ManualSheetActions({
    super.key,
    required this.onCancel,
    required this.onNext,
    this.enabled = true,
    this.label = 'Next step',
    this.icon = Symbols.arrow_forward_rounded,
  });
  final String label;
  final IconData icon;
  final VoidCallback onCancel;
  final VoidCallback onNext;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Tooltip(
          message: 'Cancel',
          child: Material(
            color: CameraColors.surfaceContainerHighest,
            borderRadius: Corners.all(Corners.largeIncreased),
            child: InkWell(
              borderRadius: Corners.all(Corners.largeIncreased),
              onTap: onCancel,
              child: const SizedBox(
                width: 96,
                height: 96,
                child: Icon(
                  Symbols.close_rounded,
                  size: 32,
                  color: CameraColors.rowText,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Material(
            color: enabled ? CameraColors.primary : CameraColors.tile,
            borderRadius: Corners.all(Corners.full),
            child: InkWell(
              borderRadius: Corners.all(Corners.full),
              onTap: enabled ? onNext : null,
              child: SizedBox(
                height: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 32,
                      color: enabled ? Colors.white : CameraColors.tileLabel,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: designText(24, 32, 400).copyWith(
                        color: enabled ? Colors.white : CameraColors.tileLabel,
                      ),
                    ),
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

/// The sheet title (the close X is gone, R-C.114).
class ReviewHeadingRow extends StatelessWidget {
  const ReviewHeadingRow({
    super.key,
    required this.title,
  });
  final String title;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: [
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

/// "Find in ingredient catalog" for items without a barcode (spec 02 §7.2).
Future<CatalogEntry?> showCatalogSheet(
  BuildContext context,
  List<CatalogEntry> catalog,
) {
  return showModalBottomSheet<CatalogEntry>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _CatalogSheet(catalog: catalog),
  );
}

class _CatalogSheet extends StatefulWidget {
  const _CatalogSheet({required this.catalog});
  final List<CatalogEntry> catalog;

  @override
  State<_CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends State<_CatalogSheet> {
  final _query = TextEditingController();

  static const _icons = {
    'nutrition': Symbols.nutrition_rounded,
    'eco': Symbols.eco_rounded,
    'bakery_dining': Symbols.bakery_dining_rounded,
  };

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final results = widget.catalog
        .where(
          (c) =>
              q.isEmpty ||
              c.name.toLowerCase().contains(q) ||
              c.category.toLowerCase().contains(q),
        )
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        // Three quarters of the screen, but never more than the keyboard leaves.
        constraints: BoxConstraints(
          maxHeight: math.min(
            MediaQuery.sizeOf(context).height * 0.75,
            MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom -
                MediaQuery.paddingOf(context).top -
                24,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Text(
                'Find in ingredient catalog',
                style: context.text.headlineSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SearchBar(
                controller: _query,
                hintText: 'Search tomatoes, herbs, bakery…',
                leading: const Icon(Symbols.search_rounded),
                trailing: [
                  if (_query.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: _query.clear,
                      icon: const Icon(Symbols.close_rounded),
                    ),
                ],
                elevation: const WidgetStatePropertyAll(0),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final c in results)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.colors.secondaryContainer,
                        child: Icon(
                          _icons[c.icon] ?? Symbols.grocery_rounded,
                          color: context.colors.onSecondaryContainer,
                        ),
                      ),
                      title: Text(c.name),
                      subtitle: Text(c.category),
                      onTap: () => Navigator.pop(context, c),
                    ),
                  if (results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Nothing in the catalog matches.',
                        textAlign: TextAlign.center,
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum MatchChoice { reuse, keepScanning, back }

/// "Is the lot code correct?" (spec 02 §7.3, Figma 871:56697, 848:54353):
/// the item scanned before with the same GTIN, shown by its lot and expiry
/// photo and the lot and date it read. **Correct** reuses them and the photos
/// 2-5; **Incorrect** goes on scanning.
Future<MatchChoice> showDuplicateMatchSheet(
  BuildContext context, {
  required Item match,
}) async {
  final choice = await showModalBottomSheet<MatchChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: CameraColors.surfaceContainer,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(Corners.extraLargeIncreased),
      ),
    ),
    builder: (context) => _MatchSheet(match: match),
  );
  // Dragging down goes back to the photo (R-X.11).
  return choice ?? MatchChoice.back;
}

class _MatchSheet extends ConsumerWidget {
  const _MatchSheet({required this.match});
  final Item match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Group B has its own wording (R-C.120).
    final groupB = ref.watch(studyGroupProvider) == StudyGroup.b;
    final photoId = match.photoIds.length > 1
        ? (match.photoIds[1] ?? match.photoIds[2])
        : null;
    final photoStep = match.photoIds.length > 1 && match.photoIds[1] != null ? 1 : 2;
    final mq = MediaQuery.of(context);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: Container(
                width: 50,
                height: 4,
                decoration: BoxDecoration(
                  color: CameraColors.handle,
                  borderRadius: Corners.all(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  groupB ? 'There is a match!' : 'Is the lot code correct?',
                  style: CaptureType.headlineMedium.copyWith(
                    color: CameraColors.rowText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  groupB
                      ? 'Compare the lot code in the picture with the product you are scanning. If the Lot code is the same, you can reuse the pictures and assign the tag.'
                      : 'Matching item found. Reuse its photos if the lot code and expiration date are the same.',
                  style: CaptureType.bodyLarge.copyWith(
                    color: CameraColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                // The lot photo (step 2, or step 3 without one) cut to that
                // step's mask: a square, 24 px corners (Figma 871:56697).
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: mq.size.width),
                  child: SquareFrame(
                    child: photoId == null
                        ? const ColoredBox(color: CameraColors.tile)
                        : Consumer(
                            builder: (context, ref, _) => MaskedPhoto(
                              id: photoId,
                              insets: captureSteps[photoStep].frameFor(
                                ref.read(cameraAltLayoutProvider),
                              ),
                              cacheWidth: 900,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + mq.padding.bottom),
            decoration: const BoxDecoration(
              color: CameraColors.surfaceContainer,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(Corners.extraLargeIncreased),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MatchButton(
                    icon: Symbols.close_rounded,
                    label: 'Incorrect',
                    color: CameraColors.surfaceContainerHighest,
                    radius: const BorderRadius.horizontal(
                      left: Radius.circular(48),
                      right: Radius.circular(12),
                    ),
                    onTap: () =>
                        Navigator.pop(context, MatchChoice.keepScanning),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _MatchButton(
                    icon: Symbols.check_rounded,
                    label: 'Correct',
                    color: CameraColors.primary,
                    radius: const BorderRadius.horizontal(
                      left: Radius.circular(12),
                      right: Radius.circular(48),
                    ),
                    onTap: () => Navigator.pop(context, MatchChoice.reuse),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchButton extends StatelessWidget {
  const _MatchButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.radius,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final BorderRadius radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: SizedBox(
          height: 94,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: const Color(0xFFFAFAFA)),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: designText(
                    24,
                    32,
                    400,
                  ).copyWith(color: const Color(0xFFFAFAFA)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
