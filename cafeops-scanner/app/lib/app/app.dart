import 'package:material_ui/material_ui.dart';

import '../core/theme/theme.dart';
import 'flow_host.dart';
import 'snack.dart';

class DockScannerApp extends StatelessWidget {
  const DockScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dock Scanner',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: scaffoldMessengerKey,
      navigatorKey: appNavigatorKey,
      // Dark mode only for now; buildLightTheme() is ready for later.
      theme: buildDarkTheme(),
      themeMode: ThemeMode.dark,
      home: const FlowHost(),
    );
  }
}
