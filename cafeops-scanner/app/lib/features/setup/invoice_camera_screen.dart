import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/snack.dart';
import '../../core/theme/color.dart';
import '../../core/theme/shapes.dart';
import '../../core/widgets/camera_layer.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/expressive_loading_indicator.dart';
import '../../core/widgets/sheet_panel.dart';
import '../../dev/demo_controls_sheet.dart';
import '../../services/camera/camera_service.dart';
import '../../services/quality/live_analysis.dart';
import 'invoice_pages.dart';

/// "Delivery invoice": multi-page invoice capture with auto-capture, a
/// review after each page, and a strip of captured pages (spec 01 §4).
class InvoiceCameraScreen extends ConsumerStatefulWidget {
  const InvoiceCameraScreen({super.key, required this.pages});
  final InvoicePages pages;

  @override
  ConsumerState<InvoiceCameraScreen> createState() => _InvoiceCameraScreenState();
}

enum _ReviewMode { newPage, existing }

class _Review {
  const _Review({required this.mode, required this.n, required this.sharp, this.glare = false, this.page});
  final _ReviewMode mode;
  final int n;
  final bool sharp;
  final bool glare;

  /// The new page waiting for Keep page, or the existing page shown.
  final InvoicePage? page;
}

class _InvoiceCameraScreenState extends ConsumerState<InvoiceCameraScreen> {
  late final CameraService _camera = ref.read(cameraProvider);
  late final LiveAnalysis _live = LiveAnalysis(_camera, ref.read(analyzerProvider), ref.read(policyProvider));

  FlashMode _flash = FlashMode.off;
  bool _auto = true;
  bool _analyzing = false;
  _Review? _review;

  /// Retaking page N replaces it instead of adding a page (R-S.12).
  int? _replacing;
  DateTime? _foundSince;

  /// After a page is kept, auto-capture waits until the page has left the
  /// frame, so the same page isn't captured twice [inferred].
  bool _armed = true;
  int _lostFrames = 0;

  InvoicePages get _pages => widget.pages;

  @override
  void initState() {
    super.initState();
    _configure();
    _camera.start();
    _live.addListener(_onLive);
  }

  void _configure() {
    final n = _replacing ?? _pages.count + 1;
    _camera.configure(scene: n.isEven ? CameraScene.invoice2 : CameraScene.invoice1);
    _live.reset();
    _foundSince = null;
  }

  @override
  void dispose() {
    _live.removeListener(_onLive);
    _live.dispose();
    _camera.setTorch(false);
    _camera.stop();
    super.dispose();
  }

  bool get _pageFound => _live.hasText && _live.steady;

  void _onLive() {
    _camera.setTorch(_flash.torch(lowLight: _live.lowLight));
    if (_review != null || _analyzing) return;
    if (_pageFound) {
      _lostFrames = 0;
      _foundSince ??= DateTime.now();
      // Auto-capture after a short hold (spec 01 §4.2).
      if (_auto &&
          _armed &&
          !_live.glare &&
          DateTime.now().difference(_foundSince!) > const Duration(milliseconds: 1200)) {
        _snap();
      }
    } else {
      _foundSince = null;
      if (++_lostFrames >= 5) _armed = true;
    }
    setState(() {});
  }

  Future<void> _snap() async {
    if (_analyzing || _review != null) return;
    setState(() => _analyzing = true);
    final started = DateTime.now();
    final photo = await _camera.capture();
    final m = ref.read(analyzerProvider).analyze(photo.frame);
    final policy = ref.read(policyProvider);
    final sharp = policy.isSharp(m);
    final glare = policy.hasGlare(m);
    String? id;
    if (sharp) {
      id = await ref.read(repositoryProvider).savePhoto(photo.jpeg, width: photo.width, height: photo.height);
    }
    final wait = const Duration(milliseconds: 650) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    if (!mounted) return;
    setState(() {
      _analyzing = false;
      _review = _Review(
        mode: _ReviewMode.newPage,
        n: _replacing ?? _pages.count + 1,
        sharp: sharp,
        glare: glare,
        page: id == null ? null : InvoicePage(photoId: id, jpeg: photo.jpeg),
      );
    });
  }

