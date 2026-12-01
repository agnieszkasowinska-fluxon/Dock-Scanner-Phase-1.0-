import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, rootBundle;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/snack.dart';
import '../../core/theme/color.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../../core/util/gs1.dart';
import '../../core/util/input_formatters.dart';
import '../../core/util/keyboard_primer.dart';
import '../../core/widgets/camera_layer.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/figma_chrome.dart';
import '../../core/widgets/masked_photo.dart';
import '../../core/widgets/expressive_loading_indicator.dart';
import '../../core/widgets/sheet_panel.dart';
import '../../dev/demo_photo_gtin.dart';
import '../../domain/models.dart';
import '../../services/camera/camera_service.dart';
import '../../services/quality/live_analysis.dart';
import '../../services/quality/quality_analyzer.dart';
import '../../services/recognition/ocr.dart';
import '../session/session_controller.dart';
import 'capture_sheets.dart';
import 'capture_steps.dart';
import 'manual_barcode_loop.dart';

/// The Guided Camera Scanner: 5 photos per item with live guidance and a
/// quality review after each shot (spec 02).
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

enum _ReviewKind { passed, retake, tooDark, barcodeNotFound }

class _Review {
  _Review({
    required this.kind,
    required this.photo,
    required this.metrics,
    this.product,
    this.reading,
  });
  final _ReviewKind kind;
  final CapturedPhoto photo;
  final FrameMetrics metrics;
  Product? product;
  final LotDateReading? reading;

  /// Set once the photo is stored, so going back and forth doesn't store
  /// it twice.
  String? savedId;
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  late final CameraService _camera = ref.read(cameraProvider);
  late final LiveAnalysis _live = LiveAnalysis(
    _camera,
    ref.read(analyzerProvider),
    ref.read(policyProvider),
  );
  StreamSubscription<DetectedCode>? _codeSub;

  FlashMode _flash = FlashMode.off;
  bool _analyzing = false;
  bool _captured = false;
  Timer? _capturedTimer;
  _Review? _review;

  /// A finished step whose photo is open in the review sheet (tap on its
  /// tile in the photo strip).
  int? _past;

  /// The sheet of a step reported as missing, opened from its thumbnail (R-C.123).
  int? _noneSheet;

  /// A finished step being retaken from the strip; the item stays at the
  /// step it was on and returns there when the new photo is kept.
  int? _redo;

  /// With [_redo]: shoot the step again from its first photo and drop its extra
  /// photos (the big replay in the several-photos sheet, R-C.77).
  bool _redoAll = false;

  /// With [_redo]: the extra photo being shot again, or null for the first.
  int? _redoExtra;

  /// The step whose several photos are open in the "Images look good" sheet.
  int? _pastMany;

  /// A good photo is being saved and moves on by itself: the review sheet and
  /// its scrim stay hidden meanwhile.
  bool _autoAccepting = false;

  bool get _sheetUp => _review != null && !_autoAccepting;

  /// A barcode typed on the keyboard sheet (14 digits). The label photo that
  /// follows keeps it; the camera's own read does not replace it (R-C.60).
  String? _manualGtin;

  /// Last valid GTIN the camera read, and when (step 1).
  String? _lastGtin;
  DateTime? _lastGtinAt;

  // Keys keep a field, and its focus, when the review sheet switches to its
  // scrolling layout because the keyboard opened.
  final _gtinKey = GlobalKey();
  final _gtin = TextEditingController();
  final _lot = TextEditingController();
  final _bestBy = TextEditingController();

  InProgressItem get _draft => ref.read(sessionProvider).draft!;

  /// Every step takes several photos (R-C.72, R-C.95); the ones already shot in
  /// this pass, so a first photo replaces the old one and later photos are added.
  final _shot = <int>{};

  /// Group C: one picture per step, a drawer after each one (R-C.124).
  bool get _single => ref.read(studyGroupProvider) == StudyGroup.c;

  bool get _multiStep => !_single;

  /// The photo being taken is one more for a multi-photo step.
  bool get _extraShot =>
      (_redo == null || _fromReview) && _shot.contains(_step);

  int get _step => _redo ?? _draft.step;

  /// A single photo is being retaken from Review item, which the camera goes
  /// back to afterwards (R-C.69).
  bool get _fromReview => ref.read(sessionProvider).retakeStep != null;

  @override
  void initState() {
    super.initState();
    registerCameraSnack(_viewKey);
    // One photo retaken from Review item: shoot that step again (R-C.69).
    _redo = ref.read(sessionProvider).retakeStep;
    _configure();
    _camera.start();
    _live.addListener(_onLive);
    _codeSub = _camera.codes.listen(_onCode);
    _gtin.addListener(_onGtinEdited);
    _lot.addListener(() => setState(() {}));
    _bestBy.addListener(() => setState(() {}));
    if (_step == 1) ref.read(ocrProvider).warmUp();
  }

  void _configure() {
    _camera.configure(
      scene: CameraScene.forStep(_step),
      codes: _step == 1 ? CodeMode.product : CodeMode.none,
    );
    _live.reset();
    _live.detectBarcode = _step == 1;
    _lastGtin = null;
  }

  @override
  void dispose() {
    clearCameraSnack(_viewKey);
    _capturedTimer?.cancel();
    _live.removeListener(_onLive);
    _live.dispose();
    _codeSub?.cancel();
    _camera.setTorch(false);
    _gtin.dispose();
    _lot.dispose();
    _bestBy.dispose();
    super.dispose();
  }

  void _onLive() {
    _camera.setTorch(_flash.torch(lowLight: _live.lowLight));
    if (mounted && _review == null) setState(() {});
  }

  void _onCode(DetectedCode code) {
    // The camera keeps sending codes for a moment after the item has been
    // handed on (to the tag screen, say) or dropped: no draft then (R-C.110).
    if (!mounted) return;
    final step = _redo ?? ref.read(sessionProvider).draft?.step;
    if (step != 1) return;
    final gtin = normalizeScannedGtin(code.raw, format: code.format);
    if (gtin == null) return;
    _lastGtin = gtin;
    _lastGtinAt = DateTime.now();
  }

  bool get _barcodeSeen =>
      _lastGtin != null &&
      _lastGtinAt != null &&
      DateTime.now().difference(_lastGtinAt!) < const Duration(seconds: 2);

  // ---- live guidance (R-C.10, R-C.31) ----------------------------------

  ({String text, IconData icon, PillTone tone}) _guidance() {
    final info = stepInfo(_step);
    if (_live.lowLight) {
      return (
        text: 'Too dark · turn on the camera flash',
        icon: Symbols.flash_on_rounded,
        tone: PillTone.warning,
      );
    }
    if (_step == 1) {
      // Brackets follow the barcode found by shape, however it is turned. It
      // must sit inside the cutout, be big enough, well lit and in focus before
      // the camera says it is ready (R-C.57, R-C.119).
      final shape = _live.barcodeShape;
      final view = _viewSize;
      final insets = info.frameFor(ref.read(cameraAltLayoutProvider));
      final inside =
          shape != null &&
          view != null &&
          ViewfinderFrame.barcodeInside(
            barcode: shape,
            view: view,
            frameAspect: _live.frameAspect,
            zoom: _previewZoom,
            insets: insets,
          );
      var big = false;
      if (inside) {
        final c = ViewfinderFrame.barcodeCorners(
          barcode: shape,
          view: view,
          frameAspect: _live.frameAspect,
          zoom: _previewZoom,
        );
        final longest = [
          (c[1] - c[0]).distance,
          (c[2] - c[1]).distance,
        ].reduce(math.max);
        // At least 40% of the cutout's width.
        big = longest >= 0.4 * view.width * (1 - insets.left - insets.right);
      }
      if (inside && !big) {
        return (
          text: 'Move closer to the barcode',
          icon: Symbols.zoom_in_rounded,
          tone: PillTone.neutral,
        );
      }
      if (inside && !_live.barcodeLit) {
        return (
          text: 'Add light on the barcode',
          icon: Symbols.light_mode_rounded,
          tone: PillTone.warning,
        );
      }
      if (inside && !_live.barcodeSharp) {
        return (
          text: 'Hold steady · barcode is blurry',
          icon: Symbols.filter_center_focus_rounded,
          tone: PillTone.warning,
        );
      }
      return inside
          ? (
              text: 'Ready — tap to capture',
              icon: Symbols.check_circle_rounded,
              tone: PillTone.ready,
            )
          : (text: info.hint, icon: Symbols.switch_camera_rounded, tone: PillTone.neutral);
    }
    final coaching = switch (_step) {
      1 => !_barcodeSeen,
      2 => _live.metrics != null && !_live.hasText,
      3 => _live.cutOff,
      4 => _live.metrics != null && !_live.steady,
      _ => _live.cutOff,
    };
    if (coaching && _live.metrics != null) {
      return (text: info.coaching, icon: Symbols.info_rounded, tone: PillTone.neutral);
    }
    // Steps 2 to 5 have no "Ready" state: the hint stays (R-C.102).
    return (text: info.hint, icon: Symbols.info_rounded, tone: PillTone.neutral);
  }

  // ---- capture and review ---------------------------------------------

