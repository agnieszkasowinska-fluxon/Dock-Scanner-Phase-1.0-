import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/snack.dart';
import '../../core/theme/color.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../../core/util/dates.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/dialogs.dart';
import '../../core/widgets/masked_photo.dart';
import '../../core/widgets/sheet_panel.dart';
import '../../domain/models.dart';
import '../capture/capture_steps.dart';
import '../session/session_controller.dart';

/// One photo of the item on Review photos: its step, its stored id and, for a
/// step's further photos, the index of the extra (-1 for the first, R-C.73).
typedef _Entry = ({int step, String id, int extra});

/// The key of a photo in `reviewApproved` and `reviewFocus`.
int _keyOf(_Entry e) => e.step * 10 + e.extra + 1;

const _headings = [
  'Barcode/GTIN',
  'Lot & expiration date',
  'Packaging',
  'Ingredients',
  'Nutrition facts',
];
const _listNames = [
  'Barcode/GTIN',
  'LOT & Exp date',
  'Packaging',
  'Ingredients',
  'Nutrition facts',
];

const _waveBlue = Color(0xFFA8C7FA);
const _manyBg = Color(0xFF062E6F);
const _motion = Duration(milliseconds: 350);

List<_Entry> _entriesOf(InProgressItem draft) {
  final entries = <_Entry>[];
  for (var i = 0; i < draft.photoIds.length; i++) {
    final id = draft.photoIds[i];
    if (id != null) {
      entries.add((step: i, id: id, extra: -1));
    } else if (draft.noneSteps.contains(i + 1)) {
      // A step reported as not existing has no photo, but is reviewed (R-C.123).
      entries.add((step: i, id: '', extra: -1));
    }
    final more = draft.extraPhotos[i + 1] ?? const <String>[];
    for (var k = 0; k < more.length; k++) {
      entries.add((step: i, id: more[k], extra: k));
    }
  }
  return entries;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// A step reported as not existing: no photo.
bool _isNone(_Entry e) => e.id.isEmpty;

/// Review photos as one scrolling page of photo cards (Group B) instead of one
/// photo per page (Group A and before a group is picked), R-C.116, R-S.30.
class ReviewScrollNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(studyGroupProvider) == StudyGroup.b;
}

final reviewScrollLayoutProvider = NotifierProvider<ReviewScrollNotifier, bool>(
  ReviewScrollNotifier.new,
);

