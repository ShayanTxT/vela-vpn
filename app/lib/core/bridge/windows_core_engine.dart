import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../config/ruleset_assets.dart';
import '../config/singbox_config_builder.dart';
import '../models/vpn_models.dart';
import 'vpn_engine.dart';

class WindowsCoreEngine implements VpnEngine {
  final _telemetryCtrl = StreamController<CoreTelemetry>.broadcast();
  final _logCtrl = StreamController<CoreLogEntry>.broadcast();

  CoreTelemetry _current = const CoreTelemetry();
  Process? _coreProcess;
  String? _baseUrl;
  String? _token;
  final http.Client _http = http.Client();
  Timer? _pollTimer;
  HttpClient? _sseClient;
  StreamSubscription<String>? _sseSub;
  bool _disposed = false;
  bool _initialized = false;

  @override
  Stream<CoreTelemetry> get telemetryStream => _telemetryCtrl.stream;

  @override
  Stream<CoreLogEntry> get logStream => _logCtrl.stream;

  @override
  CoreTelemetry get currentTelemetry => _current;

  @override
  Future<void> initialize() async {
    if (_initialized && _baseUrl != null) return;
    await _spawnCore();
    _initialized = true;
    _startPolling();
    _startLogStream();
  }

  Future<void> _spawnCore() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final corePath = _resolveBinaryPath(
      exeDir: exeDir,
      fileName: 'vela-core.exe',
    );
    final singBoxPath = _resolveBinaryPath(
      exeDir: exeDir,
      fileName: 'sing-box.exe',
    );

    if (corePath == null) {
      _updateTelemetry(
        const CoreTelemetry(
          status: ConnectionStateStatus.error,
          lastError: 'vela-core.exe not found. Run core build script first.',
        ),
      );
      return;
    }

    final args = <String>[
      '--listen',
      '127.0.0.1:0',
      '--parent-pid',
      '$pid',
      if (singBoxPath != null) ...['--singbox', singBoxPath],
    ];

    final proc = await Process.start(
      corePath,
      args,
      mode: ProcessStartMode.normal,
    );
    _coreProcess = proc;