  Future<void> _shutter() async {
    // Too dark: no picture until the flash is on or the light is better (R-C.118).
    if (_analyzing || _review != null || _live.lowLight) return;
    setState(() => _analyzing = true);
    final started = DateTime.now();
    final analyzer = ref.read(analyzerProvider);
    final policy = ref.read(policyProvider);
    final reference = ref.read(referenceProvider);
    final ocr = ref.read(ocrProvider);
    final photo = await _camera.capture();
    if (!mounted) return;
    final m = analyzer.analyze(photo.frame);
    final sharp = policy.isSharp(m);

    _Review review;
    if (policy.isLowLight(m)) {
      review = _Review(kind: _ReviewKind.tooDark, photo: photo, metrics: m);
    } else if (!sharp) {
      review = _Review(kind: _ReviewKind.retake, photo: photo, metrics: m);
    } else if (_extraShot) {
      // One more photo of the step: the data was read from the first (R-C.72).
      review = _Review(kind: _ReviewKind.passed, photo: photo, metrics: m);
      if (_step == 2) {
        _lot.text = _draft.lot ?? '';
        _bestBy.text = _draft.bestBy ?? '';
      }
    } else if (_step == 1 && _manualGtin != null) {
      // The number was typed; the photo is only the evidence of the label.
      review = _Review(
        kind: _ReviewKind.passed,
        photo: photo,
        metrics: m,
        product: reference.productByGtin(_manualGtin!),
      );
      _gtin.text = _manualGtin!;
    } else if (_step == 1) {
      final gtin = !_offline && _barcodeSeen ? _lastGtin : null;
      if (gtin == null) {
        _gtin.text = '';
        review = _Review(kind: _ReviewKind.barcodeNotFound, photo: photo, metrics: m);
      } else {
        review = _Review(
          kind: _ReviewKind.passed,
          photo: photo,
          metrics: m,
          product: reference.productByGtin(gtin),
        );
        _gtin.text = gtin;
      }
    } else if (_step == 2) {
      final reading = _offline ? LotDateReading.empty : await ocr.readLotAndDate(photo);
      if (!mounted) return;
      // The photo is enough to go on: whatever was read is kept, and finding
      // nothing is not an error (R-C.105).
      review = _Review(kind: _ReviewKind.passed, photo: photo, metrics: m, reading: reading);
      _lot.text = reading.lot ?? '';
      _bestBy.text = reading.bestBy ?? '';
    } else {
      review = _Review(kind: _ReviewKind.passed, photo: photo, metrics: m);
    }

    final wait = const Duration(milliseconds: 650) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    if (!mounted) return;
    _review = review;
    // A good photo moves straight on (R-C.54), even with a barcode that has no
    // product; anything that needs the user opens the review sheet.
    if (review.kind == _ReviewKind.passed && _canContinue && !_single) {
      // The photo is accepted without a sheet, so the sheet must not flash up
      // while it is saved (R-C.54).
      _autoAccepting = true;
      try {
        await _next();
      } finally {
        _autoAccepting = false;
      }
      if (!mounted) return;
      setState(() => _analyzing = false);
      if (_review == null) _flashCaptured();
      return;
    }
    setState(() => _analyzing = false);
  }