/// Review photos: the item's photos one by one, each marked **Good** or
/// retaken, then a list of all of them and the way on to the tag (spec 02
/// R-C.89, Figma 837:49770, 837:49977, 837:49736).
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  late final PageController _pager;
  Timer? _advance;
  int _page = 0;

  /// How many photos there were at the last build, to stay on the list when a
  /// photo is deleted or brought back there (R-C.91).
  int _lastCount = -1;

  /// "Are you adding many identical items?" on the last page (R-C.89).
  bool _many = false;

  /// The photo the scrolling layout opens on, kept after the session clears
  /// its focus (R-C.116).
  int? _scrollFocus;

  /// A photo opens full screen, to look at closely and zoom (R-C.116).
  Future<void> _openViewer(_Entry e, String title, String counter) {
    if (_isNone(e)) return _previewNone(e.step);
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PhotoViewer(id: e.id, title: title, counter: counter),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final st = ref.read(sessionProvider);
    final entries = _entriesOf(st.draft!);
    _many = st.draft!.many;
    final focus = st.reviewFocus;
    var start = entries.indexWhere((e) => _keyOf(e) == focus);
    if (start < 0) {
      start = entries.indexWhere((e) => !st.reviewApproved.contains(_keyOf(e)));
    }
    if (start < 0) start = entries.length; // every photo is approved: the list
    _page = start;
    _pager = PageController(initialPage: start);
    _scrollFocus = focus;
    if (focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(sessionProvider.notifier).clearReviewFocus();
      });
    }
  }

  @override
  void dispose() {
    _advance?.cancel();
    _pager.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (!_pager.hasClients) return;
    _pager.animateToPage(
      page,
      duration: _motion,
      curve: Curves.easeInOutCubicEmphasized,
    );
  }

  /// Swipe left on a row of the list: delete the photo (R-C.91). The only photo
  /// of a step opens that step's camera; any other goes at once with an Undo.
  Future<void> _delete(_Entry e) async {
    final session = ref.read(sessionProvider.notifier);
    final repo = ref.read(repositoryProvider);
    final draft = ref.read(sessionProvider).draft!;
    final n = e.step + 1;
    final ids = <String>[
      if (draft.photoIds[e.step] != null) draft.photoIds[e.step]!,
      ...?draft.extraPhotos[n],
    ];
    final index = e.extra + 1;
    if (index < 0 || index >= ids.length) return;
    final rest = [...ids]..removeAt(index);
    final photos = [...draft.photoIds];
    photos[e.step] = rest.isEmpty ? null : rest.first;
    final extras = {...draft.extraPhotos};
    if (rest.length > 1) {
      extras[n] = rest.sublist(1);
    } else {
      extras.remove(n);
    }
    final reused = draft.photosReused && n >= 2;
    Future<void> removeFile() async {
      PhotoCache.remove(e.id);
      if (!reused && !e.id.startsWith('asset:')) {
        await repo.deletePhotos([e.id]);
      }
    }

    session.forgetReviewApproval(e.step, left: rest.length);
    await session.updateDraft(
      draft.copyWith(photoIds: photos, extraPhotos: extras),
    );
    if (rest.isEmpty) {
      await removeFile();
      session.retakePhoto(n);
      return;
    }
    var undone = false;
    Timer(const Duration(seconds: 5), () {
      if (!undone) removeFile();
    });
    showAppSnack(
      'Photo deleted',
      actionLabel: 'Undo',
      duration: const Duration(seconds: 4),
      onAction: () {
        undone = true;
        session.forgetReviewApproval(e.step, left: ids.length);
        session.updateDraft(draft);
      },
    );
  }

  /// Good: the photo is approved and the pages move on to the next one that
  /// still needs a look, or to the list when all are approved (R-C.89).
  void _good(List<_Entry> entries) {
    if (_page >= entries.length) return;
    final session = ref.read(sessionProvider.notifier);
    session.approveReviewPhoto(_keyOf(entries[_page]));
    _advance?.cancel();
    final from = _page;
    _advance = Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      final approved = ref.read(sessionProvider).reviewApproved;
      for (var k = 1; k <= entries.length; k++) {
        final j = (from + k) % entries.length;
        if (!approved.contains(_keyOf(entries[j]))) {
          _goTo(j);
          return;
        }
      }
      _goTo(entries.length);
    });
  }

  /// A step reported as not existing opens a sheet that says so and lets the
  /// user change the answer: take a picture after all, or keep it (R-C.123).
  Future<void> _previewNone(int step) async {
    if (!mounted) return;
    final session = ref.read(sessionProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x80000000),
      builder: (context) {
        final mq = MediaQuery.of(context);
        return DragSheetPanel(
          onDismiss: () => Navigator.pop(context),
          color: CameraColors.bar,
          handleColor: CameraColors.handle,
          handleWidth: 50,
          handleMargin: 8,
          radius: Corners.extraLargeIncreased,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + mq.padding.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReviewHeading(
                  icon: Symbols.block_rounded,
                  color: CameraColors.onSurfaceVariant,
                  title: noneTitle(step + 1),
                  badgeColor: CameraColors.surfaceContainerHighest,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  child: Text(
                    '${noneText(step + 1)} If it is there after all, take a picture of it.',
                    style: CaptureType.bodyLarge.copyWith(color: CameraColors.onSurfaceVariant),
                  ),
                ),
                ReviewActions(
                  onRetake: () {
                    Navigator.pop(context);
                    session.retakePhoto(step + 1);
                  },
                  onNext: () => Navigator.pop(context),
                  nextLabel: 'Keep',
                  nextIcon: Symbols.check_rounded,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A photo from the list opens in a bottom sheet (R-C.68), as in Figma
  /// 871:56305: "Step 2 • Lot & exp date", the picture as a 372 px square cut to
  /// the camera's mask, then replay and Save.
  Future<void> _preview(String id, int step, {int extra = -1}) async {
    if (!mounted) return;
    final info = captureSteps[step];
    final insets = info.frameFor(ref.read(cameraAltLayoutProvider));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x80000000),
      builder: (context) {
        final mq = MediaQuery.of(context);
        return DragSheetPanel(
          onDismiss: () => Navigator.pop(context),
          color: CameraColors.bar,
          handleColor: CameraColors.handle,
          handleWidth: 50,
          handleMargin: 8,
          radius: Corners.extraLargeIncreased,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + mq.padding.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Figma has no close X here: the sheet goes down by dragging.
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Step ${info.n} \u2022 ${info.short}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CaptureType.headlineMedium.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: mq.size.height * 0.5),
                  child: SquareFrame(
                    child: MaskedPhoto(id: id, insets: insets, cacheWidth: 900),
                  ),
                ),
                const SizedBox(height: 12),
                // Replay shoots this photo again; Save keeps it (R-C.69).
                ReviewActions(
                  onRetake: () {
                    Navigator.pop(context);
                    ref
                        .read(sessionProvider.notifier)
                        .retakePhoto(step + 1, extra: extra >= 0 ? extra : null);
                  },
                  onNext: () => Navigator.pop(context),
                  nextLabel: 'Save',
                  nextIcon: Symbols.check_rounded,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(sessionProvider.select((s) => s.draft));
    if (draft == null) return const SizedBox.shrink();
    final approved = ref.watch(sessionProvider.select((s) => s.reviewApproved));
    final session = ref.read(sessionProvider.notifier);
    final entries = _entriesOf(draft);
    final n = entries.length;
    final allApproved = entries.every((e) => approved.contains(_keyOf(e)));
    // The list page exists once every photo has been approved.
    final pages = allApproved ? n + 1 : n;
    // A photo deleted (or brought back) on the list leaves the user on the list.
    if (_lastCount >= 0 && n != _lastCount && _page >= _lastCount) {
      _page = n;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pager.hasClients) _pager.jumpToPage(n);
      });
    }
    _lastCount = n;
    final onList = _page >= n;
    final progress = n == 0 || onList ? 1.0 : _page / n;
    final alt = ref.read(cameraAltLayoutProvider);

    String headingOf(_Entry e) => _isNone(e)
        ? noneTitle(e.step + 1)
        : e.extra >= 0
        ? '${_headings[e.step]} • photo ${e.extra + 2}'
        : _headings[e.step];

    final scroll = ref.watch(reviewScrollLayoutProvider);
    final topBar = CaptureTopBar(
      title: 'Review Photos',
      onClose: () async {
        if (await confirmLeaveReview(context)) await session.discardItem();
      },
      closeTooltip: 'Exit camera',
    );

    if (scroll) {
      return Scaffold(
        backgroundColor: CameraColors.surface,
        body: Column(
          children: [
            topBar,
            Expanded(
              child: _ScrollReviewBody(
                draft: draft,
                entries: entries,
                approved: approved,
                many: _many,
                onMany: (v) => setState(() => _many = v),
                focusKey: ref.read(sessionProvider).reviewFocus ?? _scrollFocus,
                po: ref.watch(sessionProvider.select((x) => x.batch?.po ?? '')),
                onOpen: _openViewer,
                onRetake: (e) => session.retakePhoto(
                  e.step + 1,
                  extra: e.extra >= 0 ? e.extra : null,
                ),
                onDelete: _delete,
                onAssign: () => session.goToTag(many: _many),
              ),
            ),
          ],
        ),
      );
    }

    // Group C: the photos were approved one by one as they were taken, so the
    // review is only the summary of Group A's last page (R-C.124).
    if (ref.watch(studyGroupProvider) == StudyGroup.c) {
      return Scaffold(
        backgroundColor: CameraColors.surface,
        body: Column(
          children: [
            topBar,
            Expanded(
              child: _ApprovedPage(
                draft: draft,
                entries: entries,
                many: _many,
                onMany: (v) => setState(() => _many = v),
                summaryOnly: true,
                onOpen: (e) => _isNone(e)
                    ? _previewNone(e.step)
                    : _preview(e.id, e.step, extra: e.extra),
                onDelete: _delete,
              ),
            ),
            _Panel(
              child: _ReadyContent(
                po: ref.watch(sessionProvider.select((x) => x.batch?.po ?? '')),
                draft: draft,
                many: _many,
                onMany: (v) => setState(() => _many = v),
                onAssign: () => session.goToTag(many: _many),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: CameraColors.surface,
      body: Column(
        children: [
          topBar,
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: onList
                        ? 'All photos approved'
                        : 'Photo ${_page + 1} of $n',
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: progress),
                      duration: _motion,
                      curve: Curves.easeInOutCubicEmphasized,
                      builder: (context, p, _) => SizedBox(
                        height: 12,
                        child: CustomPaint(painter: _WavePainter(p)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                if (onList)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 560),
                    curve: const Interval(0.36, 1, curve: Curves.easeOutCubic),
                    builder: (context, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 6 * (1 - t)),
                        child: child,
                      ),
                    ),
                    child: Text(
                      'Done',
                      style: CaptureType.titleSmall.copyWith(
                        color: CameraColors.onSurfaceVariant,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  )
                else
                  Text(
                    '${_two(_page + 1)} / ${_two(n)}',
                    style: CaptureType.titleSmall.copyWith(
                      color: CameraColors.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
          ),
          AnimatedSize(
            duration: _motion,
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            child: onList || n == 0
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        headingOf(entries[_page.clamp(0, n - 1)]),
                        style: CaptureType.titleLarge.copyWith(
                          color: CameraColors.rowText,
                        ),
                      ),
                    ),
                  ),
          ),
          Expanded(
            child: ScrollConfiguration(
              // A mouse or trackpad drags too (web and the emulator).
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: PageView.builder(
                controller: _pager,
                itemCount: pages,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  if (i >= n) {
                    return _ApprovedPage(
                      draft: draft,
                      entries: entries,
                      many: _many,
                      onMany: (v) => setState(() => _many = v),
                      onOpen: (e) => _isNone(e)
                          ? _previewNone(e.step)
                          : _preview(e.id, e.step, extra: e.extra),
                      onDelete: _delete,
                    );
                  }
                  final e = entries[i];
                  if (_isNone(e)) {
                    return _NonePage(step: e.step, approved: approved.contains(_keyOf(e)));
                  }
                  return _PhotoPage(
                    question: reviewQuestion(e.step + 1),
                    id: e.id,
                    insets: captureSteps[e.step].frameFor(alt),
                    label: headingOf(e),
                    gtin: e.step == 0 && e.extra < 0
                        ? (draft.gtin ?? '')
                        : null,
                    onOpen: () => _preview(e.id, e.step, extra: e.extra),
                    approved: approved.contains(_keyOf(e)),
                    // The second, third... photo of a step can be deleted.
                    onDelete: e.extra >= 0 ? () => _delete(e) : null,
                  );
                },
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: onList
                ? _ListActions(
                    key: const ValueKey('list'),
                    many: _many,
                    onBack: n == 0 ? null : () => _goTo(n - 1),
                    onAssign: () => session.goToTag(many: _many),
                  )
                : _PhotoActions(
                    key: const ValueKey('photo'),
                    none: n > 0 && _isNone(entries[_page.clamp(0, n - 1)]),
                    onRetake: n == 0
                        ? null
                        : () {
                            final e = entries[_page];
                            session.retakePhoto(
                              e.step + 1,
                              extra: e.extra >= 0 ? e.extra : null,
                            );
                          },
                    onGood: n == 0 ? null : () => _good(entries),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The crossed-out icon, the name and the words for a step reported as not
/// existing, in the colours of a photo card (R-C.123).
class _NoneBody extends StatelessWidget {
  const _NoneBody({required this.step, this.approved = false});

  /// 0-based step.
  final int step;
  final bool approved;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(28, 40, 28, 40),
          decoration: BoxDecoration(
            color: CameraColors.surfaceContainerHigh,
            borderRadius: Corners.all(Corners.extraLarge),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CrossedIcon(captureSteps[step].icon, size: 72),
              const SizedBox(height: 20),
              Text(
                noneTitle(step + 1),
                textAlign: TextAlign.center,
                style: CaptureType.titleLarge.copyWith(color: CameraColors.rowText),
              ),
              const SizedBox(height: 8),
              Text(
                noneText(step + 1),
                textAlign: TextAlign.center,
                style: CaptureType.bodyLarge.copyWith(color: CameraColors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (approved)
          const Positioned(
            top: 20,
            right: 20,
            child: _CheckBadge(key: ValueKey('approved')),
          ),
      ],
    );
  }
}

/// A step reported as not existing, as a page of the paged review.
class _NonePage extends StatelessWidget {
  const _NonePage({required this.step, required this.approved});

  final int step;
  final bool approved;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Is it right that this is missing?',
            style: CaptureType.titleMedium.copyWith(color: CameraColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _NoneBody(step: step, approved: approved),
        ],
      ),
    );
  }
}

/// The wavy progress line (Figma 837:49977): a wave over the part that is
/// done, a flat track after it with a dot at the end. Flat once complete.
class _WavePainter extends CustomPainter {
  _WavePainter(this.p);
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w = size.width;
    const x0 = 2.0;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final active = p > 0.004;
    final end = x0 + (w - x0 - 2) * p.clamp(0.0, 1.0);
    final trackFrom = active ? end + 8 : x0;
    if (trackFrom < w - 4) {
      canvas.drawLine(
        Offset(trackFrom, cy),
        Offset(w - 2, cy),
        line
          ..color = active
              ? CameraColors.surfaceContainerHighest
              : const Color(0xFF444746),
      );
      canvas.drawCircle(Offset(w - 2, cy), 2, Paint()..color = _waveBlue);
    }
    if (active) {
      final amp = p >= 0.999 ? 0.0 : 3.0;
      final path = Path()..moveTo(x0, cy);
      for (var x = x0; x <= end; x += 2) {
        path.lineTo(x, cy - amp * math.sin(2 * math.pi * (x - x0) / 40));
      }
      path.lineTo(end, cy - amp * math.sin(2 * math.pi * (end - x0) / 40));
      canvas.drawPath(path, line..color = _waveBlue);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.p != p;
}

/// One photo with the question under the heading (Figma 837:49770): the
/// photo in a rounded card, the GTIN read from it under it on step 1.
class _PhotoPage extends StatelessWidget {
  const _PhotoPage({
    required this.question,
    required this.id,
    required this.insets,
    required this.label,
    required this.onOpen,
    required this.approved,
    this.onDelete,
    this.gtin,
  });

  final bool approved;
  final VoidCallback? onDelete;
  final String question;
  final String id;
  final EdgeInsets insets;
  final String label;
  final String? gtin;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            question,
            style: CaptureType.titleMedium.copyWith(
              color: CameraColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: Corners.all(Corners.extraLarge),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Semantics(
                    button: true,
                    label: 'Open $label photo',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpen,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const ColoredBox(color: CameraColors.tile),
                          MaskedPhoto(
                            id: id,
                            insets: insets,
                            cacheWidth: 900,
                            wholeOverBlur: true,
                          ),
                          if (approved)
                            const Positioned(
                              top: 24,
                              right: 24,
                              child: _CheckBadge(key: ValueKey('approved')),
                            ),
                          if (onDelete != null)
                            Positioned(
                              bottom: 16,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Tooltip(
                                  message: 'Delete $label photo',
                                  child: Semantics(
                                    button: true,
                                    label: 'Delete $label photo',
                                    excludeSemantics: true,
                                    child: Material(
                                      color: CameraColors.surfaceContainer,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        customBorder: const CircleBorder(),
                                        onTap: onDelete,
                                        child: const SizedBox(
                                          width: 56,
                                          height: 56,
                                          child: Icon(
                                            Symbols.delete_rounded,
                                            size: 24,
                                            color:
                                                CameraColors.onSurfaceVariant,
                                          ),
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
                if (gtin != null)
                  Container(
                    width: double.infinity,
                    color: CameraColors.surfaceContainerHigh,
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'GTIN / UPC',
                            style: CaptureType.titleSmall.copyWith(
                              color: CameraColors.onSurfaceVariant,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            gtin!.isEmpty ? '—' : gtin!,
                            textAlign: TextAlign.right,
                            style: CaptureType.titleSmall.copyWith(
                              color: CameraColors.rowText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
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

/// The green check that appears when a photo is approved (prototype "Review
/// Photos - checklist", R-C.96): the badge pops in with a little overshoot, the
/// tick draws itself and a ring spreads out and fades.
class _CheckBadge extends StatefulWidget {
  const _CheckBadge({super.key});

  @override
  State<_CheckBadge> createState() => _CheckBadgeState();
}

class _CheckBadgeState extends State<_CheckBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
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
    return Semantics(
      label: 'Photo approved',
      child: SizedBox(
        width: 24,
        height: 24,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final pop = Curves.easeOutBack.transform(
              Interval(0, 0.46).transform(_c.value),
            );
            final tick = Curves.easeOutCubic.transform(
              Interval(0.3, 0.6).transform(_c.value),
            );
            final ring = Interval(
              0.18,
              0.88,
              curve: Curves.easeOutCubic,
            ).transform(_c.value);
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (ring > 0 && ring < 1)
                  Opacity(
                    opacity: 0.9 * (1 - ring),
                    child: Transform.scale(
                      scale: 1 + 1.2 * ring,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: CameraColors.checkOk,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.scale(
                  scale: pop,
                  child: CustomPaint(
                    size: const Size(24, 24),
                    painter: _TickPainter(tick),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width / 2,
      Paint()..color = CameraColors.checkOk,
    );
    final k = size.width / 24;
    final path = Path()
      ..moveTo(6.8 * k, 12.3 * k)
      ..lineTo(10.2 * k, 15.7 * k)
      ..lineTo(17.2 * k, 8.7 * k);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF1B1B1B),
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.t != t;
}

/// The last page: all photos approved, the list of them and the question about
/// many identical items (Figma 837:49736).
class _ApprovedPage extends StatelessWidget {
  const _ApprovedPage({
    required this.draft,
    required this.entries,
    required this.many,
    required this.onMany,
    required this.onOpen,
    required this.onDelete,
    this.summaryOnly = false,
  });

  /// Group C: the page is the whole review, so it does not say "swipe back".
  final bool summaryOnly;
  final ValueChanged<_Entry> onDelete;
  final InProgressItem draft;
  final List<_Entry> entries;
  final bool many;
  final ValueChanged<bool> onMany;
  final ValueChanged<_Entry> onOpen;

  String _subtitle(_Entry e) {
    if (_isNone(e)) return 'Not on the package';
    if (e.extra >= 0) return 'Visual check';
    switch (e.step) {
      case 0:
        return 'GTIN ${(draft.gtin ?? '').isEmpty ? '—' : draft.gtin}';
      case 1:
        final date = parseBestBy(draft.bestBy ?? '');
        final exp = date == null
            ? (draft.bestBy ?? '')
            : formatDeliveryDate(date);
        final lot = draft.noLot ? 'No lot number' : 'LOT ${draft.lot ?? '—'}';
        return draft.noBestBy || exp.isEmpty ? lot : '$lot · EXP $exp';
      default:
        return 'Visual check';
    }
  }

  @override
  Widget build(BuildContext context) {
    // With no lot number there is no step 2 photo; the date still shows.
    final dateOnly =
        draft.photoIds[1] == null &&
        draft.noLot &&
        (draft.bestBy ?? '').isNotEmpty;
    final date = parseBestBy(draft.bestBy ?? '');
    return ListView(
      padding: summaryOnly
          ? const EdgeInsets.fromLTRB(0, 4, 0, 16)
          : const EdgeInsets.fromLTRB(4, 12, 4, 16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          // Group C has no card around the list (Figma 1207:13562).
          decoration: summaryOnly
              ? null
              : BoxDecoration(
                  color: CameraColors.surfaceContainerHigh,
                  borderRadius: Corners.all(Corners.extraLarge),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'All photos approved',
                style: CaptureType.titleLarge.copyWith(
                  color: CameraColors.rowText,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                summaryOnly
                    ? 'Tap a photo to look at it again, then assign a tag.'
                    : 'Swipe back to check any photo, then assign a tag.',
                style: CaptureType.titleSmall.copyWith(
                  color: CameraColors.onSurfaceVariant,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < entries.length; i++) ...[
                _Arrive(
                  delay: Duration(milliseconds: 120 + i * 60),
                  builder: (context, pop) => Dismissible(
                    key: ValueKey('row-${entries[i].step}-${entries[i].extra}-${entries[i].id}'),
                    direction: _isNone(entries[i]) ? DismissDirection.none : DismissDirection.endToStart,
                    onDismissed: (_) => onDelete(entries[i]),
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8C1D18),
                        borderRadius: Corners.all(Corners.small),
                      ),
                      child: const Icon(
                        Symbols.delete_rounded,
                        size: 24,
                        color: Colors.white,
                      ),
                    ),
                    child: _ListRow(
                      entry: entries[i],
                      title: _isNone(entries[i])
                          ? noneTitle(entries[i].step + 1)
                          : entries[i].extra >= 0
                          ? '${_listNames[entries[i].step]} ${entries[i].extra + 2}'
                          : _listNames[entries[i].step],
                      subtitle: _subtitle(entries[i]),
                      onTap: () => onOpen(entries[i]),
                      pop: pop,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
              ],
              if (dateOnly)
                _Arrive(
                  delay: Duration(milliseconds: 120 + entries.length * 60),
                  builder: (context, pop) => _ListRow(
                    title: 'Expiration date',
                    subtitle:
                        'EXP ${date == null ? draft.bestBy : formatDeliveryDate(date)}',
                    pop: pop,
                  ),
                ),
            ],
          ),
        ),
        // Group C asks about more items in its bottom panel instead.
        if (!summaryOnly) ...[
          const SizedBox(height: 4),
          _Arrive(
            delay: Duration(milliseconds: 120 + (entries.length + 1) * 60),
            builder: (context, pop) => _ManyCard(value: many, onChanged: onMany),
          ),
        ],
      ],
    );
  }
}

/// Something on the last page arriving (prototype "Review Photos - good / bad"):
/// after [delay] it fades in while rising 16 px (420 ms, decelerating), and
/// [builder] gets a spring that starts a little later for its check to pop.
class _Arrive extends StatefulWidget {
  const _Arrive({required this.delay, required this.builder});
  final Duration delay;
  final Widget Function(BuildContext context, Animation<double> pop) builder;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> with SingleTickerProviderStateMixin {
  static const _enter = 420;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.delay.inMilliseconds + _enter + 300,
    ),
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
    final total = _c.duration!.inMilliseconds.toDouble();
    final d = widget.delay.inMilliseconds / total;
    final enter = CurvedAnimation(
      parent: _c,
      curve: Interval(
        d,
        (d + _enter / total).clamp(0.0, 1.0),
        curve: const Cubic(0.2, 0, 0, 1),
      ),
    );
    final pop = CurvedAnimation(
      parent: _c,
      curve: Interval(
        (d + 0.25 * _enter / total).clamp(0.0, 1.0),
        1.0,
        curve: Curves.easeOutBack,
      ),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Opacity(
        opacity: enter.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - enter.value)),
          child: child,
        ),
      ),
      child: widget.builder(context, pop),
    );
  }
}

/// One approved photo in the list: thumbnail, name, what was read, a check.
class _ListRow extends ConsumerWidget {
  const _ListRow({
    this.entry,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.pop,
  });

  /// 0 to 1 spring for the check, once the row has arrived.
  final Animation<double>? pop;
  final _Entry? entry;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    return Semantics(
      button: onTap != null,
      label: e == null ? null : 'Open $title photo',
      child: Material(
        color: CameraColors.surfaceContainerHighest,
        borderRadius: Corners.all(Corners.small),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF444746)),
                      borderRadius: Corners.all(5.6),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: e == null
                        ? const Icon(
                            Symbols.event_rounded,
                            size: 24,
                            color: CameraColors.onSurfaceVariant,
                          )
                        : e.id.isEmpty
                        ? Center(child: CrossedIcon(captureSteps[e.step].icon, size: 24))
                        : MaskedPhoto(
                            id: e.id,
                            insets: captureSteps[e.step].frameFor(
                              ref.read(cameraAltLayoutProvider),
                            ),
                            cacheWidth: 300,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: CaptureType.bodyLarge.copyWith(
                            color: CameraColors.rowText,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CaptureType.titleSmall.copyWith(
                            color: CameraColors.onSurfaceVariant,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ScaleTransition(
                    scale: pop ?? const AlwaysStoppedAnimation(1.0),
                    child: const Icon(
                      Symbols.check_rounded,
                      size: 20,
                      color: CameraColors.rowText,
                    ),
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

/// "Are you adding many identical items?" with its checkbox (Figma 837:49754).
class _ManyCard extends StatelessWidget {
  const _ManyCard({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      checked: value,
      label: 'Are you adding many identical items?',
      excludeSemantics: true,
      onTap: () => onChanged(!value),
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: ClipRRect(
          borderRadius: Corners.all(Corners.extraLarge),
          child: Container(
            color: _manyBg,
            padding: const EdgeInsets.all(20),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The soft blue shape of the design, behind the content.
                Positioned(
                  left: -40,
                  top: -90,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: const BoxDecoration(
                      color: Color(0x660B57D0),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: CameraColors.primaryContainer,
                        borderRadius: Corners.all(40),
                      ),
                      child: const Icon(
                        Symbols.box_add_rounded,
                        size: 24,
                        color: CameraColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Are you adding many identical items?',
                        style: CaptureType.titleLarge.copyWith(
                          color: CameraColors.rowText,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: IgnorePointer(
                        child: Checkbox(
                          value: value,
                          onChanged: (_) {},
                          side: const BorderSide(
                            color: CameraColors.onSurfaceVariant,
                            width: 2,
                          ),
                          activeColor: CameraColors.primaryContainer,
                          checkColor: CameraColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel under a photo: Retake and Good (Figma 837:49792).
class _PhotoActions extends StatelessWidget {
  const _PhotoActions({
    super.key,
    required this.onRetake,
    required this.onGood,
    this.none = false,
  });
  final VoidCallback? onRetake;
  final VoidCallback? onGood;

  /// The step was reported as not existing: Retake becomes Take a picture.
  final bool none;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          Expanded(
            child: _BigButton(
              icon: none ? Symbols.photo_camera_rounded : Symbols.replay_rounded,
              label: none ? 'Add' : 'Retake',
              color: CameraColors.surfaceContainerHighest,
              onTap: onRetake,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _BigButton(
              icon: Symbols.check_rounded,
              label: 'Good',
              color: CameraColors.primary,
              onTap: onGood,
            ),
          ),
        ],
      ),
    );
  }
}

/// The panel under the list: back to the photos, and Assign tag(s)
/// (Figma 837:49768).
class _ListActions extends StatelessWidget {
  const _ListActions({
    super.key,
    required this.many,
    required this.onBack,
    required this.onAssign,
  });
  final bool many;
  final VoidCallback? onBack;

  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Row(
        children: [
          ...[
          Tooltip(
            message: 'Back to the photos',
            child: Semantics(
              button: true,
              label: 'Back to the photos',
              excludeSemantics: true,
              child: Material(
                color: CameraColors.surfaceContainerHighest,
                borderRadius: Corners.all(Corners.extraLarge),
                child: InkWell(
                  borderRadius: Corners.all(Corners.extraLarge),
                  onTap: onBack,
                  child: const SizedBox(
                    width: 96,
                    height: 96,
                    child: Icon(
                      Symbols.arrow_back_rounded,
                      size: 32,
                      color: CameraColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          ],
          Expanded(
            child: _BigButton(
              icon: Symbols.qr_code_2_rounded,
              label: many ? 'Assign tags' : 'Assign tag',
              color: CameraColors.primary,
              radius: 100,
              onTap: onAssign,
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: CameraColors.surfaceContainer,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Corners.extraLargeIncreased),
        ),
      ),
      child: child,
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.radius = 28,
  });
  final IconData icon;
  final String label;
  final Color color;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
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
                  style: designText(
                    24,
                    32,
                    400,
                  ).copyWith(color: CameraColors.rowText),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A stored photo by id. Ids starting with `asset:` are bundled sample
/// photos (seeded CafeOps history).
class StoredPhotoImage extends ConsumerWidget {
  const StoredPhotoImage({
    super.key,
    required this.id,
    this.cacheWidth,
    this.fit = BoxFit.cover,
  });
  final String id;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id.startsWith('asset:')) {
      return Image.asset(
        id.substring(6),
        fit: fit,
        cacheWidth: cacheWidth,
      );
    }
    return FutureBuilder<StoredPhoto?>(
      future: ref.read(repositoryProvider).getPhoto(id),
      builder: (context, snap) => snap.data == null
          ? const SizedBox.shrink()
          : Image.memory(
              snap.data!.jpeg,
              fit: fit,
              cacheWidth: cacheWidth,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}


/// Review photos as one scrolling page (R-C.116, R-C.122; Figma 1136:88089,
/// 1135:87872, 1136:87981, 1155:100025): a card for every photo, one per screen,
/// that snaps into place. The panel at the bottom has Retake and a blue
/// Correct; Correct approves the photo and moves on, and on the last photo it
/// opens the drawer with the item's options and Assign tag.
class _ScrollReviewBody extends ConsumerStatefulWidget {
  const _ScrollReviewBody({
    required this.draft,
    required this.entries,
    required this.approved,
    required this.many,
    required this.onMany,
    required this.focusKey,
    required this.po,
    required this.onOpen,
    required this.onRetake,
    required this.onDelete,
    required this.onAssign,
  });

  final InProgressItem draft;
  final List<_Entry> entries;
  final Set<int> approved;
  final bool many;
  final ValueChanged<bool> onMany;
  final int? focusKey;
  final String po;
  final Future<void> Function(_Entry e, String title, String counter) onOpen;
  final ValueChanged<_Entry> onRetake;
  final ValueChanged<_Entry> onDelete;
  final VoidCallback onAssign;

  @override
  ConsumerState<_ScrollReviewBody> createState() => _ScrollReviewBodyState();
}

const _scrollHeadings = [
  'Barcode',
  'Lot & expiration date',
  'Packaging',
  'Ingredients',
  'Nutrition',
];
const _scrollQuestions = [
  'Is the barcode correct and readable?',
  'Is the lot code and expiration date readable?',
  'Is the whole packaging visible?',
  'Is the ingredients list readable?',
  'Are the nutrition facts readable?',
];

String _scrollHeading(_Entry e) => _isNone(e)
    ? noneTitle(e.step + 1)
    : e.extra >= 0
    ? '${_scrollHeadings[e.step]} • photo ${e.extra + 2}'
    : _scrollHeadings[e.step];

class _ScrollReviewBodyState extends ConsumerState<_ScrollReviewBody>
    with SingleTickerProviderStateMixin {
  late final PageController _pager;
  int _page = 0;

  /// The drawer with the item's options, open after Correct on the last photo.
  bool _drawer = false;

  /// The first card arrives from the bottom, fading in (R-C.121).
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _enter.value = 1;
    } else {
      _enter.forward();
    }
  }

  @override
  void initState() {
    super.initState();
    final focus = widget.focusKey;
    final i = focus == null ? -1 : widget.entries.indexWhere((e) => _keyOf(e) == focus);
    _page = i < 0 ? 0 : i;
    _pager = PageController(initialPage: _page);
  }

  @override
  void didUpdateWidget(covariant _ScrollReviewBody old) {
    super.didUpdateWidget(old);
    final n = widget.entries.length;
    if (n > 0 && _page >= n) {
      _page = n - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pager.hasClients) _pager.jumpToPage(_page);
      });
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _pager.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (!_pager.hasClients) return;
    _pager.animateToPage(
      page,
      duration: _motion,
      curve: Curves.easeInOutCubicEmphasized,
    );
  }

  /// Correct: the photo is approved (a green check on it) and the page moves
  /// to the next photo. On the last photo the drawer opens, once every photo
  /// is approved; if one was skipped the page goes back to it (R-C.122).
  void _correct() {
    final entries = widget.entries;
    if (_page >= entries.length) return;
    final session = ref.read(sessionProvider.notifier);
    session.approveReviewPhoto(_keyOf(entries[_page]));
    final approved = ref.read(sessionProvider).reviewApproved;
    final from = _page;
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      if (from < entries.length - 1) {
        _goTo(from + 1);
        return;
      }
      final missing = entries.indexWhere((e) => !approved.contains(_keyOf(e)));
      if (missing >= 0) {
        _goTo(missing);
      } else {
        setState(() => _drawer = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final n = entries.length;
    final atEnd = n > 0 && _page >= n - 1;
    final progress = n == 0 || atEnd ? 1.0 : _page / n;
    final alt = ref.read(cameraAltLayoutProvider);
    final current = n == 0 ? null : entries[_page.clamp(0, n - 1)];
    final bottom = MediaQuery.of(context).padding.bottom;
    final countStyle = CaptureType.titleSmall.copyWith(
      color: CameraColors.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      label: atEnd ? 'Last photo' : 'Photo ${_page + 1} of $n',
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: progress),
                        duration: _motion,
                        curve: Curves.easeInOutCubicEmphasized,
                        builder: (context, p, _) => SizedBox(
                          height: 12,
                          child: CustomPaint(painter: _WavePainter(p)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(atEnd ? 'Done' : '${_two(math.min(_page + 1, n))} / ${_two(n)}', style: countStyle),
                ],
              ),
            ),
            if (current != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    _scrollHeading(current),
                    style: CaptureType.titleLarge.copyWith(color: CameraColors.rowText),
                  ),
                ),
              ),
            Expanded(
              child: AnimatedBuilder(
                animation: _enter,
                builder: (context, child) {
                  final t = Curves.easeOutCubic.transform(_enter.value);
                  return Opacity(
                    opacity: t,
                    child: Transform.translate(offset: Offset(0, 90 * (1 - t)), child: child),
                  );
                },
                child: ScrollConfiguration(
                  // A mouse or trackpad drags too (web and the emulator).
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                    },
                  ),
                  // One photo per screen: the page snaps to the next card.
                  child: PageView.builder(
                    controller: _pager,
                    scrollDirection: Axis.vertical,
                    itemCount: n,
                    onPageChanged: (i) => setState(() {
                      _page = i;
                      _drawer = false;
                    }),
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      if (_isNone(e)) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(20, 8, 20, 136 + bottom),
                          child: Center(
                            child: SingleChildScrollView(
                              child: _NoneBody(
                                step: e.step,
                                approved: widget.approved.contains(_keyOf(e)),
                              ),
                            ),
                          ),
                        );
                      }
                      return Padding(
                        padding: EdgeInsets.fromLTRB(20, 8, 20, 136 + bottom),
                        child: Center(
                          child: SingleChildScrollView(
                            child: _ScrollCard(
                              question: _scrollQuestions[e.step],
                              label: _scrollHeading(e),
                              id: e.id,
                              insets: captureSteps[e.step].frameFor(alt),
                              gtin: e.step == 0 && e.extra < 0 ? (widget.draft.gtin ?? '') : null,
                              approved: widget.approved.contains(_keyOf(e)),
                              onOpen: () => widget.onOpen(e, _scrollHeading(e), '${_two(i + 1)} / ${_two(n)}'),
                              // The trash deletes this photo (R-C.85, R-C.91).
                              onDelete: () => widget.onDelete(e),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _Panel(
            child: AnimatedSize(
              duration: _motion,
              curve: Curves.easeInOutCubicEmphasized,
              alignment: Alignment.bottomCenter,
              child: _drawer ? _drawerContent() : _correctRow(),
            ),
          ),
        ),
      ],
    );
  }

  /// Retake this photo (small grey button) and the blue Correct.
  Widget _correctRow() {
    final n = widget.entries.length;
    final none = n > 0 && _isNone(widget.entries[_page.clamp(0, n - 1)]);
    final retakeLabel = none ? 'Take a picture' : 'Retake photo';
    return Row(
      children: [
        Tooltip(
          message: retakeLabel,
          child: Semantics(
            button: true,
            label: retakeLabel,
            excludeSemantics: true,
            child: Material(
              color: CameraColors.surfaceContainerHighest,
              borderRadius: Corners.all(Corners.largeIncreased),
              child: InkWell(
                borderRadius: Corners.all(Corners.largeIncreased),
                onTap: n == 0 ? null : () => widget.onRetake(widget.entries[_page.clamp(0, n - 1)]),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Icon(
                    none ? Symbols.photo_camera_rounded : Symbols.replay_rounded,
                    size: 32,
                    color: CameraColors.rowText,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: _BigButton(
            icon: Symbols.check_rounded,
            label: 'Correct',
            color: CameraColors.primary,
            radius: 100,
            onTap: n == 0 ? null : _correct,
          ),
        ),
      ],
    );
  }

  /// The drawer after the last Correct (Figma 1155:100025).
  Widget _drawerContent() => _ReadyContent(
    po: widget.po,
    draft: widget.draft,
    many: widget.many,
    onMany: widget.onMany,
    onAssign: widget.onAssign,
  );
}

/// "Item #PO is ready!", the switch for more items like this, and Assign tag
/// (Figma 1155:100025, 1207:13562). Shared by Group B's drawer and Group C's
/// review panel.
class _ReadyContent extends StatelessWidget {
  const _ReadyContent({
    required this.po,
    required this.draft,
    required this.many,
    required this.onMany,
    required this.onAssign,
  });
  final String po;
  final InProgressItem draft;
  final bool many;
  final ValueChanged<bool> onMany;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final name = po.isEmpty ? (draft.name ?? 'Item') : 'Item #$po';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Arrive(
          delay: const Duration(milliseconds: 60),
          builder: (context, pop) => Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: CameraColors.checkOk, borderRadius: Corners.all(12)),
                  child: const Icon(Symbols.check_rounded, size: 18, color: Color(0xFF454847)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '$name is ready!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: designText(24, 32, 400).copyWith(color: CameraColors.rowText),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Arrive(
          delay: const Duration(milliseconds: 140),
          builder: (context, pop) => Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 16),
            child: MergeSemantics(
              child: Container(
                height: 72,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                decoration: BoxDecoration(
                  borderRadius: Corners.all(16),
                  border: Border.all(color: const Color(0xFF444746)),
                ),
                child: Row(
                  children: [
                    const Icon(Symbols.content_copy_rounded, size: 24, color: CameraColors.rowText),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'I have more items like this.',
                        style: designText(16, 24, 400).copyWith(color: CameraColors.rowText),
                      ),
                    ),
                    Switch(value: many, onChanged: onMany),
                  ],
                ),
              ),
            ),
          ),
        ),
        _BigButton(
          icon: Symbols.qr_code_2_rounded,
          label: many ? 'Assign tags' : 'Assign tag',
          color: CameraColors.primary,
          radius: 100,
          onTap: onAssign,
        ),
      ],
    );
  }
}

/// One photo of the scrolling review (Figma 1136:88089, 1155:100025): a card
/// with the question on top, the picture with a round trash button over its
/// bottom and a green check once approved, and, for the barcode, the GTIN.
class _ScrollCard extends StatelessWidget {
  const _ScrollCard({
    required this.question,
    required this.label,
    required this.id,
    required this.insets,
    required this.onOpen,
    required this.onDelete,
    required this.approved,
    this.gtin,
  });

  final String question;
  final String label;
  final String id;
  final EdgeInsets insets;
  final String? gtin;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final bool approved;

  Widget _round(IconData icon, String tooltip, VoidCallback onTap) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: Material(
        color: CameraColors.surfaceContainer,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(icon, size: 24, color: CameraColors.rowText),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: Corners.all(Corners.extraLarge),
      child: ColoredBox(
        color: CameraColors.surfaceContainer,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  question,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CaptureType.titleSmall.copyWith(
                    color: CameraColors.rowText,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
            AspectRatio(
              aspectRatio: 1,
              child: Semantics(
                button: true,
                label: 'Open $label photo',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: CameraColors.tile),
                      MaskedPhoto(id: id, insets: insets, cacheWidth: 900, wholeOverBlur: true),
                      if (approved)
                        const Positioned(
                          top: 20,
                          right: 20,
                          child: _CheckBadge(key: ValueKey('approved')),
                        ),
                      Positioned(
                        bottom: 16,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _round(Symbols.delete_rounded, 'Delete $label photo', onDelete),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (gtin != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'GTIN / UPC',
                        style: CaptureType.titleSmall.copyWith(
                          color: CameraColors.onSurfaceVariant,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        gtin!.isEmpty ? '—' : gtin!,
                        textAlign: TextAlign.right,
                        style: CaptureType.titleSmall.copyWith(
                          color: CameraColors.rowText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A photo full screen: the whole picture, pinch or double-tap to zoom, and the
/// close X at the top (R-C.116).
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.id, required this.title, required this.counter});

  final String id;
  final String title;
  final String counter;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  final _controller = TransformationController();
  Offset _tap = Offset.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed) {
      _controller.value = Matrix4.identity();
    } else {
      const scale = 2.5;
      _controller.value = Matrix4.identity()
        ..translateByDouble(-_tap.dx * (scale - 1), -_tap.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onDoubleTapDown: (d) => _tap = d.localPosition,
                onDoubleTap: _toggleZoom,
                child: InteractiveViewer(
                  transformationController: _controller,
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: StoredPhotoImage(id: widget.id, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 16,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close photo',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CaptureType.titleMedium.copyWith(color: Colors.white),
                    ),
                  ),
                  Text(
                    widget.counter,
                    style: CaptureType.titleSmall.copyWith(
                      color: CameraColors.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: Text(
                  'Pinch or double-tap to zoom',
                  style: CaptureType.titleSmall.copyWith(
                    color: CameraColors.onSurfaceVariant,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
