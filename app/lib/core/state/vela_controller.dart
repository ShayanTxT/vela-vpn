import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../bridge/vpn_engine.dart';
import '../models/vpn_models.dart';
import '../parser/uri_parser.dart';
import '../storage/app_storage.dart';
import '../subscription/subscription_parser.dart';

class SpeedSample {
  final int upBps;
  final int downBps;
  const SpeedSample(this.upBps, this.downBps);
}

class VelaController extends ChangeNotifier {
  static const String manualGroupId = '__manual__';

  final VpnEngine engine;
  final AppStorage storage;
  final SubscriptionService subscriptionService;
  final _uuid = const Uuid();

  List<VpnProfile> _profiles = [];
  List<SubscriptionGroup> _subscriptions = [];
  RoutingSettings _routing = const RoutingSettings();
  AppSettings _settings = const AppSettings();
  String? _selectedProfileId;
  String? _activeGroupFilter;

  CoreTelemetry _telemetry = const CoreTelemetry();
  final ListQueue<CoreLogEntry> _logs = ListQueue<CoreLogEntry>(350);
  final ListQueue<SpeedSample> _speedHistory = ListQueue<SpeedSample>(45);

  bool _isBusy = false;
  bool _isPinging = false;
  int _pingTested = 0;
  int _pingTotal = 0;
  bool _isRefreshingSubs = false;
  int? _activeRealDelayMs;
  ExitIpInfo? _exitIp;
  String? _lastConnectedExitIp;
  bool _exitIpChangedAlert = false;
  bool _isCheckingIp = false;
  String? _bannerMessage;

  StreamSubscription<CoreTelemetry>? _telemetrySub;
  StreamSubscription<CoreLogEntry>? _logSub;
  Timer? _subAutoTimer;

  VelaController({
    VpnEngine? engine,
    AppStorage? storage,
    SubscriptionService? subscriptionService,
  })  : engine = engine ?? VpnEngine.createPlatformEngine(),
        storage = storage ?? AppStorage(),
        subscriptionService = subscriptionService ?? SubscriptionService() {
    for (var i = 0; i < 30; i++) {
      _speedHistory.add(const SpeedSample(0, 0));
    }
  }

  List<VpnProfile> get profiles => List.unmodifiable(_profiles);
  List<SubscriptionGroup> get subscriptions => List.unmodifiable(_subscriptions);
  RoutingSettings get routing => _routing;
  AppSettings get settings => _settings;
  String? get selectedProfileId => _selectedProfileId;
  String? get activeGroupFilter => _activeGroupFilter;
  CoreTelemetry get telemetry => _telemetry;
  List<CoreLogEntry> get logs => _logs.toList(growable: false);
  List<SpeedSample> get speedHistory => _speedHistory.toList(growable: false);
  bool get isBusy => _isBusy;
  bool get isPinging => _isPinging;
  int get pingTested => _pingTested;
  int get pingTotal => _pingTotal;
  bool get isRefreshingSubs => _isRefreshingSubs;
  int? get activeRealDelayMs => _activeRealDelayMs;
  ExitIpInfo? get exitIp => _exitIp;
  bool get exitIpChangedAlert => _exitIpChangedAlert;
  bool get isCheckingIp => _isCheckingIp;
  String? get bannerMessage => _bannerMessage;

  bool get isPersian => _settings.languageCode == 'fa';

  VpnProfile? get selectedProfile {
    if (_profiles.isEmpty) return null;
    if (_selectedProfileId != null) {
      for (final p in _profiles) {
        if (p.id == _selectedProfileId) return p;
      }
    }
    return _profiles.firstWhere(
      (p) => !p.isInfoNode,
      orElse: () => _profiles.first,
    );
  }

