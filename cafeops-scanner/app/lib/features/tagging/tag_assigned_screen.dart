import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/snack.dart';
import '../../core/theme/color.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/type.dart';
import '../../core/widgets/camera_widgets.dart';
import '../../core/widgets/figma_chrome.dart';
import '../../data/storage/receiving_repository.dart';
import '../review/review_screen.dart';
import '../session/session_controller.dart';

/// Tag Assigned: confirm the tag, then scan the next item or finish
/// (spec 03 §7). No close button (R-T.19); system back is ignored (R-T.20).
class TagAssignedScreen extends ConsumerStatefulWidget {
  const TagAssignedScreen({super.key});

  @override
  ConsumerState<TagAssignedScreen> createState() => _TagAssignedScreenState();
}

class _TagAssignedScreenState extends ConsumerState<TagAssignedScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on TagInUseException catch (e) {
      // Another item took this tag in the meantime: scan a different one.
      ref.read(sessionProvider.notifier).reassignTag();
      showAppSnack('${e.tag} is already in use. Use a different tag.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Swipe left on a card: the tag goes, with an Undo; the last one opens the
  /// camera for a new tag (R-T.21).
  void _removeTag(int index) {
    final session = ref.read(sessionProvider.notifier);
    final left = ref.read(sessionProvider).assignedTags.length - 1;
    final tag = session.removeTagAt(index);
    if (left == 0) {
      showAppSnack('$tag removed. Scan a new tag.');
      return;
    }
    showAppSnack(
      '$tag removed',
      actionLabel: 'Undo',
      duration: const Duration(seconds: 4),
      onAction: () => session.restoreTagAt(index, tag),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sessionProvider);
    final draft = state.draft;
    final tag = state.assignedTag;
    if (draft == null || tag == null) return const SizedBox.shrink();
    final session = ref.read(sessionProvider.notifier);
    // Figma shows the packaging photo (step 3); fall back to the first one.
    final photoId =
        draft.photoIds[2] ?? draft.photoIds.firstWhere((id) => id != null, orElse: () => null);
    // Several items: the list of tags (Figma 613:115114, R-C.80).
    final tags = state.assignedTags;
    final many = draft.many && tags.isNotEmpty;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: CameraColors.surface,
        body: Column(
          children: [
            // No close button here (R-T.19); the X below finishes scanning.
            const CaptureTopBar(title: 'Scan completed', leading: SizedBox(width: 48)),
            Expanded(
              child: FigmaPage(
                padded: false,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: ListView(
                    children: [
                      const SizedBox(height: 16),
                      const Center(child: _AssignedHero()),
                      const SizedBox(height: 12),
                      Text(
                        many ? '${tags.length} ${tags.length == 1 ? 'QR-tag' : 'QR-tags'} assigned' : '$tag assigned',
                        textAlign: TextAlign.center,
                        style: CaptureType.headlineMedium.copyWith(
                          color: many ? CameraColors.onSurfaceVariant : Colors.white,
                        ),
                      ),
                      const SizedBox(height: 32),
                      if (many)
                        for (var i = 0; i < tags.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          Dismissible(
                            key: ValueKey('tag-${tags[i]}'),
                            direction: _busy ? DismissDirection.none : DismissDirection.endToStart,
                            onDismissed: (_) => _removeTag(i),
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              decoration: BoxDecoration(
                                color: const Color(0xFF8C1D18),
                                borderRadius: Corners.all(Corners.largeIncreased),
                              ),
                              child: const Icon(
                                Symbols.delete_rounded,
                                size: 24,
                                color: Colors.white,
                              ),
                            ),
                            child: _ItemCard(
                              name: draft.name ?? '',
                              tag: tags[i],
                              photoId: photoId,
                              onEdit: _busy ? null : () => session.reassignTagAt(i),
                              highlight: true,
                            ),
                          ),
                        ]
                      else ...[
                        _ItemCard(
                          name: draft.name ?? '',
                          tag: tag,
                          photoId: photoId,
                          onEdit: _busy ? null : session.reassignTag,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            FigmaActionPanel(
              leadingIcon: Symbols.close_rounded,
              leadingTooltip: 'Finish scanning',
              onLeading: _busy ? null : () => _run(session.finish),
              icon: Symbols.photo_camera_rounded,
              label: 'Scan next item',
              onPressed: _busy ? null : () => _run(session.scanNext),
            ),
          ],
        ),
      ),
    );
  }
}

/// Figma "Item card": photo, item name, assigned tag and an edit pencil
/// that re-assigns the tag (R-T.13).
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.name,
    required this.tag,
    required this.photoId,
    required this.onEdit,
    this.highlight = false,
  });

  /// The card of the several-tags list: surface-container-highest with an
  /// outline-variant border (Figma 613:115125).
  final bool highlight;
  final String name;
  final String tag;
  final String? photoId;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight ? CameraColors.surfaceContainerHighest : null,
        border: Border.all(color: const Color(0xFF444746)),
        borderRadius: Corners.all(Corners.largeIncreased),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: Corners.all(9),
            child: SizedBox(
              width: 64,
              height: 64,
              child: photoId == null
                  ? const ColoredBox(color: CameraColors.tile)
                  : StoredPhotoImage(id: photoId!, cacheWidth: 192),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CaptureType.titleMedium.copyWith(color: CameraColors.rowText),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Symbols.qr_code_2_rounded, size: 13, color: CameraColors.rowText),
                    const SizedBox(width: 5),
                    Text(
                      tag,
                      style: codeStyle(CaptureType.titleSmall)
                          .copyWith(color: CameraColors.rowText),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Re-assign tag',
            onPressed: onEdit,
            icon: const Icon(Symbols.edit_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Burst morphing into a circle with a check: the Expressive confirmation.
class _AssignedHero extends StatelessWidget {
  const _AssignedHero();

  @override
  Widget build(BuildContext context) {
    final curve = Motion.spatialSlow;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: curve.duration,
      curve: curve,
      builder: (context, t, _) {
        final shape = ShapeBorder.lerp(
          MaterialShapeBorder(shape: MaterialShapes.softBurst),
          MaterialShapeBorder(shape: MaterialShapes.cookie9Sided),
          t.clamp(0.0, 1.0),
        )!;
        return Transform.scale(
          scale: 0.6 + 0.4 * t,
          child: Container(
            width: 72,
            height: 72,
            decoration: ShapeDecoration(shape: shape, color: CameraColors.checkOk),
            child: Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: const Icon(
                Symbols.check_rounded,
                size: 36,
                weight: 700,
                color: Color(0xFF00522C),
              ),
            ),
          ),
        );
      },
    );
  }
}
