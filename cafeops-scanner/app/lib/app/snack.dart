import 'package:material_ui/material_ui.dart';

import '../core/theme/color.dart';

/// One snackbar at a time; a new one replaces the current one. Auto-dismiss
/// after about 4 seconds, with a close button (R-X.10).
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// The camera view of the screen showing one (set by the capture and tag
/// screens). While it is set, messages without an action appear **over the top
/// of the camera view**, where its hints are, instead of as a snackbar at the
/// bottom over the shutter (R-X.16).
/// The app's navigator, whose overlay carries the notes at the top of the screen.
final appNavigatorKey = GlobalKey<NavigatorState>();

final cameraSnackAnchor = ValueNotifier<GlobalKey?>(null);

OverlayEntry? _cameraNote;

/// A message sent just before a camera screen opens (after Add next item, say):
/// it waits here and shows over the camera once that screen registers.
String? _pendingNote;
bool _pendingSuccess = false;
DateTime _pendingAt = DateTime.fromMillisecondsSinceEpoch(0);

/// The capture and tag screens register their camera view here.
void registerCameraSnack(GlobalKey key) {
  cameraSnackAnchor.value = key;
  final message = _pendingNote;
  if (message == null) return;
  if (DateTime.now().difference(_pendingAt) > const Duration(seconds: 3)) {
    _pendingNote = null;
    return;
  }
  final success = _pendingSuccess;
  _pendingNote = null;
  WidgetsBinding.instance.addPostFrameCallback((_) => _showCameraNote(message, success));
}

void _removeCameraNote() {
  _cameraNote?.remove();
  _cameraNote = null;
}

/// Screens call this from dispose so no note outlives its camera.
void clearCameraSnack(GlobalKey key) {
  if (cameraSnackAnchor.value == key) {
    cameraSnackAnchor.value = null;
  }
}

bool _showCameraNote(String message, bool success) {
  final anchor = cameraSnackAnchor.value;
  final ctx = anchor?.currentContext;
  if (ctx == null || !ctx.mounted) return false;
  final box = ctx.findRenderObject() as RenderBox?;
  final overlay = Overlay.maybeOf(ctx, rootOverlay: true);
  if (box == null || !box.attached || overlay == null) return false;
  final origin = box.localToGlobal(Offset.zero);
  _removeCameraNote();
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      left: origin.dx + 16,
      width: box.size.width - 32,
      top: origin.dy + 24,
      child: _CameraNote(message: message, success: success, onDone: _removeCameraNote),
    ),
  );
  _cameraNote = entry;
  overlay.insert(entry);
  return true;
}

bool _showTopNote(String message, bool success) {
  final overlay = appNavigatorKey.currentState?.overlay;
  final ctx = appNavigatorKey.currentContext;
  if (overlay == null || ctx == null) return false;
  final top = MediaQuery.of(ctx).padding.top + 12;
  _removeCameraNote();
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 16,
      right: 16,
      top: top,
      child: _CameraNote(message: message, success: success, onDone: _removeCameraNote),
    ),
  );
  _cameraNote = entry;
  overlay.insert(entry);
  return true;
}

class _CameraNote extends StatefulWidget {
  const _CameraNote({required this.message, required this.success, required this.onDone});
  final String message;
  final bool success;
  final VoidCallback onDone;

  @override
  State<_CameraNote> createState() => _CameraNoteState();
}

class _CameraNoteState extends State<_CameraNote> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = _c.value;
        final fade = (v < 0.06 ? v / 0.06 : (v > 0.93 ? (1 - v) / 0.07 : 1.0)).clamp(0.0, 1.0);
        return Opacity(opacity: fade, child: child);
      },
      child: Center(
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: const Color(0xFFE3E3E9),
            borderRadius: BorderRadius.circular(16),
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.success) ...[
                    const Icon(Icons.check_circle, color: Color(0xFF4FA05A), size: 20),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Text(
                      widget.message,
                      style: const TextStyle(color: Color(0xFF1B1B1F), fontSize: 14, height: 20 / 14),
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

/// With [actionLabel], the snackbar stays until the user acts on it or
/// closes it (the update notice).
void showAppSnack(
  String message, {
  bool success = false,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  bool onCamera = false,
}) {
  if (actionLabel == null && onCamera) {
    // A camera screen is about to open: show it there once it does (R-X.16).
    _pendingNote = message;
    _pendingSuccess = success;
    _pendingAt = DateTime.now();
    return;
  }
  if (actionLabel == null && _showCameraNote(message, success)) return;
  // Every message without an action shows at the top of the screen (R-X.16).
  if (actionLabel == null && _showTopNote(message, success)) return;
  final messenger = scaffoldMessengerKey.currentState;
  if (messenger == null) return;
  final context = messenger.context;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration ?? (actionLabel == null ? const Duration(milliseconds: 3800) : const Duration(days: 1)),
        showCloseIcon: actionLabel != null,
        action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
        // Above the bottom actions (shutter, Start receiving, …).
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        content: Row(
          children: [
            if (success) ...[
              Icon(Icons.check_circle, color: context.status.success, size: 20),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}