  Future<void> _keep() async {
    // The sheet can still be tapped while it closes; act once.
    final r = _review;
    final page = r?.page;
    if (r == null || page == null) return;
    setState(() => _review = null);
    final repo = ref.read(repositoryProvider);
    if (_replacing != null) {
      final old = _pages.replace(_replacing!, page);
      await repo.deletePhotos([old.photoId]);
      showAppSnack('Page $_replacing replaced.');
    } else {
      _pages.add(page);
    }
    setState(() {
      _review = null;
      _replacing = null;
      _armed = false;
      _lostFrames = 0;
    });
    _configure();
  }

  Future<void> _retake() async {
    final r = _review;
    if (r == null) return;
    if (r.mode == _ReviewMode.newPage && r.page != null) {
      await ref.read(repositoryProvider).deletePhotos([r.page!.photoId]);
    }
    setState(() {
      if (r.mode == _ReviewMode.existing) _replacing = r.n;
      _review = null;
    });
    _configure();
  }

  Future<void> _delete() async {
    final r = _review;
    if (r == null) return;
    final n = r.n;
    final old = _pages.removeAt(n);
    await ref.read(repositoryProvider).deletePhotos([old.photoId]);
    setState(() => _review = null);
    showAppSnack('Page $n deleted.');
    _configure();
  }

  void _openPage(int n) {
    setState(() {
      _replacing = null;
      _review = _Review(mode: _ReviewMode.existing, n: n, sharp: true, page: _pages.value[n - 1]);
    });
  }

