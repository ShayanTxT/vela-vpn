import 'dart:convert';

enum VpnProtocol {
  vless,
  vmess,
  trojan,
  shadowsocks,
  hysteria2,
  tuic,
  wireguard,
  socks,
  http,
}

enum TransportType {
  tcp,
  ws,
  grpc,
  httpupgrade,
  http,
}

enum SecurityType {
  none,
  tls,
  reality,
}

enum RoutingMode {
  rule,
  global,
  direct,
}

enum ConnectionMode {
  systemProxy,
  tun,
  manual,
}

enum ConnectionStateStatus {
  disconnected,
  connecting,
  connected,
  error,
}

enum RuleMatchType {
  domainSuffix,
  domainKeyword,
  domainExact,
  ipCidr,
  processName,
}

enum RuleAction {
  proxy,
  direct,
  block,
}

class VpnProfile {
  final String id;
  final String name;
  final String? subscriptionId;
  final VpnProtocol protocol;
  final String server;
  final int port;

  final String? uuid;
  final String? password;
  final String? flow;
  final String? method;
  final String? vmessSecurity;
  final int? alterId;
  final String? plugin;
  final String? pluginOpts;

  final TransportType transport;
  final String? path;
  final String? host;
  final String? serviceName;

  final SecurityType tlsSecurity;
  final String? sni;
  final List<String> alpn;
  final String? fingerprint;
  final bool allowInsecure;
  final String? realityPublicKey;
  final String? realityShortId;
  final bool tlsFragment;
  final String? tlsFragmentFallbackDelay;

  final bool muxEnabled;
  final String? muxProtocol;
  final int? muxMaxConnections;
  final bool muxPadding;

  final String? obfsType;
  final String? obfsPassword;
  final int? upMbps;
  final int? downMbps;
  final String? congestionControl;
  final String? udpRelayMode;

  final String? wgPrivateKey;
  final String? wgPublicKey;
  final String? wgPresharedKey;
  final List<String> wgAddresses;
  final List<int>? wgReserved;
  final int? wgMtu;

  final String? detourProfileId;

  final String rawUri;
  final int? latencyMs;
  final DateTime? lastTestedAt;
  final DateTime createdAt;

  const VpnProfile({
    required this.id,
    required this.name,
    this.subscriptionId,
    required this.protocol,
    required this.server,
    required this.port,
    this.uuid,
    this.password,
    this.flow,
    this.method,
    this.vmessSecurity,
    this.alterId,
    this.plugin,
    this.pluginOpts,
    this.transport = TransportType.tcp,
    this.path,
    this.host,
    this.serviceName,
    this.tlsSecurity = SecurityType.none,
    this.sni,
    this.alpn = const [],
    this.fingerprint,
    this.allowInsecure = false,
    this.realityPublicKey,
    this.realityShortId,
    this.tlsFragment = false,
    this.tlsFragmentFallbackDelay,
    this.muxEnabled = false,
    this.muxProtocol,
    this.muxMaxConnections,
    this.muxPadding = false,
    this.obfsType,
    this.obfsPassword,
    this.upMbps,
    this.downMbps,
    this.congestionControl,
    this.udpRelayMode,
    this.wgPrivateKey,
    this.wgPublicKey,
    this.wgPresharedKey,
    this.wgAddresses = const [],
    this.wgReserved,
    this.wgMtu,
    this.detourProfileId,
    required this.rawUri,
    this.latencyMs,
    this.lastTestedAt,
    required this.createdAt,
  });

  String get protocolLabel => switch (protocol) {
        VpnProtocol.vless => 'VLESS',
        VpnProtocol.vmess => 'VMess',
        VpnProtocol.trojan => 'Trojan',
        VpnProtocol.shadowsocks => 'SS',
        VpnProtocol.hysteria2 => 'Hysteria2',
        VpnProtocol.tuic => 'TUIC',
        VpnProtocol.wireguard => 'WireGuard',
        VpnProtocol.socks => 'SOCKS5',
        VpnProtocol.http => 'HTTP',
      };

