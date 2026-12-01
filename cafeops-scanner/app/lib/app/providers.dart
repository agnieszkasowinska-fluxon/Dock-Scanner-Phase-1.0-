import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/reference/reference_data.dart';
import '../data/storage/receiving_repository.dart';
import '../services/camera/camera_service.dart';
import '../services/camera/demo_controls.dart';
import '../services/quality/quality_analyzer.dart';
import '../services/recognition/ocr.dart';

/// Services created in `main` and injected with overrides.
final repositoryProvider = Provider<ReceivingRepository>((_) => throw UnimplementedError());
final referenceProvider = Provider<ReferenceData>((_) => throw UnimplementedError());
final cameraProvider = Provider<CameraService>((_) => throw UnimplementedError());
final ocrProvider = Provider<OcrService>((_) => throw UnimplementedError());
final demoProvider = Provider<DemoControls>((_) => DemoControls());

final analyzerProvider = Provider((_) => const QualityAnalyzer());
final policyProvider = Provider((_) => const QualityPolicy());

/// "Now", replaceable in tests.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// The two versions of the prototype (R-S.30). Group A: the camera with the
/// pills, flash and Next, and Review photos one photo at a time. Group B: the
/// camera with the Done button that appears, and Review photos as one
/// scrolling page. Group C: the Group A camera with one picture per step, a
/// drawer after each picture (Retake / Correct) and a summary as the review
/// (R-S.31). Everything else is the same.
enum StudyGroup { a, b, c }

class StudyGroupNotifier extends Notifier<StudyGroup?> {
  /// Null until the user picks a group on the first page; the layouts then
  /// follow Group A.
  @override
  StudyGroup? build() => null;

  void choose(StudyGroup group) => state = group;
}

final studyGroupProvider = NotifierProvider<StudyGroupNotifier, StudyGroup?>(
  StudyGroupNotifier.new,
);
