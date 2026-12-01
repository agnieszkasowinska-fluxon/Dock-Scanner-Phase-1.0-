import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/color.dart';
import '../core/theme/motion.dart';
import '../domain/models.dart';
import '../features/capture/capture_screen.dart';
import '../features/review/review_screen.dart';
import '../features/session/session_controller.dart';
import '../features/landing/group_screen.dart';
import '../features/landing/landing_screen.dart';
import '../features/setup/setup_screen.dart';
import '../features/tagging/tag_assigned_screen.dart';
import '../features/tagging/tag_screen.dart';
import 'providers.dart';

/// The single page route. Switches between the core-loop screens; the
/// camera screens are never on a back stack (R-X.8), and finishing simply
/// switches back to the start screen (R-X.9).
class FlowHost extends ConsumerStatefulWidget {
  const FlowHost({super.key});

  @override
  ConsumerState<FlowHost> createState() => _FlowHostState();
}

class _FlowHostState extends ConsumerState<FlowHost> {
  bool _prompted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybePrompt();
  }

  /// The resume prompt waits until a group has been picked (R-S.30).
  void _maybePrompt() {
    final s = ref.read(sessionProvider);
    if (!_prompted && s.pendingResume != null && s.screen != AppScreen.group) {
      _prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showResumePrompt());
    }
  }

  /// Resume prompt at launch (R-C.27, R-C.29). Its look isn't designed; a
  /// dialog with vendor, PO and the step reached [inferred].
  Future<void> _showResumePrompt() async {
    final draft = ref.read(sessionProvider).pendingResume!;
    final batch = await ref.read(repositoryProvider).getBatch(draft.batchId);
    if (!mounted) return;
    final where = draft.phase == DraftPhase.tag ? 'Tag assignment' : 'Step ${draft.step} of 5';
    final carry = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: Icon(Symbols.history_rounded, color: context.colors.primary),
        title: const Text('Continue last session?', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              batch?.vendor ?? 'Receiving',
              style: context.text.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (batch?.po != null)
              Text('PO ${batch!.po}', style: context.text.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              '${draft.name ?? 'An item'} wasn\'t finished · $where',
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Start new')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    final session = ref.read(sessionProvider.notifier);
    if (carry == true) {
      await session.resume();
    } else {
      await session.discardInterrupted();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider.select((s) => s.screen), (_, _) => _maybePrompt());
    final screen = ref.watch(sessionProvider.select((s) => (s.screen, s.epoch)));
    final curve = Motion.effectsDefault;
    return AnimatedSwitcher(
      duration: curve.duration,
      switchInCurve: curve,
      switchOutCurve: curve,
      child: KeyedSubtree(
        key: ValueKey(screen),
        child: switch (screen.$1) {
          AppScreen.group => const GroupScreen(),
          AppScreen.landing => const LandingScreen(),
          AppScreen.setup => const SetupScreen(),
          AppScreen.capture => const CaptureScreen(),
          AppScreen.review => const ReviewScreen(),
          AppScreen.tag => const TagScreen(),
          AppScreen.tagAssigned => const TagAssignedScreen(),
        },
      ),
    );
  }
}
