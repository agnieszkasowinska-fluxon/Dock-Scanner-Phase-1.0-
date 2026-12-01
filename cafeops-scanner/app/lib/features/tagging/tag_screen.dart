import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/snack.dart';
import '../../core/theme/color.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../../core/util/input_formatters.dart';
import '../../core/util/qr_tag.dart';
import '../../core/widgets/camera_layer.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/figma_chrome.dart';
import '../../core/widgets/sheet_panel.dart';
import '../../core/util/keyboard_primer.dart';
import '../capture/capture_sheets.dart' show ManualSheetActions, ReviewHeadingRow;
import '../../domain/models.dart';
import '../../services/camera/camera_service.dart';
import '../../services/quality/live_analysis.dart';
import '../session/session_controller.dart';

/// Tag Assignment: read the QR tag stuck on the item (spec 03 §3).
class TagScreen extends ConsumerStatefulWidget {
  const TagScreen({super.key});

  @override
  ConsumerState<TagScreen> createState() => _TagScreenState();
}

class _TagScreenState extends ConsumerState<TagScreen> {
  late final CameraService _camera = ref.read(cameraProvider);
  late final LiveAnalysis _live = LiveAnalysis(
    _camera,
    ref.read(analyzerProvider),
    ref.read(policyProvider),
  );
  StreamSubscription<DetectedCode>? _codeSub;
  final _viewKey = GlobalKey();

  FlashMode _flash = FlashMode.off;
  bool _reading = false;

  /// The tag just read: the hint says "QR-… detected", the corners turn green
  /// and pull in, and the screen flashes white (prototype "Assign QR tags", R-T.22).
  String? _found;
  int _flashN = 0;

  bool _sheetOpen = false;
  String? _lastSeen;
  DateTime? _lastSeenAt;

  @override
  void initState() {
    super.initState();
    registerCameraSnack(_viewKey);
    _camera.configure(scene: CameraScene.qrTag, codes: CodeMode.qr);
    _camera.start();
    _live.addListener(_onLive);
    _codeSub = _camera.codes.listen(_onCode);
  }

  @override
  void dispose() {
    clearCameraSnack(_viewKey);
    _live.removeListener(_onLive);
    _live.dispose();
    _codeSub?.cancel();
    _camera.setTorch(false);
    super.dispose();
  }

  void _onLive() {
    _camera.setTorch(_flash.torch(lowLight: _live.lowLight));
    if (mounted) setState(() {});
  }

  /// A tag in view is only remembered; it is read when the user takes the
  /// picture (R-T.1).
  void _onCode(DetectedCode code) {
    final tag = parseTagPayload(code.raw);
    if (tag == null) return;
    _lastSeen = tag;
    _lastSeenAt = DateTime.now();
    if (mounted) setState(() {});
  }

  /// The shutter: reads the tag that is in the frame.
  void _scanButton() {
    // Too dark: no picture until the flash is on or the light is better (R-C.118).
    if (_live.lowLight) return;
    final seen =
        _lastSeen != null &&
        _lastSeenAt != null &&
        DateTime.now().difference(_lastSeenAt!) < const Duration(milliseconds: 1500);
    if (seen) {
      _read(_lastSeen!, snap: true);
    } else {
      showAppSnack('No QR tag found. Center the tag in the frame.');
    }
  }

  Future<void> _read(String tag, {bool snap = false}) async {
    if (_reading || _sheetOpen || !mounted) return;
    setState(() {
      _reading = true;
      _found = tag;
      _flashN++;
    });
    final repo = ref.read(repositoryProvider);
    final reference = ref.read(referenceProvider);
    final session = ref.read(sessionProvider.notifier);
    // The snapshot of the tag, kept in memory (R-C.81).
    Uint8List? snapshot;
    if (snap) {
      try {
        snapshot = (await _camera.capture()).jpeg;
      } catch (_) {
        snapshot = null;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 750));
    if (!mounted) return;
    final stNow = ref.read(sessionProvider);
    // The simulated camera shows one tag. A snapshot of a tag already read for
    // another item of this delivery gets the next free number instead (R-C.82).
    // A real camera never renumbers: the number is the one on the tag, and a
    // tag scanned twice is refused below (R-C.108).
    if (snap &&
        _camera.isSimulated &&
        (stNow.draft?.many ?? false) &&
        stNow.assignedTags.contains(tag)) {
      var guard = 0;
      do {
        tag = nextTagId(tag);
      } while (guard++ < 1000 &&
          (stNow.assignedTags.contains(tag) ||
              await repo.itemByTag(tag) != null ||
              reference.historyByTag(tag) != null));
    }
    final linked = await repo.itemByTag(tag) ?? reference.historyByTag(tag);
    if (!mounted) return;
    setState(() {
      _reading = false;
      _found = null;
    });
    if (linked != null) {
      await _showInUse(tag, linked);
      return;
    }
    final st = ref.read(sessionProvider);
    final many = st.draft?.many ?? false;
    // One tag can only go on one item of this delivery (R-C.80).
    final at = st.assignedTags.indexOf(tag);
    if (at >= 0 && at != st.tagTarget) {
      showAppSnack('$tag is already scanned for this delivery. Use a different tag.');
      return;
    }
    // A tile scanned again from the list goes straight back to it; otherwise
    // the camera stays for the next tag until Done (R-C.90).
    final back = many && st.tagTarget != null;
    if (!many || back) _codeSub?.cancel();
    session.tagRead(tag, thumb: snapshot);
    if (many) {
      _lastSeen = null;
      _lastSeenAt = null;
    }
    if (back) session.showTagsAssigned();
  }

