import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vela_vpn/core/bridge/vpn_engine.dart';
import 'package:vela_vpn/core/models/vpn_models.dart';
import 'package:vela_vpn/core/state/vela_controller.dart';
import 'package:vela_vpn/main.dart';

class FakeVpnEngine implements VpnEngine {
  final _telemetryCtrl = StreamController<CoreTelemetry>.broadcast();
  final _logCtrl = StreamController<CoreLogEntry>.broadcast();
  CoreTelemetry _current = const CoreTelemetry();

  @override
  CoreTelemetry get currentTelemetry => _current;

  @override
  Stream<CoreLogEntry> get logStream => _logCtrl.stream;

  @override
  Stream<CoreTelemetry> get telemetryStream => _telemetryCtrl.stream;

  @override
  Future<void> clearLogs() async {}

  @override
  Future<void> closeAllConnections() async {}

  @override
  Future<void> connect({
    required VpnProfile profile,
    VpnProfile? sensitiveProfile,
    VpnProfile? detourProfile,
    List<VpnProfile> failoverProfiles = const [],
    required AppSettings settings,
    required RoutingSettings routing,
  }) async {
    _current = CoreTelemetry(
      status: ConnectionStateStatus.connected,
      mode: settings.connectionMode,
      downBps: 204800,
      upBps: 40960,
      coreVersion: '1.14.8',
    );
    _telemetryCtrl.add(_current);
  }

  @override
  Future<List<InstalledAppInfo>> fetchInstalledApps() async => const [
        InstalledAppInfo(packageName: 'com.android.chrome', appName: 'Chrome'),
      ];

  @override
  Future<List<String>> fetchRunningProcesses() async => const ['chrome.exe'];

  @override
  Future<bool> getRunAtStartup() async => false;

  @override
  Future<void> setRunAtStartup(bool enabled, String executablePath) async {}

  @override
  Future<void> setBootAutoConnect(bool enabled) async {}

  @override
  Future<void> disconnect() async {
    _current = const CoreTelemetry(status: ConnectionStateStatus.disconnected);
    _telemetryCtrl.add(_current);
  }

  @override
  Future<void> dispose() async {
    await _telemetryCtrl.close();
    await _logCtrl.close();
  }

  @override
  Future<List<ActiveConnection>> fetchActiveConnections() async => const [];

  @override
  Future<List<CoreLogEntry>> fetchRecentLogs() async => const [];

  @override
  Future<void> initialize() async {}

  @override
  Future<Map<String, int>> pingProfiles(
    List<VpnProfile> profiles, {
    int timeoutMs = 3000,
  }) async =>
      {for (final p in profiles) p.id: 142};

  @override
  Stream<MapEntry<String, int>> pingProfilesRealStream(
    List<VpnProfile> profiles, {
    required String testUrl,
    int timeoutMs = 4500,
  }) async* {
    for (final p in profiles) {
      yield MapEntry(p.id, 142);
    }
  }

  @override
  Future<ExitIpInfo> checkExitIp() async => ExitIpInfo(
        ip: '198.51.100.42',
        country: 'Germany',
        countryCode: 'DE',
        city: 'Frankfurt',
        isp: 'Clean Fiber',
        viaProxy: true,
        checkedAt: DateTime.now(),
      );

  @override
  Future<void> requestElevation() async {}

  @override
  Future<int> testActiveProxyDelay(String testUrl, {int timeoutMs = 5000}) async =>
      55;
}

void main() {
  testWidgets('VelaApp renders desktop and mobile layouts cleanly without overflow',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = VelaController(engine: FakeVpnEngine());
    await controller.init();

    await controller.importFromText(
      'vless://11111111-1111-1111-1111-111111111111@test.example.com:443?security=tls#TestNode',
    );
    await controller.importFromText(
      'vless://11111111-1111-1111-1111-111111111111@1111:2083#⚠️%20در%20صورت%20مشکل%20آپدیت%20کنید',
    );
    expect(controller.profiles.last.isInfoNode, isTrue);
    expect(controller.profiles.first.isInfoNode, isFalse);

    await controller.pingAllProfiles();
    expect(controller.profiles.first.latencyMs, 142);
    expect(controller.profiles.last.latencyMs, isNull);

    // Desktop size check (1080x740)
    tester.view.physicalSize = const Size(1080, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(VelaApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Vela VPN'), findsWidgets);
    expect(find.text('TestNode'), findsWidgets);

    await controller.toggleConnection();
    await tester.pump();
    expect(controller.telemetry.status, ConnectionStateStatus.connected);
    await controller.toggleStrictIpMode();
    await tester.pump();
    expect(controller.routing.strictIpMode, isTrue);

    // Mobile size check (390x844)
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Unmount and dispose controller cleanly so background auto-update timer is cancelled.
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