  /// "Image was captured" in the readiness pill for a moment after a photo
  /// was accepted without the review sheet.
  void _flashCaptured() {
    _capturedTimer?.cancel();
    setState(() => _captured = true);
    _capturedTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _captured = false);
    });
  }

  void _retake() {
    setState(() => _review = null);
    _live.reset();
  }

  /// Editing the GTIN re-runs the manual checks (R-C.36).
  void _onGtinEdited() {
    final r = _review;
    if (r == null || _step != 1) return;
    final input = demoPhotoGtinAlias(_gtin.text);
    final ok = checkGtinInput(input) == GtinCheck.ok;
    final product = ok ? ref.read(referenceProvider).productByGtin(padGtin14(input)) : null;
    setState(() => r.product = product);
  }

  /// No connection (demo mock): nothing is recognised and there is no product
  /// database, so data is typed and the item is named from the PO (R-C.56).
  final _viewKey = GlobalKey();

  /// The simulated preview is zoomed in a little (see its preview widget).
  double get _previewZoom => _camera.isSimulated ? 1.04 : 1.0;

  Size? get _viewSize => (_viewKey.currentContext?.findRenderObject() as RenderBox?)?.size;

  bool get _offline => ref.read(demoProvider).noWifi;

  /// "#PO - 01", counting the items of this batch; "Item 01" without a PO.
  String _offlineName() {
    final n = ((ref.read(sessionProvider).draft?.savedThisSession ?? 0) + 1).toString().padLeft(
      2,
      '0',
    );
    final po = ref.read(sessionProvider).batch?.po;
    return po == null || po.isEmpty ? 'Item $n' : '#$po - $n';
  }

  static const _gtinHint = 'Enter number under the barcode';

  String? get _gtinError {
    final kind = _review?.kind;
    if ((kind != _ReviewKind.passed && kind != _ReviewKind.barcodeNotFound) || _step != 1) {
      return null;
    }
    final input = demoPhotoGtinAlias(_gtin.text);
    return switch (checkGtinInput(input)) {
      GtinCheck.empty =>
        kind == _ReviewKind.barcodeNotFound ? _gtinHint : ManualBarcodeLoop.msgEmpty,
      // While typing, the failed sheet keeps the design's one line of help.
      GtinCheck.badLength =>
        kind == _ReviewKind.barcodeNotFound ? _gtinHint : ManualBarcodeLoop.msgLength,
      GtinCheck.badCheckDigit => ManualBarcodeLoop.msgCheckDigit,
      // A number that passes the checks goes on even when CafeOps has no
      // product for it (R-C.43); the item is then named from the PO.
      GtinCheck.ok => null,
    };
  }

  bool get _canContinue {
    final r = _review;
    if (r == null) return false;
    // "Scanning barcode failed" carries its own GTIN field (Figma).
    if (r.kind == _ReviewKind.barcodeNotFound) return _step == 1 && _gtinError == null;
    if (r.kind != _ReviewKind.passed) return false;
    return switch (_step) {
      1 => _gtinError == null,
      _ => true,
    };
  }

  Future<String> _storeReviewPhoto(_Review r) async {
    if (r.savedId != null) return r.savedId!;
    final id = await ref
        .read(repositoryProvider)
        .savePhoto(r.photo.jpeg, width: r.photo.width, height: r.photo.height);
    r.savedId = id;
    // Keep the photo decoded and ready for the strip tile, so the tile never
    // goes blank while its photo loads (R-C.75).
    final stored = StoredPhoto(
      id: id,
      jpeg: r.photo.jpeg,
      width: r.photo.width,
      height: r.photo.height,
    );
    PhotoCache.put(stored);
    if (mounted) {
      try {
        await precacheImage(
          ResizeImage.resizeIfNeeded(360, null, MemoryImage(stored.jpeg)),
          context,
          onError: (_, _) {},
        );
      } catch (_) {}
    }
    return id;
  }

  Future<void> _next({bool more = false}) async {
    final r = _review!;
    final session = ref.read(sessionProvider.notifier);
    final id = await _storeReviewPhoto(r);
    final redo = _redo != null;
    final extra = _extraShot;
    // Read before the draft's step moves on below.
    final step = _step;
    // A retake from Review photos stays too, until Done (R-C.97).
    final multi = (!redo || _fromReview) && _multiStep;
    final extraIndex = _redoExtra ?? ref.read(sessionProvider).retakeExtra;
    var draft = extra
        ? _draft.withExtraPhoto(_step, id)
        : extraIndex != null
        ? _draft.withReplacedExtra(_step, extraIndex, id)
        : redo && !_redoAll
        ? _draft.withPhoto(_step, id)
        : _draft.withFreshPhoto(_step, id);

    switch (_step) {
      case 1:
        // The number and the product are read from the first photo only.
        if (!extra && extraIndex == null) {
          draft = draft.copyWith(
            gtin: padGtin14(demoPhotoGtinAlias(_gtin.text)),
            name: _offline || r.product == null ? _offlineName() : r.product!.name,
          );
        }
        _manualGtin = null;
        // The same barcode scanned before: offer its lot, date and photos (R-C.16).
        await session.updateDraft(draft);
        if (!redo && !_fromReview && !extra && await _offerDuplicate(draft)) return;
      case 2:
        if (!extra && extraIndex == null) {
          draft = draft.copyWith(
            lot: _lot.text.trim(),
            noLot: false,
            bestBy: draft.noBestBy ? '' : _bestBy.text.trim(),
          );
        }
        await session.updateDraft(draft);
      default:
        // Every step stays on the camera for more photos until Done (R-C.95).
        break;
    }
    await session.updateDraft(draft);
    if (_single) {
      if (!mounted) return;
      if (more) {
        // Add: this picture is kept and the camera opens again on the same step
        // for one more; the next picture is an extra of the step (R-C.126).
        _shot.add(step);
        // The camera stays on this step, also when it is a retake from Review
        // (a deleted picture): the redo is kept, not cleared (R-C.128).
        setState(() => _review = null);
        _configure();
        return;
      }
      // Correct moves on at once, to the next step, to the summary after
      // step 5, or back to where a retake came from (R-C.124).
      if (_fromReview || redo) {
        _finishedStep();
      } else {
        await _done();
      }
      return;
    }
    if (multi) {
      // Every step stays on the step until Done (R-C.72, R-C.95).
      _shot.add(step);
      if (_fromReview) {
        // Stay on the retaken step; Done goes back to Review photos.
        setState(() => _review = null);
        _configure();
      } else {
        _advanced();
      }
      return;
    }
    _finishedStep();
  }

  /// Done on step 2 or 4: on to the next step with the photos taken (R-C.72).
  Future<void> _done() async {
    final session = ref.read(sessionProvider.notifier);
    if (_fromReview) {
      // A retake from Review photos ends when the user says so (R-C.97).
      _finishedStep();
      return;
    }
    if (_step == 5) {
      // The last step's Done opens Review photos (R-C.89).
      session.goToReview();
      return;
    }
    await session.updateDraft(_draft.copyWith(step: _step + 1));
    if (!mounted) return;
    _advanced();
  }

  /// After a photo is saved: back to Review item when it was retaken from
  /// there, otherwise on to the next step.
  void _finishedStep() {
    if (_fromReview) {
      final session = ref.read(sessionProvider);
      // Step (0-based) times 10, plus 1 + the extra photo's index (R-C.70).
      final focus =
          (session.retakeStep! - 1) * 10 +
          (session.retakeExtra == null ? 0 : session.retakeExtra! + 1);
      ref.read(sessionProvider.notifier).goToReview(focus: focus);
    } else {
      _advanced();
    }
  }

  void _advanced() {
    setState(() {
      _review = null;
      _redo = null;
      _redoAll = false;
      _redoExtra = null;
    });
    _configure();
  }

  // ---- finished steps (photo strip) ------------------------------------

  Future<Uint8List?> _loadJpeg(String id) async {
    if (id.startsWith('asset:')) {
      return (await rootBundle.load(id.substring(6))).buffer.asUint8List();
    }
    return (await ref.read(repositoryProvider).getPhoto(id))?.jpeg;
  }

  Future<void> _openPast(int n) async {
    // A step reported as missing opens the sheet that changes the answer.
    if (_draft.noneSteps.contains(n) && _draft.photoIds[n - 1] == null) {
      if (_review == null && !_analyzing) setState(() => _noneSheet = n);
      return;
    }
    final id = _draft.photoIds[n - 1];
    if (id == null || _review != null || _analyzing) return;
    // A step with several photos opens them all (R-C.77).
    if (_draft.photoCount(n) > 1) {
      setState(() => _pastMany = n);
      return;
    }
    final jpeg = await _loadJpeg(id);
    if (jpeg == null || !mounted) return;
    setState(() {
      _past = n;
    });
  }

  void _closeMany() => setState(() => _pastMany = null);

  void _closeNone() => setState(() => _noneSheet = null);

  /// "Take a picture" on a missing step: the answer changes to "it exists" and
  /// the camera opens at that step; the photo takes the step off the missing
  /// list (R-C.123). Closing the camera leaves it missing.
  void _takePictureForNone() {
    final n = _noneSheet!;
    setState(() {
      _noneSheet = null;
      _review = null;
      _redo = n;
      _redoAll = false;
    });
    _configure();
  }

  /// The big replay in the sheet: shoot the step again from its first photo.
  void _retakeMany() {
    final n = _pastMany!;
    setState(() {
      _pastMany = null;
      _review = null;
      if (n == _draft.step) {
        // The step being shot: start it over, Done hides until a new photo is in.
        _shot.remove(n);
      } else {
        _redo = n;
        _redoAll = true;
      }
    });
    _configure();
  }

  /// The delete on one image (R-C.77): the photo is removed from the step and
  /// from storage (photos reused from another item stay with it). The next
  /// photo takes its place; when none is left the sheet closes and the camera
  /// shoots the step again, with the step's thumbnail cleared.
  Future<void> _deleteOfMany(int index, {int? step}) async {
    final n = step ?? _pastMany!;
    final draft = _draft;
    final ids = <String>[
      if (draft.photoIds[n - 1] != null) draft.photoIds[n - 1]!,
      ...?draft.extraPhotos[n],
    ];
    if (index < 0 || index >= ids.length) return;
    final removed = ids[index];
    final rest = [...ids]..removeAt(index);
    final photos = [...draft.photoIds];
    photos[n - 1] = rest.isEmpty ? null : rest.first;
    final extras = {...draft.extraPhotos};
    if (rest.length > 1) {
      extras[n] = rest.sublist(1);
    } else {
      extras.remove(n);
    }
    final session = ref.read(sessionProvider.notifier);
    await session.updateDraft(draft.copyWith(photoIds: photos, extraPhotos: extras));
    final reused = draft.photosReused && n >= 2;
    PhotoCache.remove(removed);
    if (!reused && !removed.startsWith('asset:')) {
      await ref.read(repositoryProvider).deletePhotos([removed]);
    }
    if (!mounted) return;
    if (rest.isNotEmpty) {
      setState(() {}); // the sheet shows the photos that are left
      return;
    }
    // Nothing is left: back to the camera for a new picture.
    setState(() {
      _pastMany = null;
      _past = null;
      _review = null;
      if (n == draft.step) {
        _shot.remove(n);
      } else {
        _redo = n;
        _redoAll = true;
      }
    });
    _configure();
  }

  void _closePast() => setState(() {
    _past = null;
  });

  /// Retake a finished step: same capture and checks as the first time.
  void _retakePast() {
    final n = _past!;
    setState(() {
      _past = null;
      _review = null;
      if (n == _draft.step) {
        // The step being shot: start it over, as with several photos (R-C.113).
        _shot.remove(n);
      } else {
        _redo = n;
      }
    });
    _configure();
  }

  /// Duplicate detection after step 2 (R-C.16, R-C.17): same GTIN and lot
  /// among the items already scanned on this device, so the sheet first
  /// shows when a second item matches the first. Returns true when handled.
  Future<bool> _offerDuplicate(InProgressItem draft) async {
    // Catalog items have no barcode to match on.
    final gtin = draft.gtin;
    if (gtin == null || gtin == '—') return false;
    final match = await ref.read(repositoryProvider).itemByGtin(gtin, batchId: draft.batchId);
    if (match == null || !mounted) return false;
    final choice = await showDuplicateMatchSheet(context, match: match);
    final session = ref.read(sessionProvider.notifier);
    switch (choice) {
      case MatchChoice.back:
        return true; // stay on the step-1 review
      case MatchChoice.keepScanning:
        return false;
      case MatchChoice.reuse:
        // Lot, date and photos 2-5 come from the matched item (R-C.17).
        final ids = [...draft.photoIds];
        for (var i = 1; i < 5; i++) {
          ids[i] = i < match.photoIds.length ? match.photoIds[i] : null;
        }
        // One change to the tag screen: the camera must not move to step 5
        // (and start reading) while the item is being handed over (R-C.109).
        await session.goToTag(
          base: draft.copyWith(
            lot: match.lot,
            bestBy: match.bestBy,
            noLot: match.noLot,
            noBestBy: match.noBestBy,
            photoIds: ids,
            extraPhotos: match.extraPhotos,
            noneSteps: {...draft.noneSteps, for (final n in match.noneSteps) if (n >= 2) n},
            photosReused: true,
            step: 5,
          ),
        );
        showAppSnack('Lot, date and photos 2–5 reused from the previous scan.', onCamera: true);
        return true;
    }
  }

  // ---- step-1 alternatives ---------------------------------------------

  /// From the keyboard icon on the camera: the number is typed, then the label
  /// is photographed as usual (R-C.60).
  Future<void> _enterManually() async {
    primeNumberKeyboard(); // inside the tap, so iOS raises the keypad (R-C.107)
    final loop = ManualBarcodeLoop(ref.read(referenceProvider).productByGtin);
    final outcome = await showManualBarcodeSheet(context, loop);
    if (!mounted) return;
    switch (outcome) {
      case null:
        return; // back to where it was opened (R-C.41)
      case ManualOpenCatalog():
        await _openCatalog();
      case ManualBarcodeEntered(:final gtin):
        // Kept for the label photo that follows (R-C.60).
        setState(() => _manualGtin = gtin);
        showAppSnack('Barcode saved. Now take a photo of the barcode.');
    }
  }

  /// "No lot code" (step 2), "No ingredients" (step 4) and "No nutrition" (step 5,
  /// R-C.88, R-C.115): the package has none of it, so the step ends **without a
  /// photo** (photos taken before are deleted; ones reused from another item stay
  /// with it) and the item goes on to the next step, to Review photos after
  /// the last one, or back to where a retake came from, as a photo would.
  Future<void> _flagNone(int n) async {
    final d = _draft;
    final ids = <String>[
      if (d.photoIds[n - 1] != null) d.photoIds[n - 1]!,
      ...?d.extraPhotos[n],
    ];
    final photos = [...d.photoIds]..[n - 1] = null;
    final extras = {...d.extraPhotos}..remove(n);
    final session = ref.read(sessionProvider.notifier);
    var next = d.copyWith(photoIds: photos, extraPhotos: extras, noneSteps: {...d.noneSteps, n});
    // No lot code: the lot is empty and flagged (Review shows "No lot number").
    if (n == 2) next = next.copyWith(noLot: true, lot: '', bestBy: '');
    await session.updateDraft(next);
    final reused = d.photosReused && n >= 2;
    for (final id in ids) {
      PhotoCache.remove(id);
      if (!id.startsWith('asset:') && !reused) {
        await ref.read(repositoryProvider).deletePhotos([id]);
      }
    }
    if (!mounted) return;
    _shot.remove(n);
    if (n == 2) {
      _lot.text = '';
      _bestBy.text = '';
    }
    if (_fromReview || _redo != null) {
      _finishedStep();
    } else if (n == 5) {
      session.goToReview();
    } else {
      await session.updateDraft(next.copyWith(step: n + 1));
      if (!mounted) return;
      _advanced();
    }
  }

  /// The (?) icon, and the manual sheet's "Find in catalog instead".
  Future<void> _openCatalog() async {
    final entry = await showCatalogSheet(context, ref.read(referenceProvider).catalog);
    if (entry == null || !mounted) return;
    // Catalog items keep GTIN "—" and have no step-1 photo (R-C.15, R-C.24).
    await _setProductWithoutScan(name: entry.name, gtin: '—', photoId: null);
  }

  /// Sets the item's product without a barcode read and moves on to step 2.
  /// When step 1 was being retaken, the item stays at the step it was on.
  Future<void> _setProductWithoutScan({
    required String name,
    required String gtin,
    required String? photoId,
  }) async {
    final d = _draft;
    final photos = [...d.photoIds]..[0] = photoId;
    await ref
        .read(sessionProvider.notifier)
        .updateDraft(
          d.copyWith(
            name: name,
            gtin: gtin,
            photoIds: photos,
            // No barcode: the step has no photo and is reported as missing (R-C.123).
            noneSteps: photoId == null ? {...d.noneSteps, 1} : ({...d.noneSteps}..remove(1)),
            step: _redo != null ? d.step : 2,
          ),
        );
    _finishedStep();
  }

  /// Close X / back: from a single retake the old photo stays and Review item
  /// comes back; otherwise the item is discarded after a confirmation (R-X.16).
  Future<void> _close() async {
    final session = ref.read(sessionProvider.notifier);
    if (_fromReview) {
      session.goToReview(keepApproved: true);
      return;
    }
    // Leaving the flow erases the item and its photos, so ask first (R-X.16).
    if (await confirmLeaveReview(context)) await session.discardItem();
  }

  // ---- UI --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionProvider);
    final draft = state.draft;
    if (draft == null) return const SizedBox.shrink();
    final info = stepInfo(_step);
    final g = _guidance();
    final alt = ref.watch(cameraAltLayoutProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_noneSheet != null) {
          _closeNone();
        } else if (_pastMany != null) {
          _closeMany();
        } else if (_past != null) {
          _closePast();
        } else if (_review != null) {
          _retake();
        } else {
          _close();
        }
      },
      child: Scaffold(
        backgroundColor: CameraColors.surface,
        body: Stack(
          children: [
            Column(
              children: [
                CaptureTopBar(
                  title: info.barLabel,
                  step: info.n,
                  onClose: _close,
                ),
                // Figma 608:106322: the strip sits above the camera view, 4 px below the bar.
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: _StepStrip(
                          current: _step,
                          photos: [
                            for (var n = 1; n <= 5; n++)
                              [
                                if (draft.photoIds[n - 1] != null) draft.photoIds[n - 1]!,
                                ...?draft.extraPhotos[n],
                              ],
                          ],
                          none: draft.noneSteps,
                          placeholder: _single && _shot.contains(_step),
                          currentShot: _shot.contains(_step),
                          // The photo that failed to scan shows in its tile with
                          // a red "!" (Figma 779:41635).
                          failedPhoto: _review?.kind == _ReviewKind.barcodeNotFound
                              ? StoredPhoto(
                                  id: '',
                                  jpeg: _review!.photo.jpeg,
                                  width: _review!.photo.width,
                                  height: _review!.photo.height,
                                )
                              : null,
                          onOpen: (_review == null && !_analyzing) ? _openPast : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(4, 4, 4, alt ? 4 : 0),
                      child: ClipRRect(
                        borderRadius: Corners.all(Corners.extraLargeIncreased),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CameraLayer(key: _viewKey, camera: _camera),
                            // The cut-out follows the camera view as the buttons under
                            // it come and go (R-C.88).
                            TweenAnimationBuilder<EdgeInsets>(
                              tween: EdgeInsetsTween(end: info.frameFor(alt)),
                              duration: _altMotion,
                              curve: _altCurve,
                              builder: (context, insets, _) => ViewfinderFrame(
                                insets: insets,
                                ready: g.tone == PillTone.ready,
                                warning: g.tone == PillTone.warning,
                                plain: true,
                                barcode: _step == 1 ? _live.barcodeShape : null,
                                frameAspect: _live.frameAspect,
                                zoom: _previewZoom,
                              ),
                            ),
                            Positioned(
                              top: alt ? 20 : 28,
                              left: 16,
                              right: 16,
                              child: Center(
                                child: _captured
                                    ? const CaptureReadiness(
                                        text: 'Image was captured',
                                        icon: Symbols.check_rounded,
                                        tone: PillTone.ready,
                                      )
                                    : CaptureReadiness(text: g.text, icon: g.icon, tone: g.tone),
                              ),
                            ),
                            // Figma 608:106435: the flash chip sits under the cut-out.
                            if (!alt)
                              Positioned(
                                bottom: 22,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: FlashPill(
                                    mode: _flash,
                                    onPressed: () => setState(() => _flash = _flash.next),
                                  ),
                                ),
                              ),
                            if (_live.lowLight && _review == null)
                              Positioned(
                                top: 80,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Chip(
                                    avatar: Icon(
                                      Symbols.light_mode_rounded,
                                      color: context.status.onWarningContainer,
                                    ),
                                    label: const Text('Low light'),
                                    backgroundColor: context.status.warningContainer,
                                    labelStyle: TextStyle(color: context.status.onWarningContainer),
                                    side: BorderSide.none,
                                  ),
                                ),
                              ),
                            if (_analyzing)
                              ColoredBox(
                                color: CameraColors.scrim,
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const ExpressiveLoadingIndicator(size: 64, contained: true),
                                      const SizedBox(height: 16),
                                      Text(
                                        _step == 2 ? 'Reading lot and date…' : 'Checking image…',
                                        style: context.text.titleMedium?.copyWith(
                                          color: CameraColors.onCamera,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (alt)
                  SafeArea(
                    top: false,
                    child: _AltControls(
                      step: _step,
                      flash: _flash,
                      onFlash: () => setState(() => _flash = _flash.next),
                      analyzing: _analyzing,
                      onShutter: _review == null && _past == null && _pastMany == null && _noneSheet == null && !_live.lowLight
                          ? _shutter
                          : null,
                      showNext: !_single,
                      roundShutter: _single,
                      nextEnabled: _multiStep && _shot.contains(_step) && !_analyzing,
                      onNext: _done,
                      onManual: _enterManually,
                      onNoBarcode: _openCatalog,
                      onNone: () => _flagNone(_step),
                    ),
                  ),
                if (!alt)
                  SafeArea(
                    top: false,
                    child: _BottomBar(
                      step: _step,
                      analyzing: _analyzing,
                      onShutter: _review == null && _past == null && _pastMany == null && _noneSheet == null && !_live.lowLight
                          ? _shutter
                          : null,
                      doneCount: _multiStep && _shot.contains(_step)
                          ? draft.photoCount(_step)
                          : null,
                      onDone: _done,
                      onManual: _enterManually,
                      onNoBarcode: _openCatalog,
                      onNone: () => _flagNone(_step),
                    ),
                  ),
              ],
            ),
            // Dark scrim over the whole screen while a review sheet is up (Figma:
            // black at 50%).
            if (_sheetUp || _pastMany != null)
              const Positioned.fill(
                child: AbsorbPointer(child: ColoredBox(color: Color(0x80000000))),
              ),
          ],
        ),
        bottomSheet: _noneSheet != null
            ? SlideUpSheet(key: ValueKey('none-$_noneSheet'), child: _buildNoneSheet(context, _noneSheet!))
            : _pastMany != null
            ? SlideUpSheet(
                key: ValueKey('many-$_pastMany'),
                child: _buildManySheet(context, _pastMany!),
              )
            : _past != null
            ? SlideUpSheet(key: ValueKey('past-$_past'), child: _buildPastReview(context, _past!))
            : !_sheetUp
            ? null
            : SlideUpSheet(key: ValueKey(_review), child: _buildReview(context, _review!, info)),
      ),
    );
  }

  /// A finished step's photo, from a tap on its tile in the strip. Retake
  /// repeats that step; Next step goes back to the step the item is on.
  /// The sheet reaches up to just under the top bar (Figma: 18 px below it);
  /// the photo takes whatever height the rest of the sheet leaves.
  double _sheetMaxHeight(BuildContext context) {
    final mq = MediaQuery.of(context);
    return mq.size.height - (mq.padding.top + 64 + 18);
  }

  /// Space under the buttons: 24 px, or the system bar / keyboard if taller.
  double _sheetBottomMargin(BuildContext context) {
    final mq = MediaQuery.of(context);
    return 24 +
        (mq.viewInsets.bottom > mq.padding.bottom ? mq.viewInsets.bottom : mq.padding.bottom);
  }

  /// "Images look good" for a step with several photos (Figma 613:111550): every
  /// photo as a 372 px preview (the cut-out over a blurred copy) with a green
  /// check and its own replay, the big replay to shoot the step again, and Save.
  Widget _buildManySheet(BuildContext context, int n) {
    final draft = _draft;
    final info = stepInfo(n);
    final ids = <String>[
      if (draft.photoIds[n - 1] != null) draft.photoIds[n - 1]!,
      ...?draft.extraPhotos[n],
    ];
    final mq = MediaQuery.of(context);
    final height = (mq.size.height * 701 / 917).clamp(0.0, mq.size.height - mq.padding.top - 82);
    const green = Color(0xFF6DD58C);
    const onGreen = Color(0xFF0A3818);
    return DragSheetPanel(
      onDismiss: _closeMany,
      color: CameraColors.surface,
      handleColor: CameraColors.handle,
      handleWidth: 50,
      handleMargin: 8,
      radius: Corners.extraLargeIncreased,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: green, borderRadius: Corners.all(12)),
                    child: const Icon(Symbols.check_rounded, size: 18, color: onGreen),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Images looks good',
                      style: CaptureType.headlineMedium.copyWith(color: const Color(0xFFE3E3E3)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: ids.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) => AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: Corners.all(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: CameraColors.tile),
                        MaskedPhoto(
                          id: ids[i],
                          insets: info.frameFor(ref.read(cameraAltLayoutProvider)),
                          cacheWidth: 900,
                          wholeOverBlur: true,
                        ),
                        // Figma 613:111653: the check at the top left, the delete
                        // button (a 56 px dark circle) at the top right.
                        Positioned(
                          top: 24,
                          left: 24,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(color: green, borderRadius: Corners.all(12)),
                            child: const Icon(Symbols.check_rounded, size: 18, color: onGreen),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Tooltip(
                            message: 'Delete ${info.short} photo ${i + 1}',
                            child: Semantics(
                              container: true,
                              button: true,
                              label: 'Delete ${info.short} photo ${i + 1}',
                              excludeSemantics: true,
                              child: Material(
                                color: CameraColors.surfaceContainer,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _deleteOfMany(i),
                                  child: const SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: Icon(
                                      Symbols.delete_rounded,
                                      size: 24,
                                      color: CameraColors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + mq.padding.bottom),
              decoration: const BoxDecoration(
                color: CameraColors.surfaceContainer,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(Corners.extraLargeIncreased),
                ),
              ),
              child: ReviewActions(
                onRetake: _retakeMany,
                onNext: _closeMany,
                nextLabel: 'Save',
                nextIcon: Symbols.check_rounded,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPastReview(BuildContext context, int n) {
    return DragSheetPanel(
      onDismiss: _closePast,
      color: CameraColors.bar,
      handleColor: CameraColors.handle,
      handleWidth: 50,
      handleMargin: 8,
      radius: Corners.extraLargeIncreased,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: _sheetMaxHeight(context)),
        child: _buildSuccessSheet(
          context,
          photo: MaskedPhoto(
            id: _draft.photoIds[n - 1] ?? '',
            insets: stepInfo(n).frameFor(ref.read(cameraAltLayoutProvider)),
            cacheWidth: 900,
          ),
          // A step with one photo: the trash deletes it and goes back to the
          // camera for a new one (R-C.85).
          onDelete: () => _deleteOfMany(0, step: n),
          deleteLabel: 'Delete ${stepInfo(n).short} photo',
          content: _successContent(context, n, readOnly: true),
          actions: ReviewActions(
            onRetake: _retakePast,
            onNext: _closePast,
            // On the step being shot the sheet only closes: Done moves on.
            nextLabel: n == _draft.step ? 'Save' : 'Next step',
            nextIcon: n == _draft.step ? Symbols.check_rounded : Symbols.arrow_forward_rounded,
          ),
        ),
      ),
    );
  }

  /// The sheet of a step reported as missing (R-C.123): what was said, and the
  /// way to change the answer and take a picture.
  Widget _buildNoneSheet(BuildContext context, int n) {
    final mq = MediaQuery.of(context);
    Widget pill(IconData icon, String label, Color color, VoidCallback onTap, double radius) => Material(
      color: color,
      borderRadius: Corners.all(radius),
      child: InkWell(
        borderRadius: Corners.all(radius),
        onTap: onTap,
        child: SizedBox(
          height: 96,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: CameraColors.rowText),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: designText(24, 32, 400).copyWith(color: CameraColors.rowText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return DragSheetPanel(
      onDismiss: _closeNone,
      color: CameraColors.bar,
      handleColor: CameraColors.handle,
      handleWidth: 50,
      handleMargin: 8,
      radius: Corners.extraLargeIncreased,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + mq.padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ReviewHeading(
              icon: Symbols.block_rounded,
              color: CameraColors.onSurfaceVariant,
              title: noneTitle(n),
              badgeColor: CameraColors.surfaceContainerHighest,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              child: Text(
                '${noneText(n)} If it is there after all, take a picture of it.',
                style: CaptureType.bodyLarge.copyWith(color: CameraColors.onSurfaceVariant),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: pill(
                    Symbols.check_rounded,
                    'Keep',
                    CameraColors.surfaceContainerHighest,
                    _closeNone,
                    Corners.largeIncreased,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: 2,
                  child: pill(
                    Symbols.photo_camera_rounded,
                    'Take a picture',
                    CameraColors.primary,
                    _takePictureForNone,
                    60,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// What a good photo shows under the picture: "Automatically filled data"
  /// for step 1 (GTIN) and step 2 (lot and date), nothing for steps 3 to 5.
  Widget? _successContent(BuildContext context, int n, {bool readOnly = false}) => switch (n) {
    1 => _autoFilledGtin(context, readOnly: readOnly),
    _ => null,
  };

  /// Replay and the blue pill of a photo that can go on (Figma review sheets).
  Widget _reviewActions(_Review r, CaptureStepInfo info) {
    final isLast = info.n == 5;
    return ReviewActions(
      onRetake: _retake,
      onNext: _canContinue ? _next : null,
      nextLabel: _fromReview
          ? 'Save'
          : _redo != null
          ? 'Keep photo'
          : _single
          ? 'Correct'
          : (isLast ? 'Review photos' : (_multiStep ? 'Save photo' : 'Next step')),
      nextIcon: _fromReview || _single || (_redo == null && _multiStep)
          ? Symbols.check_rounded
          : _redo == null && isLast
          ? Symbols.photo_library_rounded
          : Symbols.arrow_forward_rounded,
    );
  }

  /// The header of every photo sheet names the state of the photo, an icon
  /// first and then the message (R-C.61). Only a good photo gets the green
  /// check; a bad one gets the red badge. Light comes before sharpness, and
  /// both before a failed scan, because the order of the checks in
  /// [_shutter] decides the kind.
  Widget _buildReview(BuildContext context, _Review r, CaptureStepInfo info) {
    final passed = r.kind == _ReviewKind.passed;
    final (title, icon) = switch (r.kind) {
      // Group C asks the question of the step instead (R-C.125).
      _ReviewKind.passed => (_single ? reviewQuestion(info.n) : 'Image looks good!', Symbols.check_rounded),
      _ReviewKind.retake => ('Image looks blurry', Symbols.exclamation_rounded),
      _ReviewKind.tooDark => ('Image is too dark', Symbols.exclamation_rounded),
      _ReviewKind.barcodeNotFound => ('Scanning barcode failed', Symbols.exclamation_rounded),
    };
    // The dark red "!" on the pink badge (Figma 779:41622); the light error
    // colour made it vanish into the badge.
    final color = passed ? const Color(0xFF454847) : const Color(0xFF690005);
    final retakeOnly = r.kind == _ReviewKind.retake || r.kind == _ReviewKind.tooDark;

    return DragSheetPanel(
      onDismiss: _retake,
      color: CameraColors.bar,
      handleColor: CameraColors.handle,
      handleWidth: 50,
      handleMargin: 8,
      radius: Corners.extraLargeIncreased,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: _sheetMaxHeight(context)),
        child: (() {
          // Figma's fixed layout, 777 of 917 px tall, the photo taking what the
          // other rows leave.
          if (MediaQuery.viewInsetsOf(context).bottom == 0) {
            if (passed && _single) return _buildDrawerC(context, r, info, title);
            return passed
                ? _buildSuccessSheet(
                    context,
                    title: title,
                    question: _single,
                    photo: _shotView(r, info),
                    content: _successContent(context, info.n),
                    actions: _reviewActions(r, info),
                  )
                : _buildFailedSheet(context, r, info, title, icon, color);
          }
          // With the keyboard up there is no room for the photo: drop it and scroll.
          return SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, _sheetBottomMargin(context)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (passed && _single)
                    QuestionHeading(title)
                  else
                    ReviewHeading(
                      icon: icon,
                      color: color,
                      title: title,
                      badgeColor: passed ? CameraColors.checkOk : const Color(0xFFFFB3AE),
                    ),
                  if (r.kind == _ReviewKind.barcodeNotFound)
                    _buildBarcodeFailed(context)
                  else if (passed)
                    ?_successContent(context, info.n),
                  const SizedBox(height: 4),
                  r.kind == _ReviewKind.barcodeNotFound
                      ? _barcodeFailedActions()
                      : retakeOnly
                      ? ReviewRetakeActions(onRetake: _retake)
                      : _reviewActions(r, info),
                ],
              ),
            ),
          );
        })(),
      ),
    );
  }

  /// A photo that was accepted, as laid out in Figma (323:23015 step 1,
  /// 323:22868 step 2, 323:22966 step 3): "Image looks good!", the photo, the
  /// automatically filled data when the step has any, then the 96 px actions.
  Widget _buildSuccessSheet(
    BuildContext context, {
    required Widget photo,
    required Widget actions,
    Widget? content,
    VoidCallback? onDelete,
    String deleteLabel = 'Delete photo',
    String title = 'Image looks good!',
    bool question = false,
  }) {
    final mq = MediaQuery.of(context);
    final height = math.min(mq.size.height * 777 / 917, _sheetMaxHeight(context));
    return SizedBox(
      height: height - 20,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + mq.padding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (question)
              QuestionHeading(title)
            else
              ReviewHeading(
                icon: Symbols.check_rounded,
                color: const Color(0xFF454847),
                title: title,
                badgeColor: CameraColors.checkOk,
              ),
            const SizedBox(height: 8),
            Expanded(
              child: SquareFrame(
                // The same 56 px dark circle with a trash icon as on the
                // several-photos sheet (Figma 613:111653).
                overlays: [
                  if (onDelete != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Tooltip(
                        message: deleteLabel,
                        child: Semantics(
                          container: true,
                          button: true,
                          label: deleteLabel,
                          excludeSemantics: true,
                          child: Material(
                            color: CameraColors.surfaceContainer,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: onDelete,
                              child: const SizedBox(
                                width: 56,
                                height: 56,
                                child: Icon(
                                  Symbols.delete_rounded,
                                  size: 24,
                                  color: CameraColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                child: photo,
              ),
            ),
            ?content,
            Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: actions),
          ],
        ),
      ),
    );
  }

  /// Group C's drawer after a picture (Figma 1184:13245 for the barcode,
  /// 1184:13403 for steps 2 to 5, R-C.126): the step's question, the photo with
  /// a round Retake button over its bottom, and, on the barcode, the GTIN under
  /// it and one wide Correct; on the other steps Add (one more picture) beside
  /// Correct. The sheet is as tall as its content.
  Widget _buildDrawerC(BuildContext context, _Review r, CaptureStepInfo info, String title) {
    final mq = MediaQuery.of(context);
    final barcode = info.n == 1;
    // A step shot again from its tile cannot take more pictures.
    final canAdd = !barcode && !(_redo != null && !_fromReview);
    final retake = Positioned(
      bottom: 16,
      left: 0,
      right: 0,
      child: Center(
        child: Tooltip(
          message: 'Retake',
          child: Semantics(
            button: true,
            label: 'Retake',
            excludeSemantics: true,
            child: Material(
              color: CameraColors.surfaceContainer,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _retake,
                child: const SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(Symbols.replay_rounded, size: 24, color: CameraColors.rowText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final correct = _SheetPill(
      icon: Symbols.check_rounded,
      label: 'Correct',
      color: CameraColors.primary,
      radius: 100,
      onTap: _canContinue ? _next : null,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + mq.padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuestionHeading(title),
          const SizedBox(height: 8),
          SquareFrame(overlays: [retake], child: _shotView(r, info)),
          if (barcode) ?_successContent(context, info.n),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: canAdd
                ? Row(
                    children: [
                      Expanded(
                        child: _SheetPill(
                          icon: Symbols.photo_camera_rounded,
                          label: 'Add',
                          color: CameraColors.surfaceContainerHighest,
                          radius: 100,
                          onTap: _canContinue ? () => _next(more: true) : null,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: correct),
                    ],
                  )
                : correct,
          ),
        ],
      ),
    );
  }

  /// Step 1: "Automatically filled data" with the GTIN / UPC field (Figma
  /// 323:23015); the product name is not repeated under it (R-C.106). [readOnly] shows the saved number.
  Widget _autoFilledGtin(BuildContext context, {bool readOnly = false}) {
    final valueStyle = CaptureType.bodyLarge.copyWith(color: CameraColors.rowText);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Theme(
        data: figmaFormTheme(Theme.of(context)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Automatically filled data',
                style: designText(16, 24, 500).copyWith(color: const Color(0xFFE1E3E1)),
              ),
            ),
            const SizedBox(height: 8),
            if (readOnly)
              InputDecorator(
                isEmpty: (_draft.gtin ?? '').isEmpty,
                decoration: const InputDecoration(
                  labelText: 'GTIN / UPC',
                  prefixIcon: Icon(Symbols.barcode_rounded),
                  helperText: 'Enter number under the barcode',
                ),
                child: Text(_draft.gtin ?? '', style: valueStyle),
              )
            else
              TextField(
                key: _gtinKey,
                controller: _gtin,
                keyboardType: TextInputType.number,
                inputFormatters: [digitsOnlyFormatter, LengthLimitingTextInputFormatter(14)],
                style: valueStyle,
                decoration: InputDecoration(
                  labelText: 'GTIN / UPC',
                  prefixIcon: const Icon(Symbols.barcode_rounded),
                  helperText: _gtinError == null && _review?.product == null
                      ? 'No product found for this number. You can still continue.'
                      : 'Enter number under the barcode',
                  errorText: _gtinError,
                  errorMaxLines: 3,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The photo just taken, cut to the step's framing mask: what the camera view
  /// framed, a square.
  Widget _shotView(_Review r, CaptureStepInfo info) => MaskedPhotoView(
    photo: StoredPhoto(id: '', jpeg: r.photo.jpeg, width: r.photo.width, height: r.photo.height),
    insets: info.frameFor(ref.read(cameraAltLayoutProvider)),
    cacheWidth: 900,
    wholeOverBlur: false,
  );

  /// The failure sheets as laid out in Figma: heading, photo, check rows and
  /// message with 8 px gaps, then the 96 px actions with 12 px above and below.
  Widget _buildFailedSheet(
    BuildContext context,
    _Review r,
    CaptureStepInfo info,
    String title,
    IconData icon,
    Color color,
  ) {
    final mq = MediaQuery.of(context);
    final height = math.min(mq.size.height * 777 / 917, _sheetMaxHeight(context));
    final barcode = r.kind == _ReviewKind.barcodeNotFound;
    return SizedBox(
      height: height - 20,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + mq.padding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ReviewHeading(
              icon: icon,
              color: color,
              title: title,
              badgeColor: const Color(0xFFFFB3AE),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SquareFrame(
                blur: r.kind == _ReviewKind.retake,
                child: _shotView(r, info),
              ),
            ),
            const SizedBox(height: 8),
            if (barcode) _buildBarcodeFailed(context),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: barcode
                  ? _barcodeFailedActions()
                  : ReviewRetakeActions(onRetake: _retake),
            ),
          ],
        ),
      ),
    );
  }

  /// The buttons of the barcode failure sheet (Figma 779:41622, 779:41664):
  /// with no valid number yet, a wide blue Retake and a grey, disabled arrow;
  /// once a number is typed, a small grey retake button and a wide blue Next
  /// step (R-C.111).
  Widget _barcodeFailedActions() {
    // One pair that morphs when the number becomes valid or stops being (R-C.112).
    return BarcodeFailedActions(
      canContinue: _canContinue,
      onRetake: _retake,
      onNext: _next,
      nextLabel: _fromReview
          ? 'Save'
          : _redo != null
          ? 'Keep photo'
          : 'Next step',
      nextIcon: _fromReview || _redo != null
          ? Symbols.check_rounded
          : Symbols.arrow_forward_rounded,
    );
  }

  /// Figma "Scanning barcode failed": the message and the GTIN / UPC field in
  /// its error state, which takes the number typed under the barcode.
  Widget _buildBarcodeFailed(BuildContext context) {
    final scheme = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FailureMessage(),
          const SizedBox(height: 14),
          Theme(
            data: figmaFormTheme(Theme.of(context)),
            child: TextField(
              key: _gtinKey,
              controller: _gtin,
              keyboardType: TextInputType.number,
              inputFormatters: [digitsOnlyFormatter, LengthLimitingTextInputFormatter(14)],
              style: CaptureType.bodyLarge.copyWith(color: CameraColors.rowText),
              decoration: InputDecoration(
                labelText: 'GTIN / UPC',
                labelStyle: CaptureType.bodyLarge.copyWith(
                  color: _gtinError == null ? null : scheme.error,
                ),
                floatingLabelStyle: designText(
                  12,
                  16,
                  400,
                  tracking: 0.1,
                ).copyWith(color: _gtinError == null ? null : scheme.error),
                prefixIcon: const Icon(Symbols.barcode_rounded),
                // The red icon only while the number is wrong or missing (Figma 779:41664).
                suffixIcon: _gtinError == null
                    ? null
                    : Icon(Symbols.error_rounded, color: scheme.error, fill: 1),
                errorText: _gtinError,
                errorMaxLines: 3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How the buttons under the camera come and go (R-C.88).
const _altMotion = Duration(milliseconds: 350);
const _altCurve = Curves.easeInOutCubicEmphasized;

/// The alternative camera layout's buttons, on the page background under the
/// camera (Figma 837:49430, 703:40134, 703:41094, 703:40930): a row of pills on
/// steps 1 and 2 (two) and 5 (one, "No nutrition"), then the flash chip, the
/// shutter and the Next button, which is grey until a photo is taken on steps 2
/// and 4 (R-C.84, R-C.87). The row grows and fades in, and shrinks and fades out,
/// when the step changes, and the camera view above it follows (R-C.88).
class _AltControls extends StatefulWidget {
  const _AltControls({
    required this.step,
    required this.flash,
    required this.onFlash,
    required this.analyzing,
    required this.onShutter,
    required this.onManual,
    required this.onNoBarcode,
    required this.onNone,
    required this.onNext,
    required this.nextEnabled,
    this.showNext = true,
    this.roundShutter = false,
  });

  final int step;
  final FlashMode flash;
  final VoidCallback onFlash;
  final bool analyzing;
  final VoidCallback? onShutter;
  final VoidCallback onManual;
  final VoidCallback onNoBarcode;
  final VoidCallback onNone;
  final VoidCallback onNext;
  final bool nextEnabled;

  /// Group C has no Next: Correct on the drawer moves on (R-C.124).
  final bool showNext;

  /// Group C has the round capture button of Group B, not the wide one (R-C.124).
  final bool roundShutter;

  @override
  State<_AltControls> createState() => _AltControlsState();
}

class _AltControlsState extends State<_AltControls> {
  /// The step whose pills are on screen: kept while the row fades out, so the
  /// old labels do not change as it goes.
  late int _shownStep = widget.step;

  static bool _hasPills(int step) => step != 3;

  Widget _pill(int flex, Widget child) => Expanded(
    flex: flex,
    child: Container(
      height: 56,
      decoration: BoxDecoration(
        color: CameraColors.surfaceContainer,
        borderRadius: Corners.all(32),
      ),
      child: child,
    ),
  );

  Widget _pills(int step) {
    final first = switch (step) {
      1 => ActionSegment(
        icon: Symbols.barcode_rounded,
        crossed: true,
        horizontal: true,
        label: 'No barcode',
        tooltip: 'No barcode? Find in ingredient catalog',
        onPressed: widget.onNoBarcode,
      ),
      2 => ActionSegment(
        icon: Symbols.numbers_rounded,
        crossed: true,
        horizontal: true,
        label: 'No lot code',
        tooltip: 'No lot code on the package?',
        onPressed: widget.onNone,
      ),
      4 => ActionSegment(
        icon: Symbols.format_list_bulleted_rounded,
        crossed: true,
        horizontal: true,
        label: 'No ingredients',
        tooltip: 'No ingredients list?',
        onPressed: widget.onNone,
      ),
      _ => ActionSegment(
        icon: Symbols.notes_rounded,
        crossed: true,
        horizontal: true,
        label: 'No nutrition',
        tooltip: 'No nutrition label?',
        onPressed: widget.onNone,
      ),
    };
    return Row(
      children: [
        _pill(163, first),
        const SizedBox(width: 34),
        if (step == 1)
          _pill(
            175,
            ActionSegment(
              icon: Symbols.keyboard_rounded,
              horizontal: true,
              label: 'Add manually',
              tooltip: 'Enter barcode manually',
              onPressed: widget.onManual,
            ),
          )
        else
          const Spacer(flex: 175),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final show = _hasPills(widget.step);
    if (show) _shownStep = widget.step;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: show ? 1.0 : 0.0),
            duration: _altMotion,
            curve: _altCurve,
            builder: (context, t, child) => t == 0
                ? const SizedBox.shrink()
                : ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: t,
                      child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
                    ),
                  ),
            child: Padding(padding: const EdgeInsets.only(bottom: 6), child: _pills(_shownStep)),
          ),
          SizedBox(
            height: 113,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FlashPill(mode: widget.flash, onPressed: widget.onFlash, inRow: true),
                  ),
                ),
                MorphingShutter(
                  onPressed: widget.onShutter,
                  busy: widget.analyzing,
                  size: 80,
                  // Wider than the original round button (Figma 837:49430); Group C
                  // keeps the round one.
                  width: widget.roundShutter ? null : 128,
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: widget.showNext
                        ? _NextButton(enabled: widget.nextEnabled, onPressed: widget.onNext)
                        : const SizedBox.shrink(),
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

/// The Next button of the alternative layout (Figma 703:41130, 837:49430): 99 x 56,
/// blue once the step has a photo, grey and not pressable before.
class _NextButton extends StatelessWidget {
  const _NextButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: 'Next',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 99,
        height: 56,
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFF0B57D0) : const Color(0x1FE3E3E3),
          borderRadius: Corners.all(100),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: Corners.all(100),
            onTap: enabled ? onPressed : null,
            child: Center(
              child: Text(
                'Next',
                style: designText(
                  16,
                  24,
                  500,
                ).copyWith(color: enabled ? Colors.white : const Color(0x61E3E3E3)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.step,
    required this.analyzing,
    required this.onShutter,
    required this.onManual,
    required this.onNoBarcode,
    required this.onNone,
    required this.onDone,
    required this.doneCount,
  });

  final int step;
  final bool analyzing;
  final VoidCallback? onShutter;
  final VoidCallback onManual;
  final VoidCallback onNoBarcode;
  final VoidCallback onNone;
  final VoidCallback onDone;

  /// Photos taken on step 2 or 4 once there is at least one: the blue Done
  /// button shows (R-C.72). Null before.
  final int? doneCount;

  @override
  Widget build(BuildContext context) {
    // Figma 608:106413: a 122 px slot, 24 px, the 80 px shutter, 24 px, a 122 px
    // slot; 16 px above and below. Steps 3 to 5 leave the slots empty.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 122,
              height: 80,
              child: step == 1
                  ? ActionSegment(
                      icon: Symbols.barcode_rounded,
                      crossed: true,
                      label: 'No barcode',
                      tooltip: 'No barcode? Find in ingredient catalog',
                      onPressed: onNoBarcode,
                    )
                  : switch (step) {
                      2 => ActionSegment(
                        icon: Symbols.numbers_rounded,
                        crossed: true,
                        label: 'No lot code',
                        tooltip: 'No lot code on the package?',
                        onPressed: onNone,
                      ),
                      4 => ActionSegment(
                        icon: Symbols.format_list_bulleted_rounded,
                        crossed: true,
                        label: 'No ingredients',
                        tooltip: 'No ingredients list?',
                        onPressed: onNone,
                      ),
                      5 => ActionSegment(
                        icon: Symbols.notes_rounded,
                        crossed: true,
                        label: 'No nutrition',
                        tooltip: 'No nutrition label?',
                        onPressed: onNone,
                      ),
                      _ => null,
                    },
            ),
            const SizedBox(width: 24),
            MorphingShutter(onPressed: onShutter, busy: analyzing, size: 80),
            const SizedBox(width: 24),
            SizedBox(
              width: 122,
              height: 80,
              child: doneCount != null
                  ? Center(
                      child: _DoneButton(count: doneCount!, onPressed: onDone),
                    )
                  : step == 1
                  ? ActionSegment(
                      icon: Symbols.keyboard_rounded,
                      label: 'Add manually',
                      tooltip: 'Enter barcode manually',
                      onPressed: onManual,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// The blue "Done • N" button on steps 2 and 4 (Figma 608:106579: 122 x 56, an
/// arrow and the number of photos taken). It appears as a small blue dot that
/// grows into the full button with the expressive spring, and the arrow and
/// label fade in once it is wide enough (R-C.78).
class _DoneButton extends StatefulWidget {
  const _DoneButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  State<_DoneButton> createState() => _DoneButtonState();
}

class _DoneButtonState extends State<_DoneButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    return Semantics(
      button: true,
      label: 'Done, $count ${count == 1 ? 'photo' : 'photos'}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // The dot grows first; the content fades in during the second half.
          final grow = Interval(0.0, 0.7, curve: Motion.spatialDefault).transform(_c.value);
          final content = Interval(0.4, 0.85, curve: Curves.easeOut).transform(_c.value);
          final width = (14 + (122 - 14) * grow).clamp(0.0, 140.0);
          final height = (14 + (56 - 14) * grow).clamp(0.0, 64.0);
          return Material(
            color: CameraColors.primary,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onPressed,
              child: SizedBox(
                width: width,
                height: height,
                child: Opacity(
                  opacity: content,
                  child: OverflowBox(
                    minWidth: 122,
                    maxWidth: 122,
                    minHeight: 56,
                    maxHeight: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Symbols.arrow_forward_rounded,
                              size: 24,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Done \u2022 $count',
                              style: CaptureType.titleMedium.copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The photo strip (prototype "Dock scanner - option1", spec R-C.95): every
/// photo is a tile of its own, 80 px, the photos of a step side by side with
/// their number at the bottom left and a green check at the top right. A step
/// with more than one photo has a thin divider before and after it. The strip
/// scrolls to keep the current step in the middle.
class _StepStrip extends StatefulWidget {
  const _StepStrip({
    required this.current,
    required this.photos,
    required this.currentShot,
    required this.onOpen,
    this.failedPhoto,
    this.none = const {},
    this.placeholder = false,
  });

  final int current;

  /// Group C after Add: the current step shows an empty, active tile for the
  /// picture about to be taken.
  final bool placeholder;

  /// Steps reported as missing (R-C.123): their tile has its own look.
  final Set<int> none;

  /// The photo of the current step that failed to scan, shown with a red "!".
  final StoredPhoto? failedPhoto;

  /// The photos of each step (1 to 5), the first one first.
  final List<List<String>> photos;

  /// The current step has a photo from this pass, so its tiles show them
  /// instead of its name (Figma 608:106475).
  final bool currentShot;
  final ValueChanged<int>? onOpen;

  @override
  State<_StepStrip> createState() => _StepStripState();
}

class _StepStripState extends State<_StepStrip> {
  final _currentKey = GlobalKey();

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: 0.5,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant _StepStrip old) {
    super.didUpdateWidget(old);
    final counts = [for (final l in widget.photos) l.length];
    final before = [for (final l in old.photos) l.length];
    if (old.current != widget.current ||
        old.placeholder != widget.placeholder ||
        counts.join(',') != before.join(',')) {
      _reveal();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < captureSteps.length; i++) {
      final n = i + 1;
      final isCurrent = n == widget.current;
      final ids = widget.photos[i];
      final showPhotos = ids.isNotEmpty && (!isCurrent || widget.currentShot);
      // Group C, after Add: a placeholder tile for the next picture, active (R-C.127).
      final adding = isCurrent && widget.placeholder && showPhotos;
      final group = ids.length > 1 || adding;
      // One line at most between two steps: the end line of the step before
      // is the start line of this one.
      if (group && i > 0 && items.last is! _StripDivider) {
        items.add(const _StripDivider());
      }
      final tiles = (showPhotos ? ids.length : 1) + (adding ? 1 : 0);
      for (var k = 0; k < tiles; k++) {
        if (adding && k == tiles - 1) {
          items.add(
            KeyedSubtree(
              key: _currentKey,
              child: _StepTile(
                info: captureSteps[i],
                current: true,
                placeholder: true,
                photoId: null,
                number: k + 1,
                done: false,
                onTap: null,
              ),
            ),
          );
          continue;
        }
        // A photo can always be opened, also on the step being shot (R-C.113).
        final tappable = (showPhotos || widget.none.contains(n)) && widget.onOpen != null;
        Widget tile = _StepTile(
          info: captureSteps[i],
          current: isCurrent && !adding,
          photoId: showPhotos ? ids[k] : null,
          number: group && showPhotos ? k + 1 : null,
          done: !isCurrent && ids.isNotEmpty,
          none: widget.none.contains(n) && ids.isEmpty && !showPhotos,
          failedPhoto: isCurrent && !showPhotos && k == 0 ? widget.failedPhoto : null,
          onTap: tappable ? () => widget.onOpen!(n) : null,
        );
        // The middle tile of the current step is what the strip centres on.
        if (isCurrent && !adding && k == (tiles - 1) ~/ 2) {
          tile = KeyedSubtree(key: _currentKey, child: tile);
        }
        items.add(tile);
      }
      if (group && i < captureSteps.length - 1) items.add(const _StripDivider());
    }
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, i) => items[i],
      ),
    );
  }
}

/// The thin line before and after a step with several photos.
class _StripDivider extends StatelessWidget {
  const _StripDivider();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 2,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFE3E3E3),
        borderRadius: Corners.all(1),
      ),
    ),
  );
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.info,
    required this.current,
    required this.photoId,
    required this.number,
    required this.done,
    required this.onTap,
    this.failedPhoto,
    this.none = false,
    this.placeholder = false,
  });

  /// The empty tile of the next picture of the step (Group C, after Add).
  final bool placeholder;
  final StoredPhoto? failedPhoto;

  /// The step was reported as not existing: a crossed-out icon and the "No ..." name.
  final bool none;
  final CaptureStepInfo info;
  final bool current;
  final String? photoId;

  /// The photo's number within its step, shown when the step has several.
  final int? number;
  final bool done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Figma 608:106336: 80 px, 12 px corners. The step being shot is
    // surface-container-high with a 1 px primary-container outline; the others
    // are surface-container with a 50% label; steps with photos show them,
    // darkened, with the green check at the top right.
    final label = CaptureType.labelMedium;
    final Widget content;
    if (placeholder) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          const Center(
            child: Icon(Symbols.add_a_photo_rounded, size: 26, color: CameraColors.onSurfaceVariant),
          ),
          if (number != null)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xCC131314),
                  borderRadius: Corners.all(9),
                ),
                child: Text(
                  '$number',
                  style: CaptureType.labelMedium.copyWith(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
        ],
      );
    } else if (none) {
      content = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CrossedIcon(info.icon, size: 22),
            const SizedBox(height: 4),
            Text(
              noneShort(info.n),
              textAlign: TextAlign.center,
              maxLines: 2,
              style: label.copyWith(color: CameraColors.onSurfaceVariant, fontSize: 11),
            ),
          ],
        ),
      );
    } else if (failedPhoto != null) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          _FailedThumb(photo: failedPhoto!, info: info),
          const ColoredBox(color: Color(0x33000000)),
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: const Color(0xFFFFB3AE),
                borderRadius: Corners.all(12),
              ),
              child: const Icon(
                Symbols.exclamation_rounded,
                size: 16,
                weight: 600,
                color: Color(0xFF690005),
              ),
            ),
          ),
        ],
      );
    } else if (photoId != null) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          _PhotoThumb(photoId: photoId!, info: info),
          const ColoredBox(color: Color(0x33000000)),
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: CameraColors.checkOk, borderRadius: Corners.all(12)),
              child: const Icon(Symbols.check_rounded, size: 18, color: Color(0xFF454847)),
            ),
          ),
          if (number != null)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xCC131314),
                  borderRadius: Corners.all(9),
                ),
                child: Text(
                  '$number',
                  style: CaptureType.labelMedium.copyWith(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
        ],
      );
    } else {
      final fg = current
          ? CameraColors.onSurfaceVariant
          : CameraColors.onSurfaceVariant.withValues(alpha: 0.5);
      content = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (done) Icon(Symbols.check_rounded, size: 18, color: fg),
            Text(info.short, textAlign: TextAlign.center, style: label.copyWith(color: fg)),
          ],
        ),
      );
    }
    return Semantics(
      button: onTap != null,
      selected: current,
      label: none
          ? '${noneShort(info.n)}. Change the answer'
          : onTap != null
          ? 'Show ${info.short} photo'
          : info.short,
      excludeSemantics: true,
      child: Material(
        color: current ? CameraColors.surfaceContainerHigh : CameraColors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: Corners.all(Corners.medium),
          side: current ? const BorderSide(color: CameraColors.primaryContainer) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 80, height: 80, child: content),
        ),
      ),
    );
  }
}