  /// Safeguard: a tag that's already linked is never moved (R-T.7, R-T.18).
  Future<void> _showInUse(String tag, Item linked) async {
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Symbols.warning_rounded, size: 40, fill: 1, color: context.status.warning),
              const SizedBox(height: 12),
              Text(
                '$tag is already in use',
                textAlign: TextAlign.center,
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'This tag is linked to ${linked.name}. Use a different tag, and set this one aside for your manager.',
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Symbols.qr_code_scanner_rounded),
                label: const Text('Use a different tag'),
              ),
            ],
          ),
        ),
      ),
    );
    _sheetOpen = false;
  }

  Future<void> _enterManually() async {
    primeNumberKeyboard(); // inside the tap, so iOS raises the keypad (R-C.107)
    _sheetOpen = true;
    final tag = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x80000000),
      builder: (_) => const _ManualTagSheet(),
    );
    _sheetOpen = false;
    if (tag != null && mounted) await _read(tag);
  }

  /// Close (X): Cancel this item? (spec 03 §6).
  Future<void> _close() async {
    final name = ref.read(sessionProvider).draft?.name ?? 'this item';
    final discard = await confirmDestructive(
      context,
      title: 'Cancel this item?',
      body: "The 5 photos of $name won't be saved. Other items in this batch stay as they are.",
      keepLabel: 'Keep scanning',
      discardLabel: 'Discard item',
    );
    if (discard) await ref.read(sessionProvider.notifier).discardItem();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(sessionProvider);
    final many = st.draft?.many ?? false;
    final tagsDone = st.assignedTags.length;
    final showPanel = many && tagsDone > 0 && st.tagTarget == null;
    final session = ref.read(sessionProvider.notifier);
    final detected =
        _lastSeenAt != null &&
        DateTime.now().difference(_lastSeenAt!) < const Duration(milliseconds: 800);
    final (pill, icon, tone) = _live.lowLight
        ? ('Too dark · turn on the camera flash', Symbols.flash_on_rounded, PillTone.warning)
        : detected
        ? ('Ready — tap to capture', Symbols.check_circle_rounded, PillTone.ready)
        : ('Center the QR tag in the frame', Symbols.sell_rounded, PillTone.neutral);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: CameraColors.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Column(
          children: [
            CaptureTopBar(title: 'Assign QR tag', onClose: _close, closeTooltip: 'Cancel'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: ClipRRect(
                  borderRadius: Corners.all(Corners.extraLargeIncreased),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CameraLayer(key: _viewKey, camera: _camera),
                      LayoutBuilder(
                        builder: (context, c) {
                          // Figma: a roughly square frame, 257 px wide on 404.
                          final side = (c.maxWidth * 0.64).clamp(160.0, 320.0);
                          final h = (side * 1.08 / c.maxHeight).clamp(0.0, 0.8);
                          final w = (side / c.maxWidth).clamp(0.0, 0.9);
                          return ViewfinderFrame(
                            insets: EdgeInsets.fromLTRB(
                              (1 - w) / 2,
                              (1 - h) / 2,
                              (1 - w) / 2,
                              (1 - h) / 2,
                            ),
                            ready: detected || _found != null,
                            warning: _live.lowLight,
                          );
                        },
                      ),
                      // The preview goes dark for a second when the picture
                      // button is pressed (R-T.22).
                      if (_flashN > 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey(_flashN),
                              tween: Tween(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 1000),
                              builder: (context, t, _) {
                                final v = t < 0.15 ? t / 0.15 : (t > 0.85 ? (1 - t) / 0.15 : 1.0);
                                return ColoredBox(color: Colors.black.withValues(alpha: 0.72 * v));
                              },
                            ),
                          ),
                        ),
                      Positioned(
                        top: 24,
                        left: 16,
                        right: 16,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            switchInCurve: Curves.easeOutBack,
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
                            ),
                            child: _found != null
                                ? CaptureReadiness(
                                    key: ValueKey('found-$_found'),
                                    text: '$_found detected',
                                    icon: Symbols.check_circle_rounded,
                                    tone: PillTone.ready,
                                  )
                                : CaptureReadiness(
                                    key: ValueKey(pill),
                                    text: pill,
                                    icon: icon,
                                    tone: tone,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                // Same action row as the capture steps (R-C.74): the shutter in the
                // middle and Add manually on the right.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The flash sits left of the shutter (Figma 845:53794).
                      SizedBox(
                        width: 122,
                        height: 80,
                        child: ActionSegment(
                          icon: _flash.icon,
                          label: switch (_flash) {
                            FlashMode.off => 'Off',
                            FlashMode.auto => 'Auto',
                            FlashMode.on => 'On',
                          },
                          tooltip: _flash.label,
                          onPressed: () => setState(() => _flash = _flash.next),
                        ),
                      ),
                      const SizedBox(width: 24),
                      MorphingShutter(
                        onPressed: _live.lowLight ? null : _scanButton,
                        busy: _reading,
                        semanticLabel: 'Capture photo',
                        size: 80,
                        // The wide capture button of the camera steps
                        // (Figma 845:53776).
                        width: 128,
                      ),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 122,
                        height: 80,
                        child: ActionSegment(
                          icon: Symbols.keyboard_rounded,
                          label: 'Add manually',
                          tooltip: 'Enter tag manually',
                          onPressed: _enterManually,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Room for the collapsed panel, which floats over the page so it can
            // grow over the camera (Figma 845:53731).
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: double.infinity,
                height: showPanel
                    ? _TagsPanel.collapsedHeight + MediaQuery.of(context).padding.bottom
                    : 0,
              ),
            ),
          ],
        ),
            if (showPanel)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _TagsPanel(
                  tags: st.assignedTags,
                  // The PO is the order's name (Figma 845:53731: "#12234 · 3 items").
                  itemName: (st.batch?.po ?? '').trim().isEmpty
                      ? (st.draft?.name ?? 'New item')
                      : '#${st.batch!.po!.trim()}',
                  onDone: session.showTagsAssigned,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The panel at the bottom with several items (Figma 845:53794, 845:53731):
/// how many tags are in and a blue **Done**. Drag it up (or tap the handle) to
/// open the list of tags and a wide **Done • N items**; drag it down to close
/// (R-C.90).
class _TagsPanel extends StatefulWidget {
  const _TagsPanel({required this.tags, required this.itemName, required this.onDone});
  final List<String> tags;
  final String itemName;
  final VoidCallback onDone;

  /// Handle, count row and paddings, without the bottom safe area.
  static const collapsedHeight = 94.0;

  @override
  State<_TagsPanel> createState() => _TagsPanelState();
}

class _TagsPanelState extends State<_TagsPanel> {
  bool _open = false;
  double _drag = 0;

  void _set(bool open) => setState(() => _open = open);

  void _update(DragUpdateDetails d) {
    _drag += d.delta.dy;
    if (_drag < -24 && !_open) {
      _drag = 0;
      _set(true);
    } else if (_drag > 24 && _open) {
      _drag = 0;
      _set(false);
    }
  }

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v < -250) _set(true);
    if (v > 250) _set(false);
    _drag = 0;
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.tags.length;
    final bottom = MediaQuery.of(context).padding.bottom;
    final words = count == 1 ? 'tag assigned' : 'tags assigned';
    final countText = Semantics(
      liveRegion: true,
      child: Row(
        children: [
          // The number bumps when a tag is added (prototype, 380 ms).
          TweenAnimationBuilder<double>(
            key: ValueKey(count),
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 380),
            builder: (context, t, child) =>
                Transform.scale(scale: 1 + 0.35 * math.sin(math.pi * t), child: child),
            child: Text(
              '$count',
              style: CaptureType.titleLarge.copyWith(color: CameraColors.rowText),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              words,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _open
                  ? CaptureType.titleLarge.copyWith(color: CameraColors.rowText)
                  : CaptureType.titleMedium.copyWith(color: CameraColors.rowText),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _update,
      onVerticalDragEnd: _end,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
        decoration: const BoxDecoration(
          color: CameraColors.surfaceContainer,
          borderRadius: BorderRadius.vertical(top: Radius.circular(Corners.extraLargeIncreased)),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: _open ? 'Close the list of tags' : 'Open the list of tags',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _set(!_open),
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.fromLTRB(0, 0, 0, 6),
                      decoration: BoxDecoration(
                        color: CameraColors.handle,
                        borderRadius: Corners.all(2),
                      ),
                    ),
                  ),
                ),
              ),
              if (!_open)
                Row(
                  children: [
                    Expanded(child: countText),
                    Semantics(
                      button: true,
                      label: 'Done',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: widget.onDone,
                        child: Container(
                          width: 122,
                          height: 56,
                          decoration: BoxDecoration(
                            color: CameraColors.primary,
                            borderRadius: Corners.all(100),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Symbols.arrow_forward_rounded,
                                size: 24,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Done',
                                style: CaptureType.titleMedium.copyWith(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                countText,
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: CameraColors.surfaceContainerHighest,
                              borderRadius: Corners.all(Corners.small),
                            ),
                            child: const Icon(
                              Symbols.deployed_code_rounded,
                              size: 24,
                              color: CameraColors.rowText,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${widget.itemName} · $count ${count == 1 ? 'item' : 'items'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CaptureType.titleSmall.copyWith(
                                color: CameraColors.rowText,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 112),
                        child: SingleChildScrollView(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in widget.tags)
                                Container(
                                  height: 32,
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  decoration: BoxDecoration(
                                    color: CameraColors.surfaceContainerHighest,
                                    borderRadius: Corners.all(Corners.small),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Symbols.qr_code_2_rounded,
                                        size: 18,
                                        color: CameraColors.rowText,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        t,
                                        style: CaptureType.titleSmall.copyWith(
                                          color: CameraColors.onSurfaceVariant,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Done, $count ${count == 1 ? 'item' : 'items'}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: widget.onDone,
                    child: Container(
                      height: 96,
                      decoration: BoxDecoration(
                        color: CameraColors.primary,
                        borderRadius: Corners.all(100),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Symbols.arrow_forward_rounded, size: 32, color: Colors.white),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              'Done • $count ${count == 1 ? 'item' : 'items'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: designText(24, 32, 400).copyWith(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Enter QR-tag manually" (Figma 469:34103, spec 03 §4): title with a close X,
/// the tag number field, and a close button next to a wide **Check**.
class _ManualTagSheet extends StatefulWidget {
  const _ManualTagSheet();

  @override
  State<_ManualTagSheet> createState() => _ManualTagSheetState();
}

class _ManualTagSheetState extends State<_ManualTagSheet> {
  final _digits = TextEditingController();
  final _focus = FocusNode();
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _digits.addListener(() => setState(() => _error = false));
    // The number keypad opens by itself, as on the other manual sheets (R-C.59).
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
    _digits.dispose();
    super.dispose();
  }

  void _assign() {
    if (_digits.text.isEmpty) {
      setState(() => _error = true);
      return;
    }
    Navigator.pop(context, tagIdFromDigits(_digits.text));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    final form = figmaFormTheme(Theme.of(context));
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
            padding: EdgeInsets.fromLTRB(20, 0, 20, keyboard > 0 ? 12 : 12 + mq.padding.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReviewHeadingRow(
                  title: 'Enter QR-tag manually',
                ),
                Theme(
                  data: form.copyWith(
                    inputDecorationTheme: form.inputDecorationTheme.copyWith(
                      focusedBorder: OutlineInputBorder(
                        borderRadius: Corners.all(Corners.extraSmall),
                        borderSide: const BorderSide(color: CameraColors.focusRing, width: 3),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 16),
                    child: TextField(
                      controller: _digits,
                      focusNode: _focus,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [digitsOnlyFormatter, LengthLimitingTextInputFormatter(12)],
                      style: CaptureType.bodyLarge.copyWith(color: CameraColors.rowText),
                      onSubmitted: (_) => _assign(),
                      decoration: InputDecoration(
                        labelText: 'Tag number',
                        prefixIcon: const Icon(Symbols.qr_code_2_rounded),
                        prefixText: qrPrefix,
                        helperText: 'Digits only · QR- is added for you',
                        errorText: _error ? 'Enter the tag number to continue' : null,
                      ),
                    ),
                  ),
                ),
                ManualSheetActions(
                  label: 'Check',
                  icon: Symbols.check_rounded,
                  onCancel: () => Navigator.pop(context),
                  onNext: _assign,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
