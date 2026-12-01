import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/type.dart';

/// Confirmation dialog in the pattern of "Cancel this item?" (R-X.12).
/// Returns true when the destructive action is chosen.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String body,
  required String keepLabel,
  required String discardLabel,
  IconData icon = Symbols.delete_rounded,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        icon: Icon(icon, color: scheme.error),
        title: Text(title, textAlign: TextAlign.center),
        content: Text(body, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(keepLabel)),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
              minimumSize: const Size(64, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(discardLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// "Leave review?" (Figma 881:68043, basic dialog): shown when the top-left X
/// of the camera steps or Review Photos would leave the flow (R-X.16). Returns
/// true when **Leave** is chosen. Scrim black at 32%.
Future<bool> confirmLeaveReview(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x52000000),
    builder: (context) => Dialog(
      backgroundColor: const Color(0xFF282A2C),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 364),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Leave review?',
                    style: designText(24, 32, 400).copyWith(color: const Color(0xFFE3E3E3)),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Leaving at this step will erase your progress and delete the images.',
                    style: designText(14, 20, 400).copyWith(color: const Color(0xFFC4C7C5)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 24, 24, 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFA8C7FA),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      minimumSize: const Size(64, 40),
                      textStyle: designText(14, 20, 500),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF8C1D18),
                      foregroundColor: const Color(0xFFF9DEDC),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      minimumSize: const Size(64, 56),
                      shape: const StadiumBorder(),
                      textStyle: designText(16, 24, 500),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Leave'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}
