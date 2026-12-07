import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../l10n/vela_strings.dart';

class DesktopTrayBridge with TrayListener, WindowListener {
  final VelaController controller;
  bool _initialized = false;

  DesktopTrayBridge(this.controller);

  Future<void> init({bool startMinimized = false}) async {
    if (!Platform.isWindows || _initialized) return;
    _initialized = true;

    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1080, 740),
      minimumSize: Size(840, 600),
      center: true,
      backgroundColor: Color(0xFF070B12),
      titleBarStyle: TitleBarStyle.hidden,
      title: 'Vela VPN',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      if (!startMinimized) {
        await windowManager.show();
        await windowManager.focus();
      }
    });
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);

    final iconPath = _resolveTrayIconPath();
    if (iconPath != null) {
      await trayManager.setIcon(iconPath);
    }
    trayManager.addListener(this);
    controller.addListener(_syncTrayMenu);
    await _syncTrayMenu();
  }

  String? _resolveTrayIconPath() {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = [
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'app_icon.ico'),
      p.join(Directory.current.path, 'windows', 'runner', 'resources', 'app_icon.ico'),
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return null;
  }

  Future<void> _syncTrayMenu() async {
    if (!Platform.isWindows || !_initialized) return;
    final s = VelaStrings(controller.isPersian);
    final connected =
        controller.telemetry.status == ConnectionStateStatus.connected;

    await trayManager.setToolTip(
      'Vela VPN • ${connected ? s.connected : s.disconnected}',
    );

    final menu = Menu(
      items: [
        MenuItem(
          key: 'show',
          label: s.fa ? 'نمایش پنجره Vela VPN' : 'Show Vela VPN',
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'toggle',
          label: connected
              ? (s.fa ? 'قطع اتصال' : 'Disconnect')
              : (s.fa ? 'اتصال سریع' : 'Quick Connect'),
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'quit',
          label: s.fa ? 'خروج کامل' : 'Quit Vela VPN',
        ),
      ],
    );
    await trayManager.setContextMenu(menu);
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show':
        await windowManager.show();
        await windowManager.focus();
      case 'toggle':
        await controller.toggleConnection();
      case 'quit':
        await _quitCleanly();
    }
  }

  @override
  void onWindowClose() async {
    if (controller.settings.minimizeToTray) {
      await windowManager.hide();
    } else {
      await _quitCleanly();
    }
  }

  Future<void> _quitCleanly() async {
    await controller.disconnect();
    await controller.engine.dispose();
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  void dispose() {
    if (!Platform.isWindows || !_initialized) return;
    controller.removeListener(_syncTrayMenu);
    trayManager.removeListener(this);
    windowManager.removeListener(this);
  }
}