  VpnProfile? get sensitiveProfile {
    final id = _routing.sensitiveProfileId;
    if (id == null) return null;
    for (final p in _profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  VpnProfile? resolveDetourProfile(VpnProfile profile) {
    final id = profile.detourProfileId;
    if (id == null || id == profile.id) return null;
    for (final p in _profiles) {
      if (p.id == id && !p.isInfoNode) return p;
    }
    return null;
  }

  List<VpnProfile> failoverCandidatesFor(VpnProfile profile) {
    if (!_routing.autoFailover) return const [];
    final pool = profile.subscriptionId != null
        ? profilesForGroup(profile.subscriptionId)
        : _profiles;
    final candidates = pool
        .where((p) =>
            !p.isInfoNode &&
            p.id != profile.id &&
            p.id != profile.detourProfileId)
        .toList();
    candidates.sort((a, b) {
      final la = (a.latencyMs ?? 999999) > 0 ? a.latencyMs! : 999999;
      final lb = (b.latencyMs ?? 999999) > 0 ? b.latencyMs! : 999999;
      return la.compareTo(lb);
    });
    return candidates.take(5).toList();
  }

  List<VpnProfile> profilesForGroup(String? groupId) {
    if (groupId == null) return profiles;
    if (groupId == manualGroupId) {
      return _profiles.where((p) => p.subscriptionId == null).toList();
    }
    return _profiles.where((p) => p.subscriptionId == groupId).toList();
  }

  void setGroupFilter(String? groupId) {
    _activeGroupFilter = groupId;
    notifyListeners();
  }

  Future<void> init() async {
    _profiles = await storage.loadProfiles();
    _subscriptions = await storage.loadSubscriptions();
    _routing = await storage.loadRouting();
    _settings = await storage.loadSettings();
    _selectedProfileId = await storage.loadSelectedProfileId();

    if (Platform.isAndroid && _settings.connectionMode != ConnectionMode.tun) {
      _settings = _settings.copyWith(connectionMode: ConnectionMode.tun);
    }

    if (_selectedProfileId == null && _profiles.isNotEmpty) {
      _selectedProfileId = selectedProfile?.id;
    }

    _telemetrySub = engine.telemetryStream.listen((t) {
      final wasConnected = _telemetry.status == ConnectionStateStatus.connected;
      _telemetry = t;
      if (t.status == ConnectionStateStatus.connected) {
        if (_speedHistory.length >= 45) _speedHistory.removeFirst();
        _speedHistory.add(SpeedSample(t.upBps, t.downBps));
        if (!wasConnected) {
          unawaited(refreshExitIp());
        }
      } else if (t.status == ConnectionStateStatus.disconnected) {
        _activeRealDelayMs = null;
        if (wasConnected) {
          _exitIp = null;
        }
      }
      notifyListeners();
    });

    _logSub = engine.logStream.listen((entry) {
      if (_logs.length >= 350) _logs.removeFirst();
      _logs.add(entry);
      notifyListeners();
    });

    notifyListeners();

    try {
      await engine.initialize();
      final recent = await engine.fetchRecentLogs();
      for (final item in recent) {
        if (_logs.length >= 350) _logs.removeFirst();
        _logs.add(item);
      }
      _telemetry = engine.currentTelemetry;
      if (Platform.isWindows) {
        final startupState = await engine.getRunAtStartup();
        if (startupState != _settings.runAtStartup) {
          _settings = _settings.copyWith(runAtStartup: startupState);
        }
      }
      notifyListeners();
    } catch (e) {
      _bannerMessage = e.toString();
      notifyListeners();
    }

    _startSubscriptionAutoTimer();

    if (_settings.autoConnect &&
        selectedProfile != null &&
        _telemetry.status == ConnectionStateStatus.disconnected) {
      await connect();
    }
  }

  void _startSubscriptionAutoTimer() {
    _subAutoTimer?.cancel();
    _subAutoTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => unawaited(_checkDueSubscriptions()),
    );
  }

  Future<void> _checkDueSubscriptions() async {
    if (_isRefreshingSubs || _subscriptions.isEmpty) return;
    final now = DateTime.now();
    for (final sub in List<SubscriptionGroup>.from(_subscriptions)) {
      if (sub.autoUpdateHours <= 0) continue;
      final last = sub.lastUpdatedAt;
      if (last == null || now.difference(last).inHours >= sub.autoUpdateHours) {
        try {
          await refreshSubscription(sub.id);
        } catch (_) {}
      }
    }
  }

  void dismissIpChangeAlert() {
    _exitIpChangedAlert = false;
    notifyListeners();
  }

  void clearBanner() {
    _bannerMessage = null;
    notifyListeners();
  }

  Future<void> toggleConnection({
    Future<bool> Function()? onElevationPrompt,
  }) async {
    if (_isBusy) return;
    if (_telemetry.status == ConnectionStateStatus.connected ||
        _telemetry.status == ConnectionStateStatus.connecting) {
      await disconnect();
    } else {
      await connect(onElevationPrompt: onElevationPrompt);
    }
  }

  Future<void> connect({
    Future<bool> Function()? onElevationPrompt,
  }) async {
    final profile = selectedProfile;
    if (profile == null) {
      _bannerMessage = isPersian
          ? 'ابتدا حداقل یک سرور یا سابسکریپشن اضافه کنید.'
          : 'Please add at least one server profile first.';
      notifyListeners();
      return;
    }

    _isBusy = true;
    _bannerMessage = null;
    notifyListeners();

    try {
      await engine.connect(
        profile: profile,
        sensitiveProfile: sensitiveProfile,
        detourProfile: resolveDetourProfile(profile),
        failoverProfiles: failoverCandidatesFor(profile),
        settings: _settings,
        routing: _routing,
      );
      unawaited(refreshExitIp());
    } on ElevationRequiredException {
      if (onElevationPrompt != null && await onElevationPrompt()) {
        await engine.requestElevation();
        await engine.connect(
          profile: profile,
          sensitiveProfile: sensitiveProfile,
          detourProfile: resolveDetourProfile(profile),
          failoverProfiles: failoverCandidatesFor(profile),
          settings: _settings,
          routing: _routing,
        );
        unawaited(refreshExitIp());
      } else {
        _bannerMessage = isPersian
            ? 'حالت TUN در ویندوز نیازمند دسترسی Administrator است.'
            : 'TUN mode requires Administrator privileges on Windows.';
      }
    } catch (e) {
      _bannerMessage = e.toString();
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _isBusy = true;
    notifyListeners();
    try {
      await engine.disconnect();
      _exitIp = null;
    } catch (e) {
      _bannerMessage = e.toString();
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> selectProfile(String id) async {
    _selectedProfileId = id;
    await storage.saveSelectedProfileId(id);
    notifyListeners();

    if (_telemetry.status == ConnectionStateStatus.connected) {
      await connect();
    }
  }

  Future<int> importFromText(String rawInput, {String? customSubName}) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return 0;

    if (!trimmed.contains('\n') &&
        (trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
        !trimmed.contains('#') &&
        Uri.tryParse(trimmed)?.hasAuthority == true) {
      final sub = await addSubscription(
        name: customSubName ?? _guessSubName(trimmed),
        url: trimmed,
      );
      _activeGroupFilter = sub.id;
      notifyListeners();
      return _profiles.where((p) => p.subscriptionId == sub.id).length;
    }

    final parsed = parseManyProfiles(trimmed);
    if (parsed.isEmpty) {
      throw FormatException(
        isPersian
            ? 'هیچ کانفیگ معتبری در متن ورودی پیدا نشد.'
            : 'No valid VPN configurations found in input.',
      );
    }

    _profiles = [..._profiles, ...parsed];
    if (_selectedProfileId == null) {
      final real = parsed.where((p) => !p.isInfoNode).toList();
      _selectedProfileId = real.isNotEmpty ? real.first.id : parsed.first.id;
    }
    await storage.saveProfiles(_profiles);
    await storage.saveSelectedProfileId(_selectedProfileId);
    notifyListeners();
    return parsed.length;
  }

  Future<void> addManualProfile(VpnProfile profile) async {
    final idx = _profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      _profiles[idx] = profile;
    } else {
      _profiles = [..._profiles, profile];
      _selectedProfileId ??= profile.id;
    }
    await storage.saveProfiles(_profiles);
    await storage.saveSelectedProfileId(_selectedProfileId);
    notifyListeners();

    if (_telemetry.status == ConnectionStateStatus.connected &&
        _selectedProfileId == profile.id) {
      await connect();
    }
  }

  Future<void> deleteProfile(String id) async {
    final wasSelected = _selectedProfileId == id;
    _profiles = _profiles.where((p) => p.id != id).toList();
    if (_routing.sensitiveProfileId == id) {
      _routing = _routing.copyWith(clearSensitiveProfile: true);
      await storage.saveRouting(_routing);
    }
    if (wasSelected) {
      _selectedProfileId = _profiles.isNotEmpty ? selectedProfile?.id : null;
      await storage.saveSelectedProfileId(_selectedProfileId);
      if (_telemetry.status == ConnectionStateStatus.connected) {
        await disconnect();
      }
    }
    await storage.saveProfiles(_profiles);
    notifyListeners();
  }

  Future<SubscriptionGroup> addSubscription({
    required String name,
    required String url,
  }) async {
    final sub = SubscriptionGroup(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? _guessSubName(url) : name.trim(),
      url: url.trim(),
    );
    _subscriptions = [..._subscriptions, sub];
    await storage.saveSubscriptions(_subscriptions);
    _activeGroupFilter = sub.id;
    notifyListeners();
    await refreshSubscription(sub.id);
    return _subscriptions.firstWhere((s) => s.id == sub.id);
  }

  Future<void> renameSubscription(String subId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    _subscriptions = _subscriptions
        .map((s) => s.id == subId ? s.copyWith(name: trimmed) : s)
        .toList();
    await storage.saveSubscriptions(_subscriptions);
    notifyListeners();
  }

  Future<void> updateSubscriptionInterval(String subId, int hours) async {
    _subscriptions = _subscriptions
        .map((s) => s.id == subId ? s.copyWith(autoUpdateHours: hours) : s)
        .toList();
    await storage.saveSubscriptions(_subscriptions);
    notifyListeners();
  }

  Future<void> refreshSubscription(String subId) async {
    final idx = _subscriptions.indexWhere((s) => s.id == subId);
    if (idx < 0) return;
    final sub = _subscriptions[idx];

    _isRefreshingSubs = true;
    notifyListeners();
    try {
      final result = await subscriptionService.fetchSubscription(
        sub.url,
        subscriptionId: sub.id,
      );

      final updatedSub = sub.copyWith(
        name: (sub.name == _guessSubName(sub.url) && result.title != null)
            ? result.title
            : sub.name,
        lastUpdatedAt: DateTime.now(),
        uploadBytes: result.userInfo?.uploadBytes,
        downloadBytes: result.userInfo?.downloadBytes,
        totalBytes: result.userInfo?.totalBytes,
        expireEpochSeconds: result.userInfo?.expireEpochSeconds,
        clearError: true,
      );
      _subscriptions[idx] = updatedSub;

      final others = _profiles.where((p) => p.subscriptionId != sub.id).toList();
      _profiles = [...others, ...result.profiles];

      if (_selectedProfileId == null ||
          !_profiles.any((p) => p.id == _selectedProfileId)) {
        final real = _profiles.where((p) => !p.isInfoNode).toList();
        _selectedProfileId = real.isNotEmpty
            ? real.first.id
            : (_profiles.isNotEmpty ? _profiles.first.id : null);
        await storage.saveSelectedProfileId(_selectedProfileId);
      }

      await storage.saveSubscriptions(_subscriptions);
      await storage.saveProfiles(_profiles);
    } catch (e) {
      _subscriptions[idx] = sub.copyWith(lastError: e.toString());
      await storage.saveSubscriptions(_subscriptions);
      rethrow;
    } finally {
      _isRefreshingSubs = false;
      notifyListeners();
    }
  }

  Future<void> refreshAllSubscriptions() async {
    for (final sub in List<SubscriptionGroup>.from(_subscriptions)) {
      try {
        await refreshSubscription(sub.id);
      } catch (_) {}
    }
  }

  Future<void> deleteSubscription(String subId) async {
    _subscriptions = _subscriptions.where((s) => s.id != subId).toList();
    _profiles = _profiles.where((p) => p.subscriptionId != subId).toList();
    if (_activeGroupFilter == subId) {
      _activeGroupFilter = null;
    }
    if (_selectedProfileId != null &&
        !_profiles.any((p) => p.id == _selectedProfileId)) {
      _selectedProfileId = _profiles.isNotEmpty ? selectedProfile?.id : null;
      await storage.saveSelectedProfileId(_selectedProfileId);
    }
    await storage.saveSubscriptions(_subscriptions);
    await storage.saveProfiles(_profiles);
    notifyListeners();
  }

  /// Runs real end-to-end proxy URLTest pings (through sing-box on Windows, TLS/TCP on Android)
  /// with live progressive UI updates, cleanly skipping panel info banner nodes.
  Future<void> pingAllProfiles({
    bool sortByLatency = false,
    String? groupId,
  }) async {
    final scope = groupId == null ? _profiles : profilesForGroup(groupId);
    final targets = scope.where((p) => !p.isInfoNode).toList();
    if (targets.isEmpty || _isPinging) return;

    _isPinging = true;
    _pingTested = 0;
    _pingTotal = targets.length;
    notifyListeners();

    try {
      final seenIds = <String>{};
      await for (final entry in engine.pingProfilesRealStream(
        targets,
        testUrl: _settings.testUrl,
        timeoutMs: 4500,
      )) {
        seenIds.add(entry.key);
        _pingTested++;
        final now = DateTime.now();
        _profiles = _profiles.map((p) {
          if (p.id == entry.key) {
            return p.copyWith(latencyMs: entry.value, lastTestedAt: now);
          }
          return p;
        }).toList();
        notifyListeners();
      }

      if (sortByLatency) {
        _profiles.sort((a, b) {
          if (a.isInfoNode != b.isInfoNode) return a.isInfoNode ? 1 : -1;
          final la = a.latencyMs ?? 999999;
          final lb = b.latencyMs ?? 999999;
          final normA = la < 0 ? 999999 : la;
          final normB = lb < 0 ? 999999 : lb;
          return normA.compareTo(normB);
        });
      }
      await storage.saveProfiles(_profiles);
    } catch (e) {
      _bannerMessage = e.toString();
    } finally {
      _isPinging = false;
      _pingTested = 0;
      _pingTotal = 0;
      notifyListeners();
    }
  }

  Future<void> selectFastestProfile({String? groupId}) async {
    await pingAllProfiles(sortByLatency: true, groupId: groupId);
    final scope = groupId == null ? _profiles : profilesForGroup(groupId);
    final valid = scope
        .where((p) => !p.isInfoNode && (p.latencyMs ?? -1) > 0)
        .toList();
    if (valid.isNotEmpty) {
      valid.sort((a, b) => a.latencyMs!.compareTo(b.latencyMs!));
      await selectProfile(valid.first.id);
    }
  }

  Future<void> testActiveDelay() async {
    if (_telemetry.status != ConnectionStateStatus.connected) return;
    final delay = await engine.testActiveProxyDelay(_settings.testUrl);
    _activeRealDelayMs = delay;
    if (_selectedProfileId != null && delay > 0) {
      _profiles = _profiles.map((p) {
        if (p.id == _selectedProfileId) {
          return p.copyWith(latencyMs: delay, lastTestedAt: DateTime.now());
        }
        return p;
      }).toList();
      await storage.saveProfiles(_profiles);
    }
    notifyListeners();
  }

  Future<void> refreshExitIp() async {
    if (_isCheckingIp) return;
    _isCheckingIp = true;
    notifyListeners();
    try {
      final info = await engine.checkExitIp();
      _exitIp = info;
      if (info.viaProxy && info.ip.isNotEmpty) {
        if (_lastConnectedExitIp != null &&
            _lastConnectedExitIp != info.ip &&
            _routing.strictIpMode) {
          _exitIpChangedAlert = true;
        }
        _lastConnectedExitIp = info.ip;
      }
    } catch (_) {
      // Keep silent if offline or IP API unreachable
    } finally {
      _isCheckingIp = false;
      notifyListeners();
    }
  }

  Future<void> setRunAtStartup(bool enabled) async {
    if (Platform.isWindows) {
      await engine.setRunAtStartup(enabled, Platform.resolvedExecutable);
    }
    _settings = _settings.copyWith(runAtStartup: enabled);
    await storage.saveSettings(_settings);
    notifyListeners();
  }

  Future<void> toggleStrictIpMode() async {
    final next = !_routing.strictIpMode;
    await updateRouting(
      _routing.copyWith(
        strictIpMode: next,
        blockWebRtcLeak: next ? true : _routing.blockWebRtcLeak,
      ),
    );
  }

  Future<void> setSensitiveProfile(String? profileId) async {
    await updateRouting(
      profileId == null
          ? _routing.copyWith(clearSensitiveProfile: true)
          : _routing.copyWith(sensitiveProfileId: profileId),
    );
  }

  Future<void> updateSettings(AppSettings next, {bool reconnectIfActive = false}) async {
    final autoConnectChanged = next.autoConnect != _settings.autoConnect;
    _settings = next;
    await storage.saveSettings(next);
    if (autoConnectChanged && Platform.isAndroid) {
      unawaited(engine.setBootAutoConnect(next.autoConnect));
    }
    notifyListeners();
    if (reconnectIfActive &&
        _telemetry.status == ConnectionStateStatus.connected) {
      await connect();
    }
  }

  Future<void> updateRouting(RoutingSettings next, {bool reconnectIfActive = true}) async {
    _routing = next;
    await storage.saveRouting(next);
    notifyListeners();
    if (reconnectIfActive &&
        _telemetry.status == ConnectionStateStatus.connected) {
      await connect();
    }
  }

  Future<void> clearLogs() async {
    _logs.clear();
    notifyListeners();
    await engine.clearLogs();
  }

  String _guessSubName(String url) {
    final uri = Uri.tryParse(url);
    return uri?.host.isNotEmpty == true ? uri!.host : 'Subscription';
  }

  @override
  void dispose() {
    _subAutoTimer?.cancel();
    _telemetrySub?.cancel();
    _logSub?.cancel();
    engine.dispose();
    super.dispose();
  }
}