  void _close() {
    if (_review?.mode == _ReviewMode.newPage) {
      _retake();
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    final (pill, icon, tone) = _live.glare
        ? ('Glare on page · tilt or turn flash off', Symbols.flare_rounded, PillTone.warning)
        : !_pageFound
            ? ('Fit the whole page inside the frame', Symbols.info_rounded, PillTone.neutral)
            : _auto
                ? ('Page found · hold steady', Symbols.check_circle_rounded, PillTone.ready)
                : ('Page found — tap to capture', Symbols.check_circle_rounded, PillTone.ready);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_review != null) {
          _retake();
        } else {
          _close();
        }
      },
      child: Scaffold(
        backgroundColor: CameraColors.background,
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(
                label: _replacing != null ? 'Retaking page $_replacing' : 'Page ${_pages.count + 1}',
                flash: _flash,
                onClose: _close,
                onFlash: () => setState(() => _flash = _flash.next),
                simulated: _camera.isSimulated,
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraLayer(camera: _camera),
                    ViewfinderFrame(
                      insets: const EdgeInsets.fromLTRB(0.08, 0.06, 0.08, 0.06),
                      ready: _pageFound,
                      warning: _live.glare,
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 16,
                      child: Center(child: GuidancePill(text: pill, icon: icon, tone: tone)),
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
                              Text('Checking page…',
                                  style: context.text.titleMedium?.copyWith(color: CameraColors.onCamera)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _BottomBar(
                pages: _pages,
                highlighted: _review?.n ?? _replacing,
                auto: _auto,
                analyzing: _analyzing,
                onAuto: () => setState(() => _auto = !_auto),
                onShutter: _review == null ? _snap : null,
                onOpenPage: _openPage,
                onDone: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        bottomSheet: _review == null
            ? null
            : _ReviewPanel(
                review: _review!,
                status: status,
                onRetake: _retake,
                onKeep: _keep,
                onDelete: _delete,
              ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.label,
    required this.flash,
    required this.onClose,
    required this.onFlash,
    required this.simulated,
  });

  final String label;
  final FlashMode flash;
  final VoidCallback onClose;
  final VoidCallback onFlash;
  final bool simulated;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Row(
        children: [
          CameraIconButton(icon: Symbols.close_rounded, tooltip: 'Close camera', onPressed: onClose),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delivery invoice',
                    style: context.text.titleMedium?.copyWith(color: CameraColors.onCamera)),
                Text(label, style: context.text.bodySmall?.copyWith(color: context.colors.outline)),
              ],
            ),
          ),
          if (simulated) const DemoControlsButton(),
          CameraIconButton(
            icon: flash.icon,
            tooltip: flash.label,
            onPressed: onFlash,
            selected: flash == FlashMode.on,
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.pages,
    required this.highlighted,
    required this.auto,
    required this.analyzing,
    required this.onAuto,
    required this.onShutter,
    required this.onOpenPage,
    required this.onDone,
  });

  final InvoicePages pages;
  final int? highlighted;
  final bool auto;
  final bool analyzing;
  final VoidCallback onAuto;
  final VoidCallback? onShutter;
  final ValueChanged<int> onOpenPage;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final status = context.status;
    return ValueListenableBuilder(
      valueListenable: pages,
      builder: (context, list, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (list.isNotEmpty)
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => Semantics(
                    button: true,
                    label: 'Open page ${i + 1}',
                    child: GestureDetector(
                      onTap: () => onOpenPage(i + 1),
                      child: Container(
                        width: 48,
                        decoration: BoxDecoration(
                          borderRadius: Corners.all(Corners.small),
                          border: Border.all(
                            color: highlighted == i + 1 ? status.success : context.colors.outline,
                            width: highlighted == i + 1 ? 2 : 1,
                          ),
                          image: DecorationImage(image: MemoryImage(list[i].jpeg), fit: BoxFit.cover),
                        ),
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          width: double.infinity,
                          color: CameraColors.scrim,
                          child: Text('${i + 1}',
                              textAlign: TextAlign.center,
                              style: context.text.labelSmall?.copyWith(color: CameraColors.onCamera)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onAuto,
                      style: TextButton.styleFrom(
                        foregroundColor: auto ? Colors.black : CameraColors.onCamera,
                        backgroundColor: auto ? CameraColors.onCamera : Colors.transparent,
                      ),
                      icon: Icon(auto ? Symbols.motion_photos_auto_rounded : Symbols.motion_photos_off_rounded),
                      label: const Text('Auto'),
                    ),
                  ),
                ),
                MorphingShutter(onPressed: onShutter, busy: analyzing, semanticLabel: 'Capture page'),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: list.isEmpty
                        ? const SizedBox.shrink()
                        : FilledButton.icon(
                            onPressed: onDone,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                            ),
                            icon: const Icon(Symbols.check_rounded),
                            label: Text('Done · ${list.length}'),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewPanel extends StatelessWidget {
  const _ReviewPanel({
    required this.review,
    required this.status,
    required this.onRetake,
    required this.onKeep,
    required this.onDelete,
  });

  final _Review review;
  final StatusColors status;
  final VoidCallback onRetake;
  final VoidCallback onKeep;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final existing = review.mode == _ReviewMode.existing;
    final title = existing
        ? 'Page ${review.n}'
        : review.sharp
            ? 'Page ${review.n} looks good'
            : 'Retake needed';
    final (icon, color) = !review.sharp
        ? (Symbols.error_rounded, scheme.error)
        : existing
            ? (Symbols.description_rounded, scheme.primary)
            : (Symbols.check_circle_rounded, status.success);

    return DragSheetPanel(
      onDismiss: onRetake,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (review.page != null)
              ClipRRect(
                borderRadius: Corners.all(Corners.large),
                child: SizedBox(
                  height: 140,
                  child: Image.memory(review.page!.jpeg, fit: BoxFit.cover, gaplessPlayback: true),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(icon, color: color, fill: 1),
                const SizedBox(width: 12),
                Text(title, style: context.text.titleLarge),
              ],
            ),
            const SizedBox(height: 8),
            const QualityCheckRow(icon: Symbols.crop_rounded, label: 'Edges', value: 'Auto-cropped'),
            if (review.sharp) ...[
              const QualityCheckRow(icon: Symbols.text_fields_rounded, label: 'Readability', value: 'Text readable'),
              QualityCheckRow(
                icon: Symbols.flare_rounded,
                label: 'Glare',
                value: review.glare ? 'Minor glare' : 'None',
                tone: review.glare ? PillTone.warning : PillTone.ready,
              ),
            ] else
              const QualityCheckRow(
                icon: Symbols.text_fields_rounded,
                label: 'Readability',
                value: 'Blurry · unreadable',
                tone: PillTone.error,
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRetake,
                    icon: const Icon(Symbols.replay_rounded),
                    label: const Text('Retake'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: existing
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: scheme.errorContainer,
                            foregroundColor: scheme.onErrorContainer,
                          ),
                          onPressed: onDelete,
                          icon: const Icon(Symbols.delete_rounded),
                          label: const Text('Delete'),
                        )
                      : FilledButton.icon(
                          onPressed: review.sharp ? onKeep : null,
                          icon: const Icon(Symbols.check_rounded),
                          label: const Text('Keep page'),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
