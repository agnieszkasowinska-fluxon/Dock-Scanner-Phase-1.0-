import 'package:web/web.dart' as web;

import 'camera_service.dart';
import 'web_camera_service.dart';

String? cameraModeFromUrl() {
  final params = Uri.base.queryParameters;
  if (params['sim'] == '1') return 'sim';
  if (params['camera'] == 'real') return 'real';
  return null;
}

/// A phone or tablet browser with camera access. Desktop browsers default to
/// the simulated camera so the flow can be demoed without one.
bool realCameraLikely() {
  if (!WebCameraService.available) return false;
  final nav = web.window.navigator;
  final ua = nav.userAgent.toLowerCase();
  // iPads report a desktop (Macintosh) user agent; touch points give them away.
  return ua.contains('android') || ua.contains('iphone') || ua.contains('ipad') || nav.maxTouchPoints > 1;
}

CameraService? createRealCamera() =>
    WebCameraService.available ? WebCameraService() : null;
