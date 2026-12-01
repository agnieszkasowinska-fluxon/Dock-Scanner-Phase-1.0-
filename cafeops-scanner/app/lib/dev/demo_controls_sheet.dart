import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../core/theme/color.dart';

/// Opens the demo controls. Shown only with the simulated camera; a dev
/// tool for walking edge cases, not part of the product.
class DemoControlsButton extends ConsumerWidget {
  const DemoControlsButton({super.key, this.onCamera = true});
  final bool onCamera;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: 'Demo controls',
      color: onCamera ? CameraColors.onCamera : null,
      icon: const Icon(Symbols.science_rounded),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const DemoControlsSheet(),
      ),
    );
  }
}

class DemoControlsSheet extends ConsumerWidget {
  const DemoControlsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(demoProvider);
    return ListenableBuilder(
      listenable: demo,
      builder: (context, _) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text('Demo controls', style: context.text.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('Simulated camera only. Forces edge cases so they can be walked through.',
                    style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
              ),
              SwitchListTile(
                title: const Text('Barcode not found'),
                subtitle: const Text('Step 1 opens "Scanning barcode failed"'),
                value: demo.barcodeNotFound,
                onChanged: (v) => demo.barcodeNotFound = v,
              ),
              SwitchListTile(
                title: const Text('Next capture blurry'),
                subtitle: const Text('One "Retake needed" review'),
                value: demo.nextCaptureBlurry,
                onChanged: (v) => demo.nextCaptureBlurry = v,
              ),
              SwitchListTile(
                title: const Text('Low light'),
                subtitle: const Text('Turning the flash on clears it'),
                value: demo.lowLight,
                onChanged: (v) => demo.lowLight = v,
              ),
              SwitchListTile(
                title: const Text("Lot and date can't be read"),
                subtitle: const Text('Step 2 opens with empty fields'),
                value: demo.ocrFails,
                onChanged: (v) => demo.ocrFails = v,
              ),
              SwitchListTile(
                title: const Text('Tag already in use'),
                subtitle: const Text('Next tag read is linked to another item'),
                value: demo.tagInUse,
                onChanged: (v) => demo.tagInUse = v,
              ),
              SwitchListTile(
                title: const Text('No Wifi'),
                subtitle: const Text('Steps 1 and 2 fail to read; type the data'),
                value: demo.noWifi,
                onChanged: (v) => demo.noWifi = v,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
