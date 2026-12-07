import 'dart:io';

import '../models/vpn_models.dart';
import 'android_vpn_engine.dart';
import 'windows_core_engine.dart';

class ElevationRequiredException implements Exception {
  final String message;
  const ElevationRequiredException([
    this.message = 'Administrator privileges are required for TUN mode.',
  ]);

  @override
  String toString() => message;
}

abstract class VpnEngine {
  Stream<CoreTelemetry> get telemetryStream;
  Stream<CoreLogEntry> get logStream;
  CoreTelemetry get currentTelemetry;

  Future<void> initialize();

  Future<void> connect({
    required VpnProfile profile,
    VpnProfile? sensitiveProfile,
    VpnProfile? detourProfile,
    List<VpnProfile> failoverProfiles = const [],
    required AppSettings settings,
    required RoutingSettings routing,
  });

  Future<void> disconnect();
  Future<void> requestElevation();
  Future<List<ActiveConnection>> fetchActiveConnections();
  Future<void> closeAllConnections();
  Future<List<InstalledAppInfo>> fetchInstalledApps() async => const [];
  Future<List<String>> fetchRunningProcesses() async => const [];
  Future<bool> getRunAtStartup() async => false;
  Future<void> setRunAtStartup(bool enabled, String executablePath) async {}
  Future<void> setBootAutoConnect(bool enabled) async {}
  Future<Map<String, int>> pingProfiles(
    List<VpnProfile> profiles, {
    int timeoutMs = 3000,
  });

  /// Streams real end-to-end proxy URLTest latencies `(profileId, latencyMs)`.
  Stream<MapEntry<String, int>> pingProfilesRealStream(
    List<VpnProfile> profiles, {
    required String testUrl,
    int timeoutMs = 4500,
  });

  Future<int> testActiveProxyDelay(String testUrl, {int timeoutMs = 5000});
  Future<ExitIpInfo> checkExitIp();
  Future<List<CoreLogEntry>> fetchRecentLogs();
  Future<void> clearLogs();
  Future<void> dispose();

  static VpnEngine createPlatformEngine() {
    if (Platform.isWindows) {
      return WindowsCoreEngine();
    }
    if (Platform.isAndroid) {
      return AndroidVpnEngine();
    }
    return WindowsCoreEngine();
  }
}
