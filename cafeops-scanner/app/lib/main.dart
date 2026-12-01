import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'app/snack.dart';
import 'data/reference/reference_data.dart';
import 'data/storage/receiving_repository.dart';
import 'data/storage/storage_factory.dart';
import 'dev/emulator_bridge.dart';
import 'features/session/session_controller.dart';
import 'services/camera/camera_factory.dart';
import 'services/camera/demo_controls.dart';
import 'services/recognition/ocr_factory.dart';
import 'services/update/app_update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repo = await ReceivingRepository.open(createIdbFactory());
  requestPersistentStorage();
  final reference = await ReferenceData.load();
  final demo = DemoControls();
  final camera = createCameraService(demo);
  late final ProviderContainer container;
  void Function(String) reportScreen = (_) {};
  if (camera.isSimulated) {
    reportScreen = startEmulatorBridge(
      demo,
      (target) => container.read(sessionProvider.notifier).devJump(target),
    );
  }
  // `?qa=1`: turn on the semantics tree so automated QA can read the screen.
  if (Uri.base.queryParameters['qa'] == '1') SemanticsBinding.instance.ensureSemantics();
  final ocr = createOcrService(camera, demo);
  final draft = await repo.loadDraft();

  container = ProviderContainer(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      referenceProvider.overrideWithValue(reference),
      cameraProvider.overrideWithValue(camera),
      ocrProvider.overrideWithValue(ocr),
      demoProvider.overrideWithValue(demo),
    ],
  );
  container.read(sessionProvider.notifier).offerResume(draft);
  container.listen(sessionProvider, (_, s) {
    reportScreen(switch (s.screen) {
      AppScreen.group => 'group',
      AppScreen.landing => 'landing',
      AppScreen.setup => 'setup',
      AppScreen.capture => '${s.draft?.step ?? 1}',
      AppScreen.review => 'review',
      AppScreen.tag => 'tag',
      AppScreen.tagAssigned => 'tagAssigned',
    });
  }, fireImmediately: true);

  runApp(UncontrolledProviderScope(container: container, child: const DockScannerApp()));
  watchForUpdates(() => showAppSnack('A new version is ready', actionLabel: 'Reload', onAction: reloadApp));
}