    final readyCompleter = Completer<Map<String, dynamic>>();
    proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      if (!readyCompleter.isCompleted) {
        try {
          final parsed = jsonDecode(line) as Map<String, dynamic>;
          if (parsed['event'] == 'ready') {
            readyCompleter.complete(parsed);
          }
        } catch (_) {
          // Ignore non-JSON preamble
        }
      }
    });

    proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      _emitLog('core-stderr', line);
    });

    final ready = await readyCompleter.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => throw TimeoutException('vela-core failed to start in time'),
    );

    _baseUrl = 'http://${ready['addr']}';
    _token = ready['token'] as String?;

    await _refreshStatus();
  }

  String? _resolveBinaryPath({
    required String exeDir,
    required String fileName,
  }) {
    final cwd = Directory.current.path;
    final candidates = <String>[
      p.join(exeDir, fileName),
      p.join(exeDir, 'bin', fileName),
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin', fileName),
      p.join(cwd, 'assets', 'bin', fileName),
      p.join(cwd, '..', 'core', 'bin', fileName),
      p.join(cwd, 'core', 'bin', fileName),
    ];
    for (final c in candidates) {
      final normalized = p.normalize(c);
      if (File(normalized).existsSync()) {
        return normalized;
      }
    }
    return null;
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (_disposed || _baseUrl == null) return;
      await _refreshStatus();
    });
  }

  Future<void> _refreshStatus() async {
    if (_baseUrl == null) return;
    try {
      final resp = await _http
          .get(Uri.parse('$_baseUrl/status'), headers: _headers)
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        _updateTelemetry(CoreTelemetry.fromJson(json));
      }
    } catch (_) {
      // Ignore transient poll errors during elevation relaunch
    }
  }

  void _startLogStream() {
    if (_baseUrl == null || _disposed) return;
    _sseSub?.cancel();
    _sseClient?.close(force: true);

    final client = HttpClient();
    _sseClient = client;
    final tokenParam = _token != null ? '?token=${Uri.encodeQueryComponent(_token!)}' : '';
    final uri = Uri.parse('$_baseUrl/logs/stream$tokenParam');

    unawaited(() async {
      try {
        final req = await client.getUrl(uri);
        final resp = await req.close();
        _sseSub = resp
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
          (line) {
            if (!line.startsWith('data: ')) return;
            try {
              final map = jsonDecode(line.substring(6)) as Map<String, dynamic>;
              if (!_logCtrl.isClosed) {
                _logCtrl.add(CoreLogEntry.fromJson(map));
              }
            } catch (_) {}
          },
          onError: (_) {},
        );
      } catch (_) {}
    }());
  }

  void _emitLog(String stream, String line) {
    if (!_logCtrl.isClosed) {
      _logCtrl.add(CoreLogEntry(
        timestamp: DateTime.now().toIso8601String(),
        stream: stream,
        line: line,
      ));
    }
  }

  void _updateTelemetry(CoreTelemetry next) {
    _current = next;
    if (!_telemetryCtrl.isClosed) {
      _telemetryCtrl.add(next);
    }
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
    if (_baseUrl == null) {
      throw StateError(_current.lastError ?? 'Windows core is unavailable');
    }

    final ruleSetPaths = await RuleSetAssets.ensureRuleSetPaths();
    final clashSecret = _token ?? '';
    final config = SingBoxConfigBuilder.build(
      profile: profile,
      sensitiveProfile: sensitiveProfile,
      detourProfile: detourProfile,
      failoverProfiles: failoverProfiles,
      ruleSetPaths: ruleSetPaths,
      settings: settings,
      routing: routing,
      mode: settings.connectionMode,
      clashSecret: clashSecret,
      forAndroid: false,
    );

    final modeStr = switch (settings.connectionMode) {
      ConnectionMode.systemProxy => 'system_proxy',
      ConnectionMode.tun => 'tun',
      ConnectionMode.manual => 'manual',
    };

    _updateTelemetry(CoreTelemetry(
      status: ConnectionStateStatus.connecting,
      mode: settings.connectionMode,
      isAdmin: _current.isAdmin,
      coreVersion: _current.coreVersion,
    ));

    final resp = await _http
        .post(
          Uri.parse('$_baseUrl/connect'),
          headers: _headers,
          body: jsonEncode({
            'config': config,
            'mode': modeStr,
            'proxyHost': '127.0.0.1',
            'proxyPort': settings.mixedPort,
            'clashPort': settings.clashPort,
            'clashSecret': clashSecret,
            'killSwitch': routing.killSwitch,
          }),
        )
        .timeout(const Duration(seconds: 15));

    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode == 409 && body['code'] == 'ELEVATION_REQUIRED') {
      _updateTelemetry(CoreTelemetry(
        status: ConnectionStateStatus.disconnected,
        mode: settings.connectionMode,
        isAdmin: false,
        coreVersion: _current.coreVersion,
      ));
      throw const ElevationRequiredException();
    }
    if (resp.statusCode >= 400) {
      final errMsg = body['error'] as String? ?? 'Connect failed (${resp.statusCode})';
      _updateTelemetry(CoreTelemetry(
        status: ConnectionStateStatus.error,
        mode: settings.connectionMode,
        isAdmin: _current.isAdmin,
        coreVersion: _current.coreVersion,
        lastError: errMsg,
      ));
      throw Exception(errMsg);
    }

    _updateTelemetry(CoreTelemetry.fromJson(body));
  }

  @override
  Future<void> disconnect() async {
    if (_baseUrl == null) return;
    final resp = await _http
        .post(Uri.parse('$_baseUrl/disconnect'), headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode == 200) {
      _updateTelemetry(
        CoreTelemetry.fromJson(jsonDecode(resp.body) as Map<String, dynamic>),
      );
    }
  }

  @override
  Future<void> requestElevation() async {
    await initialize();
    if (_baseUrl == null) return;

    final resp = await _http
        .post(Uri.parse('$_baseUrl/elevate'), headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode >= 400) {
      final err = jsonDecode(resp.body)['error'] ?? 'Elevation cancelled or failed';
      throw Exception(err.toString());
    }

    // Wait for elevated instance to take over the same addr & token.
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      try {
        final h = await _http
            .get(Uri.parse('$_baseUrl/health'), headers: _headers)
            .timeout(const Duration(seconds: 1));
        if (h.statusCode == 200) {
          final data = jsonDecode(h.body) as Map<String, dynamic>;
          if (data['isAdmin'] == true) {
            await _refreshStatus();
            _startLogStream();
            return;
          }
        }
      } catch (_) {}
    }
    throw Exception('Timed out waiting for elevated core process');
  }

  @override
  Future<List<ActiveConnection>> fetchActiveConnections() async {
    if (_baseUrl == null) return const [];
    final resp = await _http
        .get(Uri.parse('$_baseUrl/connections'), headers: _headers)
        .timeout(const Duration(seconds: 4));
    if (resp.statusCode != 200) return const [];
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final list = json['connections'] as List? ?? const [];
    return list
        .map((e) => ActiveConnection.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<List<InstalledAppInfo>> fetchInstalledApps() async => const [];

  @override
  Future<void> setBootAutoConnect(bool enabled) async {}

  @override
  Future<void> closeAllConnections() async {
    if (_baseUrl == null) return;
    await _http
        .delete(Uri.parse('$_baseUrl/connections'), headers: _headers)
        .timeout(const Duration(seconds: 4));
  }

  @override
  Future<List<String>> fetchRunningProcesses() async {
    await initialize();
    if (_baseUrl == null) return const [];
    try {
      final resp = await _http
          .get(Uri.parse('$_baseUrl/processes'), headers: _headers)
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode != 200) return const [];
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return (data['processes'] as List?)?.map((e) => e.toString()).toList() ??
          const [];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> getRunAtStartup() async {
    await initialize();
    if (_baseUrl == null) return false;
    try {
      final resp = await _http
          .get(Uri.parse('$_baseUrl/startup'), headers: _headers)
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode != 200) return false;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return data['enabled'] as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setRunAtStartup(bool enabled, String executablePath) async {
    await initialize();
    if (_baseUrl == null) return;
    final resp = await _http
        .post(
          Uri.parse('$_baseUrl/startup'),
          headers: _headers,
          body: jsonEncode({
            'enabled': enabled,
            'executablePath': executablePath,
          }),
        )
        .timeout(const Duration(seconds: 4));
    if (resp.statusCode >= 400) {
      final err = jsonDecode(resp.body)['error'] ?? 'Failed to update startup setting';
      throw Exception(err.toString());
    }
  }

  @override
  Future<Map<String, int>> pingProfiles(
    List<VpnProfile> profiles, {
    int timeoutMs = 3000,
  }) async {
    await initialize();
    if (_baseUrl == null) return const {};
    final targets = profiles
        .map((p) => {'id': p.id, 'host': p.server, 'port': p.port})
        .toList();
    final resp = await _http
        .post(
          Uri.parse('$_baseUrl/ping'),
          headers: _headers,
          body: jsonEncode({
            'targets': targets,
            'timeoutMs': timeoutMs,
            'workers': 16,
          }),
        )
        .timeout(Duration(milliseconds: timeoutMs + 5000));
    if (resp.statusCode != 200) return const {};
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final results = data['results'] as List? ?? const [];
    return {
      for (final item in results)
        (item['id'] as String): (item['latencyMs'] as num).toInt(),
    };
  }

  @override
  Stream<MapEntry<String, int>> pingProfilesRealStream(
    List<VpnProfile> profiles, {
    required String testUrl,
    int timeoutMs = 4500,
  }) async* {
    await initialize();
    if (_baseUrl == null || profiles.isEmpty) return;

    final nodes = profiles.map(SingBoxConfigBuilder.buildProbeNode).toList();
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('$_baseUrl/ping/real'));
      req.headers.set('Content-Type', 'application/json');
      if (_token != null) {
        req.headers.set('Authorization', 'Bearer $_token');
      }
      req.write(jsonEncode({
        'nodes': nodes,
        'testUrl': testUrl,
        'timeoutMs': timeoutMs,
      }));
      final resp = await req.close().timeout(
            Duration(milliseconds: timeoutMs + 15000),
          );
      if (resp.statusCode != 200) return;

      await for (final line
          in resp.transform(utf8.decoder).transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        try {
          final map = jsonDecode(trimmed) as Map<String, dynamic>;
          final id = map['id'] as String?;
          final ms = (map['latencyMs'] as num?)?.toInt();
          if (id != null && ms != null) {
            yield MapEntry(id, ms);
          }
        } catch (_) {}
      }
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<ExitIpInfo> checkExitIp() async {
    await initialize();
    if (_baseUrl == null) {
      throw StateError('Core is unavailable');
    }
    final resp = await _http
        .get(Uri.parse('$_baseUrl/ipcheck'), headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw Exception('IP check failed (${resp.statusCode})');
    }
    return ExitIpInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  @override
  Future<int> testActiveProxyDelay(
    String testUrl, {
    int timeoutMs = 5000,
  }) async {
    if (_baseUrl == null) return -1;
    final resp = await _http
        .post(
          Uri.parse('$_baseUrl/delay'),
          headers: _headers,
          body: jsonEncode({
            'tag': 'proxy',
            'url': testUrl,
            'timeoutMs': timeoutMs,
          }),
        )
        .timeout(Duration(milliseconds: timeoutMs + 2500));
    if (resp.statusCode != 200) return -1;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return (data['delayMs'] as num?)?.toInt() ?? -1;
  }

  @override
  Future<List<CoreLogEntry>> fetchRecentLogs() async {
    if (_baseUrl == null) return const [];
    final resp = await _http
        .get(Uri.parse('$_baseUrl/logs'), headers: _headers)
        .timeout(const Duration(seconds: 3));
    if (resp.statusCode != 200) return const [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final entries = data['entries'] as List? ?? const [];
    return entries
        .map((e) => CoreLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<void> clearLogs() async {
    if (_baseUrl == null) return;
    await _http
        .delete(Uri.parse('$_baseUrl/logs'), headers: _headers)
        .timeout(const Duration(seconds: 3));
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _pollTimer?.cancel();
    await _sseSub?.cancel();
    _sseClient?.close(force: true);
    if (_baseUrl != null) {
      try {
        await _http
            .post(Uri.parse('$_baseUrl/shutdown'), headers: _headers)
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    _coreProcess?.kill();
    _http.close();
    await _telemetryCtrl.close();
    await _logCtrl.close();
  }
}
