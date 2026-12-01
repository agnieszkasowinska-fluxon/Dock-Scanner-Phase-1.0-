import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/color.dart';
import '../../core/theme/shapes.dart';
import '../../core/theme/type.dart';
import '../session/session_controller.dart';

/// The very first page (R-S.30): the user picks Group A or Group B, which
/// decides the camera screens and Review photos they see. Then the landing
/// page, and the rest of the flow is the same for both.
class GroupScreen extends ConsumerWidget {
  const GroupScreen({super.key});

  void _choose(WidgetRef ref, StudyGroup group) {
    ref.read(studyGroupProvider.notifier).choose(group);
    ref.read(sessionProvider.notifier).goToLanding();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: CameraColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 3),
              Text(
                'Choose your group',
                textAlign: TextAlign.center,
                style: designText(28, 36, 400).copyWith(color: CameraColors.rowText),
              ),
              const SizedBox(height: 12),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 312),
                  child: Text(
                    'Select the group you were given to start.',
                    textAlign: TextAlign.center,
                    style: designText(14, 20, 400).copyWith(color: CameraColors.onSurfaceVariant),
                  ),
                ),
              ),
              const Spacer(flex: 4),
              _GroupButton(label: 'Group A', onTap: () => _choose(ref, StudyGroup.a)),
              const SizedBox(height: 12),
              _GroupButton(label: 'Group B', onTap: () => _choose(ref, StudyGroup.b)),
              const SizedBox(height: 12),
              _GroupButton(label: 'Group C', onTap: () => _choose(ref, StudyGroup.c)),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupButton extends StatelessWidget {
  const _GroupButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: CameraColors.primary,
        borderRadius: Corners.all(100),
        child: InkWell(
          borderRadius: Corners.all(100),
          onTap: onTap,
          child: SizedBox(
            height: 96,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Symbols.group_rounded, size: 32, color: CameraColors.rowText),
                const SizedBox(width: 12),
                Text(label, style: designText(24, 32, 400).copyWith(color: CameraColors.rowText)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
