import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/color.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/figma_chrome.dart';
import '../../core/util/dates.dart';
import '../../core/util/input_formatters.dart';
import '../session/session_controller.dart';

/// "New receiving": the start screen of the prototype (spec 01). Type
/// date, vendor and PO, then start receiving or skip.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _vendor = TextEditingController();
  final _po = TextEditingController();
  final _vendorFocus = FocusNode();
  final _poFocus = FocusNode();

  late DateTime _date = dateOnly(ref.read(clockProvider)());
  bool _tried = false;
  bool _busy = false;
  List<String> _knownVendors = const [];

  @override
  void initState() {
    super.initState();
    _vendorFocus.addListener(() => setState(() {}));
    _vendor.addListener(() => setState(() {}));
    _po.addListener(() => setState(() {}));
    _loadVendors();
  }

  Future<void> _loadVendors() async {
    final fixtures = ref.read(referenceProvider).vendors;
    final history = await ref.read(repositoryProvider).vendorHistory();
    if (!mounted) return;
    setState(() => _knownVendors = {...fixtures, ...history}.toList());
  }

  @override
  void dispose() {
    _vendor.dispose();
    _po.dispose();
    _vendorFocus.dispose();
    _poFocus.dispose();
    super.dispose();
  }

  bool get _vendorMissing => _vendor.text.trim().isEmpty;
  bool get _poMissing => _po.text.trim().isEmpty;

  /// Suggestions: case-insensitive "contains", the exact value excluded, at
  /// most 4 (spec 01 §3.4).
  List<String> get _suggestions {
    final q = _vendor.text.trim().toLowerCase();
    return _knownVendors
        .where((v) => q.isEmpty || (v.toLowerCase().contains(q) && v.toLowerCase() != q))
        .take(4)
        .toList();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(ref.read(clockProvider)());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: earliestDeliveryDate(today),
      lastDate: today,
      currentDate: today,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Select delivery date',
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  /// An unfinished item from an earlier camera session is never dropped
  /// silently [inferred]: resume it, or discard it explicitly.
  Future<bool> _resolveUnfinishedItem() async {
    final session = ref.read(sessionProvider.notifier);
    if (!session.hasUnfinishedItem) return true;
    final draft = ref.read(sessionProvider).draft;
    final resume = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Symbols.pending_actions_rounded, color: context.colors.primary),
        title: const Text('Discard the unfinished item?', textAlign: TextAlign.center),
        content: Text(
          "${draft?.name ?? 'The item you were scanning'} isn't saved yet. "
          'Starting a new batch discards its photos.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Resume item'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (resume == null) return false;
    if (resume) {
      session.resumeOpenDraft();
      return false;
    }
    await session.discardInterrupted();
    return true;
  }

  Future<void> _start() async {
    setState(() => _tried = true);
    if (_vendorMissing || _poMissing) return;
    if (!await _resolveUnfinishedItem()) return;
    setState(() => _busy = true);
    await ref
        .read(sessionProvider.notifier)
        .startBatch(
          vendor: _vendor.text.trim(),
          po: _po.text.trim(),
          deliveryDate: _date,
          invoicePhotoIds: const [],
        );
  }

  /// Skip creates a batch without details and opens the camera (R-S.21).
  @override
  Widget build(BuildContext context) {
    final vendorFocused = _vendorFocus.hasFocus;
    final today = dateOnly(ref.read(clockProvider)());

    return PopScope(
      // The web app can't close itself, so system back does nothing here.
      canPop: false,
      child: Theme(
        data: figmaFormTheme(Theme.of(context)),
        child: Scaffold(
          backgroundColor: CameraColors.surface,
          body: Column(
            children: [
              // Figma: close X at the left, title centred, nothing on the right. The X
              // goes back to the landing page (R-S.26).
              CaptureTopBar(
                title: 'New receiving',
                onClose: _busy ? null : ref.read(sessionProvider.notifier).goToLanding,
                closeTooltip: 'Close',
              ),
              Expanded(
                child: FigmaPage(
                  padded: false,
                  color: CameraColors.setupCard,
                  bottomMargin: 4,
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(20),
                          // Fixed slots, so the vendor field keeps its place (and its text
                          // input connection) when the other sections hide on focus.
                          children: [
                            _Collapsible(
                              visible: !vendorFocused,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Add invoice details',
                                    style: designText(32, 40, 400).copyWith(color: Colors.white),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Required for invoice matching in CafeOps',
                                    style: designText(14, 20, 400).copyWith(color: Colors.white),
                                  ),
                                  const SizedBox(height: 32),
                                  const SizedBox(height: 32),
                                  _DateField(
                                    date: _date,
                                    help: deliveryDateHelp(_date, today),
                                    onTap: _pickDate,
                                  ),
                                  const SizedBox(height: 32),
                                ],
                              ),
                            ),
                            TextField(
                              controller: _vendor,
                              focusNode: _vendorFocus,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              style: CaptureType.bodyLarge.copyWith(color: CameraColors.rowText),
                              decoration: InputDecoration(
                                labelText: 'Vendor name',
                                prefixIcon: const Icon(Symbols.local_shipping_rounded),
                                errorText: _tried && _vendorMissing
                                    ? 'Enter the vendor to continue'
                                    : null,
                              ),
                            ),
                            _Collapsible(
                              visible: vendorFocused,
                              child: _VendorSuggestions(
                                suggestions: _suggestions,
                                onPick: (v) {
                                  _vendor.text = v;
                                  _vendor.selection = TextSelection.collapsed(offset: v.length);
                                  FocusScope.of(context).unfocus();
                                },
                              ),
                            ),
                            _Collapsible(
                              visible: !vendorFocused,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 32),
                                  TextField(
                                    controller: _po,
                                    focusNode: _poFocus,
                                    keyboardType: TextInputType.text, // its own 123 key (R-S.29)
                                    textCapitalization: TextCapitalization.characters,
                                    inputFormatters: poInputFormatters,
                                    style: CaptureType.bodyLarge.copyWith(
                                      color: CameraColors.rowText,
                                    ),
                                    decoration: InputDecoration(
                                      labelText: 'PO number',
                                      helperText: 'Required for invoice matching in CafeOps',
                                      prefixIcon: const Icon(Symbols.receipt_long_rounded),
                                      errorText: _tried && _poMissing
                                          ? 'Enter the PO number to continue'
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!vendorFocused)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _start,
                            style: FilledButton.styleFrom(
                              backgroundColor: CameraColors.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(96),
                              iconSize: 32,
                              textStyle: designText(24, 32, 400),
                            ),
                            icon: const Icon(Symbols.photo_camera_rounded),
                            label: const Text('Start receiving'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }
}

class _VendorSuggestions extends StatelessWidget {
  const _VendorSuggestions({required this.suggestions, required this.onPick});
  final List<String> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final curve = Motion.spatialDefault;
    // Inside the field's tap region: a tap on a suggestion must not count as
    // a tap outside the field, which would unfocus it and collapse the list
    // before the tap lands.
    return TextFieldTapRegion(
      child: AnimatedSize(
        duration: curve.duration,
        curve: curve,
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: suggestions.isEmpty
                  ? ListTile(
                      leading: const Icon(Symbols.add_business_rounded),
                      title: const Text('New vendor · it will be added to CafeOps'),
                      textColor: context.colors.onSurfaceVariant,
                    )
                  : Column(
                      children: [
                        for (final v in suggestions)
                          ListTile(
                            leading: const Icon(Symbols.history_rounded),
                            title: Text(v),
                            onTap: () => onPick(v),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.help, required this.onTap});
  final DateTime date;
  final String help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The help line hangs below the 56 px field without taking layout space, as in
    // Figma, so the 32 px gap to the next field stays 32.
    return SizedBox(
      height: 56,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: InkWell(
              onTap: onTap,
              borderRadius: Corners.all(Corners.extraSmall),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Delivery date',
                  prefixIcon: Icon(Symbols.calendar_today_rounded),
                  suffixIcon: Icon(Symbols.arrow_drop_down_rounded),
                ),
                child: Text(
                  formatDeliveryDate(date),
                  style: CaptureType.bodyLarge.copyWith(color: CameraColors.rowText),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 60,
            child: Text(
              help,
              style: designText(
                12,
                16,
                400,
                tracking: 0.1,
              ).copyWith(color: CameraColors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows or hides a section without changing the list's structure.
class _Collapsible extends StatelessWidget {
  const _Collapsible({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curve = Motion.spatialDefault;
    return AnimatedSize(
      duration: curve.duration,
      curve: curve,
      alignment: Alignment.topCenter,
      child: visible ? child : const SizedBox(width: double.infinity),
    );
  }
}
