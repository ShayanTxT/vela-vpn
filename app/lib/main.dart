import 'dart:io';

import 'package:flutter/material.dart';

import 'core/state/vela_controller.dart';
import 'ui/desktop/tray_helper.dart';
import 'ui/shell/vela_shell.dart';
import 'ui/theme/vela_theme.dart';

Future<void> main([List<String> args = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = VelaController();
  final trayBridge = DesktopTrayBridge(controller);

  if (Platform.isWindows) {
    await trayBridge.init(startMinimized: args.contains('--minimized'));
  }
  await controller.init();

  runApp(VelaApp(controller: controller));
}

class VelaApp extends StatelessWidget {
  final VelaController controller;
  const VelaApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final isPersian = controller.isPersian;
        return MaterialApp(
          title: 'Vela VPN',
          debugShowCheckedModeBanner: false,
          theme: buildVelaTheme(),
          builder: (context, child) {
            return Directionality(
              textDirection: isPersian ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: VelaShell(controller: controller),
        );
      },
    );
  }
}
