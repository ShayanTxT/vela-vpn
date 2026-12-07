import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/ruleset_assets.dart';
import '../config/singbox_config_builder.dart';
import '../models/vpn_models.dart';
import 'vpn_engine.dart';

class AndroidVpnEngine implements VpnEngine {
  static const _methodChannel = MethodChannel('dev.velavpn.vela_vpn/vpn');
  static const _telemetryChannel = EventChannel('dev.velavpn.vela_vpn/telemetry');
  static const _logChannel = EventChannel('dev.velavpn.vela_vpn/logs');

  final _telemetryCtrl = StreamController<CoreTelemetry>.broadcast();
  final _logCtrl = StreamController<CoreLogEntry>.broadcast();

  CoreTelemetry _current = const CoreTelemetry(mode: ConnectionMode.tun);
  StreamSubscription<dynamic>? _telemetrySub;
  StreamSubscription<dynamic>? _logSub;
  bool _initialized = false;

  @override
  Stream<CoreTelemetry> get telemetryStream => _telemetryCtrl.stream;

  @override
  Stream<CoreLogEntry> get logStream => _logCtrl.stream;

  @override
  CoreTelemetry get currentTelemetry => _current;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _telemetrySub = _telemetryChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          final parsed = CoreTelemetry.fromJson(Map<String, dynamic>.from(event));
          _current = parsed;
          if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(parsed);
        }
      },
      onError: (_) {},
    );

    _logSub = _logChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          final entry = CoreLogEntry.fromJson(Map<String, dynamic>.from(event));
          if (!_logCtrl.isClosed) _logCtrl.add(entry);
        } else if (event is String && !_logCtrl.isClosed) {
          _logCtrl.add(CoreLogEntry(
            timestamp: DateTime.now().toIso8601String(),
            stream: 'libbox',
            line: event,
          ));
        }
      },
      onError: (_) {},
    );

    try {
      final statusMap = await _methodChannel.invokeMapMethod<String, dynamic>('getStatus');
      if (statusMap != null) {
        _current = CoreTelemetry.fromJson(statusMap);
        if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(_current);
      }
    } catch (_) {}
  }

  @override
  Future<void> connect({
    required VpnProfile profile,
    VpnProfile? sensitiveProfile,
    VpnProfile? detourProfile,
    List<VpnProfile> failoverProfiles = const [],
    required AppSettings settings,
    required RoutingSettings routing,
  }) async {
    await initialize();
    final ruleSetPaths = await RuleSetAssets.ensureRuleSetPaths();
    final configJson = SingBoxConfigBuilder.buildJsonString(
      profile: profile,
      sensitiveProfile: sensitiveProfile,
      detourProfile: detourProfile,
      failoverProfiles: failoverProfiles,
      ruleSetPaths: ruleSetPaths,
      settings: settings,
      routing: routing,
      mode: ConnectionMode.tun,
      forAndroid: true,
    );

    _current = CoreTelemetry(
      status: ConnectionStateStatus.connecting,
      mode: ConnectionMode.tun,
      coreVersion: _current.coreVersion,
    );
    if (!_telemetryCtrl.isClosed) _telemetryCtrl.add(_current);

    await _methodChannel.invokeMethod<void>('startVpn', {
      'config': configJson,
      'profileName': profile.name,
      'clashPort': settings.clashPort,
      'bootAutoConnect': settings.autoConnect,
    });
  }

  @override
  Future<void> disconnect() async {
    await _methodChannel.invokeMethod<void>('stopVpn');
  }

  @override
  Future<void> requestElevation() async {}

  @override
  Future<List<ActiveConnection>> fetchActiveConnections() async {
    try {
      final raw = await _methodChannel.invokeMethod<String>('getConnections');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = decoded['connections'] as List? ?? const [];
      return list
          .map((e) => ActiveConnection.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> closeAllConnections() async {
    try {
      await _methodChannel.invokeMethod<void>('closeAllConnections');
    } catch (_) {}
  }

  @override
  Future<Map<String, int>> pingProfiles(
    List<VpnProfile> profiles, {
    int timeoutMs = 3000,
  }) async {
    final results = <String, int>{};
    const batchSize = 8;
    for (var i = 0; i < profiles.length; i += batchSize) {
      final chunk = profiles.skip(i).take(batchSize);
      await Future.wait(chunk.map((p) async {
        final sw = Stopwatch()..start();
        try {
          final sock = await Socket.connect(
            p.server,
            p.port,
            timeout: Duration(milliseconds: timeoutMs),
          );
          sw.stop();
          await sock.close();
          results[p.id] = sw.elapsedMilliseconds < 1 ? 1 : sw.elapsedMilliseconds;
        } catch (_) {
          results[p.id] = -1;
        }
      }));
    }
    return results;
  }

  @override
  Future<List<InstalledAppInfo>> fetchInstalledApps() async {
    try {
      final raw = await _methodChannel.invokeListMethod<Map<dynamic, dynamic>>(
        'getInstalledApps',
      );
      if (raw == null) return const [];
      return raw
          .map((e) => InstalledAppInfo.fromMap(Map<String, dynamic>.from(e)))
          .where((app) => app.packageName.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Stream<MapEntry<String, int>> pingProfilesRealStream(
    List<VpnProfile> profiles, {
    required String testUrl,
    int timeoutMs = 4500,
  }) async* {
    const batchSize = 5;
    for (var i = 0; i < profiles.length; i += batchSize) {
      final chunk = profiles.skip(i).take(batchSize).toList();
      final nodes = chunk.map(SingBoxConfigBuilder.buildProbeNode).toList();
      try {
        final raw = await _methodChannel.invokeMapMethod<String, int>(
          'pingBatchReal',
          {
            'nodesJson': jsonEncode(nodes),
            'testUrl': testUrl,
            'timeoutMs': timeoutMs,
          },
        );
        if (raw != null && raw.isNotEmpty) {
          for (final p in chunk) {
            yield MapEntry(p.id, raw[p.id] ?? -1);
          }
          continue;
        }
      } catch (_) {
        // Fallback to TLS/TCP handshake latency if native probe fails
      }

      final fallbackResults = await Future.wait(chunk.map((p) async {
        final sw = Stopwatch()..start();
        try {
          if (p.tlsSecurity != SecurityType.none &&
              p.protocol != VpnProtocol.hysteria2 &&
              p.protocol != VpnProtocol.tuic &&
              p.protocol != VpnProtocol.wireguard) {
            final sock = await SecureSocket.connect(
              p.server,
              p.port,
              onBadCertificate: (_) => true,
              timeout: Duration(milliseconds: timeoutMs),
            );
            sw.stop();
            await sock.close();
          } else {
            final sock = await Socket.connect(
              p.server,
              p.port,
              timeout: Duration(milliseconds: timeoutMs),
            );
            sw.stop();
            await sock.close();
          }
          return MapEntry(
            p.id,
            sw.elapsedMilliseconds < 1 ? 1 : sw.elapsedMilliseconds,
          );
        } catch (_) {
          return MapEntry(p.id, -1);
        }
      }));
      for (final entry in fallbackResults) {
        yield entry;
      }
    }
  }

  @override
  Future<ExitIpInfo> checkExitIp() async {
    const providers = [
      ('ipwho.is', 'https://ipwho.is/'),
      ('ipinfo.io', 'https://ipinfo.io/json'),
      ('ipify.org', 'https://api.ipify.org?format=json'),
    ];
    Object? lastErr;
    for (final (name, url) in providers) {
      try {
        final resp = await http
            .get(Uri.parse(url), headers: const {'User-Agent': 'VelaVPN/1.0'})
            .timeout(const Duration(seconds: 6));
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('$name returned ${resp.statusCode}');
        }
        final raw = jsonDecode(resp.body) as Map<String, dynamic>;
        final ip = (raw['ip'] as String? ?? '').trim();
        if (ip.isEmpty) throw Exception('$name returned empty IP');

        if (name == 'ipwho.is') {
          final conn = Map<String, dynamic>.from(
            raw['connection'] as Map? ?? const {},
          );
          return ExitIpInfo(
            ip: ip,
            country: raw['country'] as String? ?? '',
            countryCode: raw['country_code'] as String? ?? '',
            city: raw['city'] as String? ?? '',
            isp: conn['isp'] as String? ?? '',
            org: conn['org'] as String? ?? '',
            asn: (conn['asn'] as num?)?.toInt() ?? 0,
            viaProxy: _current.status == ConnectionStateStatus.connected,
            provider: name,
            checkedAt: DateTime.now(),
          );
        }
        if (name == 'ipinfo.io') {
          final cc = raw['country'] as String? ?? '';
          return ExitIpInfo(
            ip: ip,
            country: cc,
            countryCode: cc,
            city: raw['city'] as String? ?? '',
            isp: raw['org'] as String? ?? '',
            org: raw['org'] as String? ?? '',
            viaProxy: _current.status == ConnectionStateStatus.connected,
            provider: name,
            checkedAt: DateTime.now(),
          );
        }
        return ExitIpInfo(
          ip: ip,
          viaProxy: _current.status == ConnectionStateStatus.connected,
          provider: name,
          checkedAt: DateTime.now(),
        );
      } catch (e) {
        lastErr = e;
      }
    }
    throw Exception('IP check failed: $lastErr');
  }

  @override
  Future<int> testActiveProxyDelay(String testUrl, {int timeoutMs = 5000}) async {
    try {
      final delay = await _methodChannel.invokeMethod<int>('testDelay', {
        'url': testUrl,
        'timeoutMs': timeoutMs,
      });
      return delay ?? -1;
    } catch (_) {
      return -1;
    }
  }

  @override
  Future<List<CoreLogEntry>> fetchRecentLogs() async {
    try {
      final list = await _methodChannel.invokeListMethod<String>('getLogs') ?? const [];
      return list
          .map((line) => CoreLogEntry(
                timestamp: '',
                stream: 'libbox',
                line: line,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> clearLogs() async {
    try {
      await _methodChannel.invokeMethod<void>('clearLogs');
    } catch (_) {}
  }

  @override
  Future<List<String>> fetchRunningProcesses() async => const [];

  @override
  Future<bool> getRunAtStartup() async => false;

  @override
  Future<void> setRunAtStartup(bool enabled, String executablePath) async {}

  @override
  Future<void> setBootAutoConnect(bool enabled) async {
    try {
      await _methodChannel.invokeMethod<void>(
        'setBootAutoConnect',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await _telemetrySub?.cancel();
    await _logSub?.cancel();
    await _telemetryCtrl.close();
    await _logCtrl.close();
  }
}
