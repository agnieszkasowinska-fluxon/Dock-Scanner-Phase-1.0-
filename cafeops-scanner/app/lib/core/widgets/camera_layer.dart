import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/camera/camera_service.dart';
import '../theme/color.dart';

/// The live camera preview, or a message when the camera can't be used.
class CameraLayer extends StatelessWidget {
  const CameraLayer({super.key, required this.camera});
  final CameraService camera;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: CameraColors.background,
      child: ValueListenableBuilder(
        valueListenable: camera.status,
        builder: (context, status, _) {
          if (status == CameraStatus.denied || status == CameraStatus.unavailable) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Symbols.no_photography_rounded, color: CameraColors.onCamera, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      status == CameraStatus.denied
                          ? 'Camera access is blocked. Allow it in the browser settings, or add ?sim=1 to the address to use sample photos.'
                          : 'No camera found. Add ?sim=1 to the address to use sample photos.',
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(color: CameraColors.onCamera),
                    ),
                  ],
                ),
              ),
            );
          }
          return SizedBox.expand(child: camera.buildPreview(context));
        },
      ),
    );
  }
}

/// Flash modes: Off → Auto → On (spec 01 §4.4, 02 §6).
enum FlashMode {
  off(Symbols.flash_off_rounded, 'Flash off'),
  auto(Symbols.flash_auto_rounded, 'Flash auto'),
  on(Symbols.flash_on_rounded, 'Flash on');

  const FlashMode(this.icon, this.label);
  final IconData icon;
  final String label;

  FlashMode get next => FlashMode.values[(index + 1) % FlashMode.values.length];

  /// On the web there is no real auto flash: the torch turns on while low
  /// light is detected [inferred].
  bool torch({required bool lowLight}) => this == on || (this == auto && lowLight);
}