  /// Detects panel-injected status/quota banner nodes (e.g. "مصرف: ...", "1111:2083").
  bool get isInfoNode {
    final lower = name.toLowerCase();
    if (server == '127.0.0.1' || server == '0.0.0.0' || server == '1111') {
      return true;
    }
    const markers = [
      'مصرف:',
      'حجم کل',
      'روز باقی',
      'آپدیت کنید',
      'expire',
      'traffic',
      'remaining',
      'پشتیبانی',
    ];
    for (final m in markers) {
      if (lower.contains(m)) return true;
    }
    return false;
  }

  VpnProfile copyWith({
    String? id,
    String? name,
    String? subscriptionId,
    VpnProtocol? protocol,
    String? server,
    int? port,
    String? uuid,
    String? password,
    String? flow,
    String? method,
    String? vmessSecurity,
    int? alterId,
    String? plugin,
    String? pluginOpts,
    TransportType? transport,
    String? path,
    String? host,
    String? serviceName,
    SecurityType? tlsSecurity,
    String? sni,
    List<String>? alpn,
    String? fingerprint,
    bool? allowInsecure,
    String? realityPublicKey,
    String? realityShortId,
    bool? tlsFragment,
    String? tlsFragmentFallbackDelay,
    bool? muxEnabled,
    String? muxProtocol,
    int? muxMaxConnections,
    bool? muxPadding,
    String? obfsType,
    String? obfsPassword,
    int? upMbps,
    int? downMbps,
    String? congestionControl,
    String? udpRelayMode,
    String? wgPrivateKey,
    String? wgPublicKey,
    String? wgPresharedKey,
    List<String>? wgAddresses,
    List<int>? wgReserved,
    int? wgMtu,
    String? detourProfileId,
    bool clearDetour = false,
    String? rawUri,
    int? latencyMs,
    bool clearLatency = false,
    DateTime? lastTestedAt,
    DateTime? createdAt,
  }) {
    return VpnProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      subscriptionId: subscriptionId ?? this.subscriptionId,
      protocol: protocol ?? this.protocol,
      server: server ?? this.server,
      port: port ?? this.port,
      uuid: uuid ?? this.uuid,
      password: password ?? this.password,
      flow: flow ?? this.flow,
      method: method ?? this.method,
      vmessSecurity: vmessSecurity ?? this.vmessSecurity,
      alterId: alterId ?? this.alterId,
      plugin: plugin ?? this.plugin,
      pluginOpts: pluginOpts ?? this.pluginOpts,
      transport: transport ?? this.transport,
      path: path ?? this.path,
      host: host ?? this.host,
      serviceName: serviceName ?? this.serviceName,
      tlsSecurity: tlsSecurity ?? this.tlsSecurity,
      sni: sni ?? this.sni,
      alpn: alpn ?? this.alpn,
      fingerprint: fingerprint ?? this.fingerprint,
      allowInsecure: allowInsecure ?? this.allowInsecure,
      realityPublicKey: realityPublicKey ?? this.realityPublicKey,
      realityShortId: realityShortId ?? this.realityShortId,
      tlsFragment: tlsFragment ?? this.tlsFragment,
      tlsFragmentFallbackDelay:
          tlsFragmentFallbackDelay ?? this.tlsFragmentFallbackDelay,
      muxEnabled: muxEnabled ?? this.muxEnabled,
      muxProtocol: muxProtocol ?? this.muxProtocol,
      muxMaxConnections: muxMaxConnections ?? this.muxMaxConnections,
      muxPadding: muxPadding ?? this.muxPadding,
      obfsType: obfsType ?? this.obfsType,
      obfsPassword: obfsPassword ?? this.obfsPassword,
      upMbps: upMbps ?? this.upMbps,
      downMbps: downMbps ?? this.downMbps,
      congestionControl: congestionControl ?? this.congestionControl,
      udpRelayMode: udpRelayMode ?? this.udpRelayMode,
      wgPrivateKey: wgPrivateKey ?? this.wgPrivateKey,
      wgPublicKey: wgPublicKey ?? this.wgPublicKey,
      wgPresharedKey: wgPresharedKey ?? this.wgPresharedKey,
      wgAddresses: wgAddresses ?? this.wgAddresses,
      wgReserved: wgReserved ?? this.wgReserved,
      wgMtu: wgMtu ?? this.wgMtu,
      detourProfileId:
          clearDetour ? null : (detourProfileId ?? this.detourProfileId),
      rawUri: rawUri ?? this.rawUri,
      latencyMs: clearLatency ? null : (latencyMs ?? this.latencyMs),
      lastTestedAt: lastTestedAt ?? this.lastTestedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subscriptionId': subscriptionId,
        'protocol': protocol.name,
        'server': server,
        'port': port,
        'uuid': uuid,
        'password': password,
        'flow': flow,
        'method': method,
        'vmessSecurity': vmessSecurity,
        'alterId': alterId,
        'plugin': plugin,
        'pluginOpts': pluginOpts,
        'transport': transport.name,
        'path': path,
        'host': host,
        'serviceName': serviceName,
        'tlsSecurity': tlsSecurity.name,
        'sni': sni,
        'alpn': alpn,
        'fingerprint': fingerprint,
        'allowInsecure': allowInsecure,
        'realityPublicKey': realityPublicKey,
        'realityShortId': realityShortId,
        'tlsFragment': tlsFragment,
        'tlsFragmentFallbackDelay': tlsFragmentFallbackDelay,
        'muxEnabled': muxEnabled,
        'muxProtocol': muxProtocol,
        'muxMaxConnections': muxMaxConnections,
        'muxPadding': muxPadding,
        'obfsType': obfsType,
        'obfsPassword': obfsPassword,
        'upMbps': upMbps,
        'downMbps': downMbps,
        'congestionControl': congestionControl,
        'udpRelayMode': udpRelayMode,
        'wgPrivateKey': wgPrivateKey,
        'wgPublicKey': wgPublicKey,
        'wgPresharedKey': wgPresharedKey,
        'wgAddresses': wgAddresses,
        'wgReserved': wgReserved,
        'wgMtu': wgMtu,
        'detourProfileId': detourProfileId,
        'rawUri': rawUri,
        'latencyMs': latencyMs,
        'lastTestedAt': lastTestedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory VpnProfile.fromJson(Map<String, dynamic> json) {
    return VpnProfile(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Unnamed',
      subscriptionId: json['subscriptionId'] as String?,
      protocol: VpnProtocol.values.byName(json['protocol'] as String),
      server: json['server'] as String,
      port: (json['port'] as num).toInt(),
      uuid: json['uuid'] as String?,
      password: json['password'] as String?,
      flow: json['flow'] as String?,
      method: json['method'] as String?,
      vmessSecurity: json['vmessSecurity'] as String?,
      alterId: (json['alterId'] as num?)?.toInt(),
      plugin: json['plugin'] as String?,
      pluginOpts: json['pluginOpts'] as String?,
      transport: json['transport'] != null
          ? TransportType.values.byName(json['transport'] as String)
          : TransportType.tcp,
      path: json['path'] as String?,
      host: json['host'] as String?,
      serviceName: json['serviceName'] as String?,
      tlsSecurity: json['tlsSecurity'] != null
          ? SecurityType.values.byName(json['tlsSecurity'] as String)
          : SecurityType.none,
      sni: json['sni'] as String?,
      alpn: (json['alpn'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      fingerprint: json['fingerprint'] as String?,
      allowInsecure: json['allowInsecure'] as bool? ?? false,
      realityPublicKey: json['realityPublicKey'] as String?,
      realityShortId: json['realityShortId'] as String?,
      tlsFragment: json['tlsFragment'] as bool? ?? false,
      tlsFragmentFallbackDelay: json['tlsFragmentFallbackDelay'] as String?,
      muxEnabled: json['muxEnabled'] as bool? ?? false,
      muxProtocol: json['muxProtocol'] as String?,
      muxMaxConnections: (json['muxMaxConnections'] as num?)?.toInt(),
      muxPadding: json['muxPadding'] as bool? ?? false,
      obfsType: json['obfsType'] as String?,
      obfsPassword: json['obfsPassword'] as String?,
      upMbps: (json['upMbps'] as num?)?.toInt(),
      downMbps: (json['downMbps'] as num?)?.toInt(),
      congestionControl: json['congestionControl'] as String?,
      udpRelayMode: json['udpRelayMode'] as String?,
      wgPrivateKey: json['wgPrivateKey'] as String?,
      wgPublicKey: json['wgPublicKey'] as String?,
      wgPresharedKey: json['wgPresharedKey'] as String?,
      wgAddresses: (json['wgAddresses'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      wgReserved: (json['wgReserved'] as List?)?.map((e) => (e as num).toInt()).toList(),
      wgMtu: (json['wgMtu'] as num?)?.toInt(),
      detourProfileId: json['detourProfileId'] as String?,
      rawUri: json['rawUri'] as String? ?? '',
      latencyMs: (json['latencyMs'] as num?)?.toInt(),
      lastTestedAt: json['lastTestedAt'] != null
          ? DateTime.tryParse(json['lastTestedAt'] as String)
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
    );
  }
}

class SubscriptionGroup {
  final String id;
  final String name;
  final String url;
  final int autoUpdateHours;
  final DateTime? lastUpdatedAt;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final int? expireEpochSeconds;
  final String? lastError;

  const SubscriptionGroup({
    required this.id,
    required this.name,
    required this.url,
    this.autoUpdateHours = 24,
    this.lastUpdatedAt,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireEpochSeconds,
    this.lastError,
  });

  int get usedBytes => (uploadBytes ?? 0) + (downloadBytes ?? 0);

  SubscriptionGroup copyWith({
    String? name,
    String? url,
    int? autoUpdateHours,
    DateTime? lastUpdatedAt,
    int? uploadBytes,
    int? downloadBytes,
    int? totalBytes,
    int? expireEpochSeconds,
    String? lastError,
    bool clearError = false,
  }) {
    return SubscriptionGroup(
      id: id,
      name: name ?? this.name,
      url: url ?? this.url,
      autoUpdateHours: autoUpdateHours ?? this.autoUpdateHours,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      uploadBytes: uploadBytes ?? this.uploadBytes,
      downloadBytes: downloadBytes ?? this.downloadBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      expireEpochSeconds: expireEpochSeconds ?? this.expireEpochSeconds,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'autoUpdateHours': autoUpdateHours,
        'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'totalBytes': totalBytes,
        'expireEpochSeconds': expireEpochSeconds,
        'lastError': lastError,
      };

  factory SubscriptionGroup.fromJson(Map<String, dynamic> json) {
    return SubscriptionGroup(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Subscription',
      url: json['url'] as String,
      autoUpdateHours: (json['autoUpdateHours'] as num?)?.toInt() ?? 24,
      lastUpdatedAt: json['lastUpdatedAt'] != null
          ? DateTime.tryParse(json['lastUpdatedAt'] as String)
          : null,
      uploadBytes: (json['uploadBytes'] as num?)?.toInt(),
      downloadBytes: (json['downloadBytes'] as num?)?.toInt(),
      totalBytes: (json['totalBytes'] as num?)?.toInt(),
      expireEpochSeconds: (json['expireEpochSeconds'] as num?)?.toInt(),
      lastError: json['lastError'] as String?,
    );
  }
}

class RoutingRule {
  final String id;
  final String name;
  final bool enabled;
  final RuleMatchType matchType;
  final String value;
  final RuleAction action;

  const RoutingRule({
    required this.id,
    required this.name,
    this.enabled = true,
    required this.matchType,
    required this.value,
    required this.action,
  });

  RoutingRule copyWith({
    String? name,
    bool? enabled,
    RuleMatchType? matchType,
    String? value,
    RuleAction? action,
  }) {
    return RoutingRule(
      id: id,
      name: name ?? this.name,
      enabled: enabled ?? this.enabled,
      matchType: matchType ?? this.matchType,
      value: value ?? this.value,
      action: action ?? this.action,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'enabled': enabled,
        'matchType': matchType.name,
        'value': value,
        'action': action.name,
      };

  factory RoutingRule.fromJson(Map<String, dynamic> json) {
    return RoutingRule(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Rule',
      enabled: json['enabled'] as bool? ?? true,
      matchType: RuleMatchType.values.byName(json['matchType'] as String),
      value: json['value'] as String,
      action: RuleAction.values.byName(json['action'] as String),
    );
  }
}

class RoutingSettings {
  final RoutingMode mode;
  final bool bypassLan;
  final bool bypassIranDomains;
  final bool blockAdsDomains;
  final bool strictIpMode;
  final bool blockWebRtcLeak;
  final bool killSwitch;
  final bool autoFailover;
  final bool blockQuic;
  final bool useGeoRuleSets;
  final String? sensitiveProfileId;
  final List<String> sensitiveDomains;
  final List<RoutingRule> customRules;

  const RoutingSettings({
    this.mode = RoutingMode.rule,
    this.bypassLan = true,
    this.bypassIranDomains = true,
    this.blockAdsDomains = false,
    this.strictIpMode = false,
    this.blockWebRtcLeak = true,
    this.killSwitch = false,
    this.autoFailover = false,
    this.blockQuic = false,
    this.useGeoRuleSets = true,
    this.sensitiveProfileId,
    this.sensitiveDomains = const [
      'openai.com',
      'chatgpt.com',
      'claude.ai',
      'anthropic.com',
      'binance.com',
      'coinbase.com',
      'paypal.com',
      'stripe.com',
    ],
    this.customRules = const [],
  });

  RoutingSettings copyWith({
    RoutingMode? mode,
    bool? bypassLan,
    bool? bypassIranDomains,
    bool? blockAdsDomains,
    bool? strictIpMode,
    bool? blockWebRtcLeak,
    bool? killSwitch,
    bool? autoFailover,
    bool? blockQuic,
    bool? useGeoRuleSets,
    String? sensitiveProfileId,
    bool clearSensitiveProfile = false,
    List<String>? sensitiveDomains,
    List<RoutingRule>? customRules,
  }) {
    return RoutingSettings(
      mode: mode ?? this.mode,
      bypassLan: bypassLan ?? this.bypassLan,
      bypassIranDomains: bypassIranDomains ?? this.bypassIranDomains,
      blockAdsDomains: blockAdsDomains ?? this.blockAdsDomains,
      strictIpMode: strictIpMode ?? this.strictIpMode,
      blockWebRtcLeak: blockWebRtcLeak ?? this.blockWebRtcLeak,
      killSwitch: killSwitch ?? this.killSwitch,
      autoFailover: autoFailover ?? this.autoFailover,
      blockQuic: blockQuic ?? this.blockQuic,
      useGeoRuleSets: useGeoRuleSets ?? this.useGeoRuleSets,
      sensitiveProfileId: clearSensitiveProfile
          ? null
          : (sensitiveProfileId ?? this.sensitiveProfileId),
      sensitiveDomains: sensitiveDomains ?? this.sensitiveDomains,
      customRules: customRules ?? this.customRules,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'bypassLan': bypassLan,
        'bypassIranDomains': bypassIranDomains,
        'blockAdsDomains': blockAdsDomains,
        'strictIpMode': strictIpMode,
        'blockWebRtcLeak': blockWebRtcLeak,
        'killSwitch': killSwitch,
        'autoFailover': autoFailover,
        'blockQuic': blockQuic,
        'useGeoRuleSets': useGeoRuleSets,
        'sensitiveProfileId': sensitiveProfileId,
        'sensitiveDomains': sensitiveDomains,
        'customRules': customRules.map((r) => r.toJson()).toList(),
      };

  factory RoutingSettings.fromJson(Map<String, dynamic> json) {
    return RoutingSettings(
      mode: json['mode'] != null
          ? RoutingMode.values.byName(json['mode'] as String)
          : RoutingMode.rule,
      bypassLan: json['bypassLan'] as bool? ?? true,
      bypassIranDomains: json['bypassIranDomains'] as bool? ?? true,
      blockAdsDomains: json['blockAdsDomains'] as bool? ?? false,
      strictIpMode: json['strictIpMode'] as bool? ?? false,
      blockWebRtcLeak: json['blockWebRtcLeak'] as bool? ?? true,
      killSwitch: json['killSwitch'] as bool? ?? false,
      autoFailover: json['autoFailover'] as bool? ?? false,
      blockQuic: json['blockQuic'] as bool? ?? false,
      useGeoRuleSets: json['useGeoRuleSets'] as bool? ?? true,
      sensitiveProfileId: json['sensitiveProfileId'] as String?,
      sensitiveDomains: (json['sensitiveDomains'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [
            'openai.com',
            'chatgpt.com',
            'claude.ai',
            'anthropic.com',
            'binance.com',
            'coinbase.com',
            'paypal.com',
            'stripe.com',
          ],
      customRules: (json['customRules'] as List?)
              ?.map((e) => RoutingRule.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
    );
  }
}

class ExitIpInfo {
  final String ip;
  final String country;
  final String countryCode;
  final String city;
  final String isp;
  final String org;
  final int asn;
  final bool viaProxy;
  final String provider;
  final DateTime checkedAt;

  const ExitIpInfo({
    required this.ip,
    this.country = '',
    this.countryCode = '',
    this.city = '',
    this.isp = '',
    this.org = '',
    this.asn = 0,
    this.viaProxy = false,
    this.provider = '',
    required this.checkedAt,
  });

  factory ExitIpInfo.fromJson(Map<String, dynamic> json) {
    return ExitIpInfo(
      ip: json['ip'] as String? ?? '',
      country: json['country'] as String? ?? '',
      countryCode: json['countryCode'] as String? ?? '',
      city: json['city'] as String? ?? '',
      isp: json['isp'] as String? ?? '',
      org: json['org'] as String? ?? '',
      asn: (json['asn'] as num?)?.toInt() ?? 0,
      viaProxy: json['viaProxy'] as bool? ?? false,
      provider: json['provider'] as String? ?? '',
      checkedAt: DateTime.now(),
    );
  }
}

class InstalledAppInfo {
  final String packageName;
  final String appName;
  final bool isSystem;
  final String? iconBase64;

  const InstalledAppInfo({
    required this.packageName,
    required this.appName,
    this.isSystem = false,
    this.iconBase64,
  });

  factory InstalledAppInfo.fromMap(Map<String, dynamic> map) {
    return InstalledAppInfo(
      packageName: map['packageName'] as String? ?? '',
      appName: map['appName'] as String? ?? '',
      isSystem: map['isSystem'] as bool? ?? false,
      iconBase64: map['iconBase64'] as String?,
    );
  }
}

class AppSettings {
  final String languageCode;
  final ConnectionMode connectionMode;
  final int mixedPort;
  final int clashPort;
  final bool allowLan;
  final String remoteDns;
  final String directDns;
  final String tunStack;
  final bool minimizeToTray;
  final bool autoConnect;
  final bool runAtStartup;
  final String testUrl;
  final bool perAppSplitEnabled;
  final bool perAppWhitelistMode;
  final List<String> bypassedPackages;

  const AppSettings({
    this.languageCode = 'fa',
    this.connectionMode = ConnectionMode.systemProxy,
    this.mixedPort = 10808,
    this.clashPort = 19090,
    this.allowLan = false,
    this.remoteDns = '1.1.1.1',
    this.directDns = '8.8.8.8',
    this.tunStack = 'mixed',
    this.minimizeToTray = true,
    this.autoConnect = false,
    this.runAtStartup = false,
    this.testUrl = 'https://www.gstatic.com/generate_204',
    this.perAppSplitEnabled = false,
    this.perAppWhitelistMode = false,
    this.bypassedPackages = const [],
  });

  AppSettings copyWith({
    String? languageCode,
    ConnectionMode? connectionMode,
    int? mixedPort,
    int? clashPort,
    bool? allowLan,
    String? remoteDns,
    String? directDns,
    String? tunStack,
    bool? minimizeToTray,
    bool? autoConnect,
    bool? runAtStartup,
    String? testUrl,
    bool? perAppSplitEnabled,
    bool? perAppWhitelistMode,
    List<String>? bypassedPackages,
  }) {
    return AppSettings(
      languageCode: languageCode ?? this.languageCode,
      connectionMode: connectionMode ?? this.connectionMode,
      mixedPort: mixedPort ?? this.mixedPort,
      clashPort: clashPort ?? this.clashPort,
      allowLan: allowLan ?? this.allowLan,
      remoteDns: remoteDns ?? this.remoteDns,
      directDns: directDns ?? this.directDns,
      tunStack: tunStack ?? this.tunStack,
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      autoConnect: autoConnect ?? this.autoConnect,
      runAtStartup: runAtStartup ?? this.runAtStartup,
      testUrl: testUrl ?? this.testUrl,
      perAppSplitEnabled: perAppSplitEnabled ?? this.perAppSplitEnabled,
      perAppWhitelistMode: perAppWhitelistMode ?? this.perAppWhitelistMode,
      bypassedPackages: bypassedPackages ?? this.bypassedPackages,
    );
  }

  Map<String, dynamic> toJson() => {
        'languageCode': languageCode,
        'connectionMode': connectionMode.name,
        'mixedPort': mixedPort,
        'clashPort': clashPort,
        'allowLan': allowLan,
        'remoteDns': remoteDns,
        'directDns': directDns,
        'tunStack': tunStack,
        'minimizeToTray': minimizeToTray,
        'autoConnect': autoConnect,
        'runAtStartup': runAtStartup,
        'testUrl': testUrl,
        'perAppSplitEnabled': perAppSplitEnabled,
        'perAppWhitelistMode': perAppWhitelistMode,
        'bypassedPackages': bypassedPackages,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      languageCode: json['languageCode'] as String? ?? 'fa',
      connectionMode: json['connectionMode'] != null
          ? ConnectionMode.values.byName(json['connectionMode'] as String)
          : ConnectionMode.systemProxy,
      mixedPort: (json['mixedPort'] as num?)?.toInt() ?? 10808,
      clashPort: (json['clashPort'] as num?)?.toInt() ?? 19090,
      allowLan: json['allowLan'] as bool? ?? false,
      remoteDns: json['remoteDns'] as String? ?? '1.1.1.1',
      directDns: json['directDns'] as String? ?? '8.8.8.8',
      tunStack: json['tunStack'] as String? ?? 'mixed',
      minimizeToTray: json['minimizeToTray'] as bool? ?? true,
      autoConnect: json['autoConnect'] as bool? ?? false,
      runAtStartup: json['runAtStartup'] as bool? ?? false,
      testUrl: json['testUrl'] as String? ?? 'https://www.gstatic.com/generate_204',
      perAppSplitEnabled: json['perAppSplitEnabled'] as bool? ?? false,
      perAppWhitelistMode: json['perAppWhitelistMode'] as bool? ?? false,
      bypassedPackages: (json['bypassedPackages'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }

  String toJsonString() => jsonEncode(toJson());
}

class CoreLogEntry {
  final String timestamp;
  final String stream;
  final String line;

  const CoreLogEntry({
    required this.timestamp,
    required this.stream,
    required this.line,
  });

  factory CoreLogEntry.fromJson(Map<String, dynamic> json) {
    return CoreLogEntry(
      timestamp: json['timestamp'] as String? ?? '',
      stream: json['stream'] as String? ?? 'core',
      line: json['line'] as String? ?? '',
    );
  }
}

class ActiveConnection {
  final String id;
  final String network;
  final String host;
  final String destinationIp;
  final String destinationPort;
  final String processPath;
  final String rule;
  final List<String> chains;
  final int upload;
  final int download;

  const ActiveConnection({
    required this.id,
    required this.network,
    required this.host,
    required this.destinationIp,
    required this.destinationPort,
    required this.processPath,
    required this.rule,
    required this.chains,
    required this.upload,
    required this.download,
  });

  factory ActiveConnection.fromJson(Map<String, dynamic> json) {
    final meta = Map<String, dynamic>.from(json['metadata'] as Map? ?? const {});
    return ActiveConnection(
      id: json['id'] as String? ?? '',
      network: meta['network'] as String? ?? 'tcp',
      host: meta['host'] as String? ?? '',
      destinationIp: meta['destinationIP'] as String? ?? '',
      destinationPort: meta['destinationPort'] as String? ?? '',
      processPath: meta['processPath'] as String? ?? '',
      rule: json['rule'] as String? ?? '',
      chains: (json['chains'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      upload: (json['upload'] as num?)?.toInt() ?? 0,
      download: (json['download'] as num?)?.toInt() ?? 0,
    );
  }
}

class CoreTelemetry {
  final ConnectionStateStatus status;
  final ConnectionMode mode;
  final int upBps;
  final int downBps;
  final int uploadTotal;
  final int downloadTotal;
  final int uptimeSeconds;
  final bool isAdmin;
  final String coreVersion;
  final String? lastError;

  const CoreTelemetry({
    this.status = ConnectionStateStatus.disconnected,
    this.mode = ConnectionMode.systemProxy,
    this.upBps = 0,
    this.downBps = 0,
    this.uploadTotal = 0,
    this.downloadTotal = 0,
    this.uptimeSeconds = 0,
    this.isAdmin = false,
    this.coreVersion = '',
    this.lastError,
  });

  factory CoreTelemetry.fromJson(Map<String, dynamic> json) {
    final rawState = json['state'] as String? ?? 'disconnected';
    final status = switch (rawState) {
      'connecting' => ConnectionStateStatus.connecting,
      'connected' => ConnectionStateStatus.connected,
      'error' => ConnectionStateStatus.error,
      _ => ConnectionStateStatus.disconnected,
    };
    final rawMode = json['mode'] as String? ?? 'system_proxy';
    final mode = switch (rawMode) {
      'tun' => ConnectionMode.tun,
      'manual' => ConnectionMode.manual,
      _ => ConnectionMode.systemProxy,
    };
    return CoreTelemetry(
      status: status,
      mode: mode,
      upBps: (json['upBps'] as num?)?.toInt() ?? 0,
      downBps: (json['downBps'] as num?)?.toInt() ?? 0,
      uploadTotal: (json['uploadTotal'] as num?)?.toInt() ?? 0,
      downloadTotal: (json['downloadTotal'] as num?)?.toInt() ?? 0,
      uptimeSeconds: (json['uptimeSeconds'] as num?)?.toInt() ?? 0,
      isAdmin: json['isAdmin'] as bool? ?? false,
      coreVersion: json['singBoxVersion'] as String? ?? '',
      lastError: json['lastError'] as String?,
    );
  }
}