/// The photo that failed to scan, in its strip tile, masked like the others.
class _FailedThumb extends ConsumerWidget {
  const _FailedThumb({required this.photo, required this.info});
  final StoredPhoto photo;
  final CaptureStepInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaskedPhotoView(
    photo: photo,
    insets: info.frameFor(ref.watch(cameraAltLayoutProvider)),
    cacheWidth: 360,
    wholeOverBlur: false,
  );
}

/// A stored photo by id. Ids starting with `asset:` are bundled sample
/// photos (seeded CafeOps history).
class _PhotoThumb extends ConsumerWidget {
  const _PhotoThumb({required this.photoId, required this.info});
  final String photoId;

  /// The step's framing mask: the tile shows only that part of the photo.
  final CaptureStepInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaskedPhoto(
    id: photoId,
    insets: info.frameFor(ref.watch(cameraAltLayoutProvider)),
    cacheWidth: 360,
  );
}

/// "Couldn’t identify data in the picture." under the checks of a failed
/// capture (Figma error sheets).
class _FailureMessage extends StatelessWidget {
  const _FailureMessage();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      'Couldn’t identify data in the picture.',
      style: designText(16, 24, 500).copyWith(color: const Color(0xFFFFB3AE)),
    ),
  );
}

/// A 96 px pill of a drawer: icon and label on a colour.
class _SheetPill extends StatelessWidget {
  const _SheetPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.radius,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: Corners.all(radius),
    child: InkWell(
      borderRadius: Corners.all(radius),
      onTap: onTap,
      child: SizedBox(
        height: 96,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: CameraColors.rowText),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: designText(24, 32, 400).copyWith(color: CameraColors.rowText),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
