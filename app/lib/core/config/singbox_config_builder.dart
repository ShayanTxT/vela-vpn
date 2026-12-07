import 'dart:convert';

import '../models/vpn_models.dart';

class SingBoxConfigBuilder {
  /// Builds an isolated outbound/endpoint JSON payload for real-delay probing.
  static Map<String, dynamic> buildProbeNode(
    VpnProfile profile, {
    VpnProfile? detourProfile,
  }) {
    final isWireGuard = profile.protocol == VpnProtocol.wireguard;
    final body = isWireGuard
        ? _buildWireGuardEndpoint(profile, tag: 'probe')
        : _buildOutbound(profile, tag: 'probe');
    return {
      'id': profile.id,
      'outbound': body,
      'isEndpoint': isWireGuard,
    };
  }

  /// Builds a complete sing-box v1.14+ JSON configuration map.
  static Map<String, dynamic> build({
    required VpnProfile profile,
    VpnProfile? sensitiveProfile,
    VpnProfile? detourProfile,
    List<VpnProfile> failoverProfiles = const [],
    Map<String, String> ruleSetPaths = const {},
    required AppSettings settings,
    required RoutingSettings routing,
    required ConnectionMode mode,
    String clashSecret = '',
    bool forAndroid = false,
  }) {
    const proxyTag = 'proxy';
    const nodeTag = 'node-selected';
    const sensitiveTag = 'sensitive-node';
    const detourTag = 'detour-node';
    const failoverTag = 'auto-failover';

    final effectiveRuleSets = routing.useGeoRuleSets ? ruleSetPaths : const <String, String>{};
    final hasGeoSiteIr = (effectiveRuleSets['geosite-ir'] ?? '').isNotEmpty;
    final hasGeoIpIr = (effectiveRuleSets['geoip-ir'] ?? '').isNotEmpty;
    final hasAdsSet =
        (effectiveRuleSets['geosite-category-ads-all'] ?? '').isNotEmpty;

    final outbounds = <Map<String, dynamic>>[];
    final endpoints = <Map<String, dynamic>>[];

    final hasDetour = detourProfile != null && detourProfile.id != profile.id;
    if (hasDetour) {
      _appendNode(
        detourProfile,
        tag: detourTag,
        outbounds: outbounds,
        endpoints: endpoints,
      );
    }

    _appendNode(
      profile,
      tag: nodeTag,
      detourTag: hasDetour ? detourTag : null,
      outbounds: outbounds,
      endpoints: endpoints,
    );

    final failoverTags = <String>[nodeTag];
    if (routing.autoFailover) {
      var idx = 0;
      for (final cand in failoverProfiles) {
        if (cand.id == profile.id ||
            cand.id == detourProfile?.id ||
            cand.isInfoNode) {
          continue;
        }
        final tag = 'failover-$idx';
        idx++;
        _appendNode(cand, tag: tag, outbounds: outbounds, endpoints: endpoints);
        failoverTags.add(tag);
        if (idx >= 5) break;
      }
    }

    final useUrlTest = routing.autoFailover && failoverTags.length > 1;
    if (useUrlTest) {
      outbounds.add({
        'type': 'urltest',
        'tag': failoverTag,
        'outbounds': failoverTags,
        'url': settings.testUrl,
        'interval': '2m',
        'tolerance': 120,
      });
    }

    outbounds.add({
      'type': 'selector',
      'tag': proxyTag,
      'outbounds': [
        if (useUrlTest) failoverTag,
        ...failoverTags,
        'direct',
      ],
      'default': useUrlTest ? failoverTag : nodeTag,
    });

    final hasPinnedSensitive = routing.mode != RoutingMode.direct &&
        sensitiveProfile != null &&
        sensitiveProfile.id != profile.id &&
        routing.sensitiveDomains.isNotEmpty;

    if (hasPinnedSensitive) {
      _appendNode(
        sensitiveProfile,
        tag: sensitiveTag,
        outbounds: outbounds,
        endpoints: endpoints,
      );
    }

    outbounds.add({'type': 'direct', 'tag': 'direct'});

    final dnsServers = <Map<String, dynamic>>[
      {
        'type': 'udp',
        'tag': 'direct-dns',
        'server': settings.directDns,
      },
    ];

    if (routing.mode != RoutingMode.direct) {
      dnsServers.insert(0, {
        'type': 'https',
        'tag': 'remote-dns',
        'server': settings.remoteDns,
        'detour': proxyTag,
      });
    }

    final dnsRules = <Map<String, dynamic>>[];
    if (routing.mode != RoutingMode.direct && routing.bypassIranDomains) {
      if (hasGeoSiteIr) {
        dnsRules.add({
          'rule_set': ['geosite-ir'],
          'action': 'route',
          'server': 'direct-dns',
        });
      }
      dnsRules.add({
        'domain_suffix': ['.ir'],
        'action': 'route',
        'server': 'direct-dns',
      });
    }

    final inbounds = <Map<String, dynamic>>[
      {
        'type': 'mixed',
        'tag': 'mixed-in',
        'listen': settings.allowLan ? '0.0.0.0' : '127.0.0.1',
        'listen_port': settings.mixedPort,
      },
    ];

    if (mode == ConnectionMode.tun) {
      final tunInbound = <String, dynamic>{
        'type': 'tun',
        'tag': 'tun-in',
        'address': ['172.19.0.1/30'],
        'auto_route': true,
        'strict_route': !forAndroid,
        'stack': settings.tunStack,
      };
      if (forAndroid &&
          settings.perAppSplitEnabled &&
          settings.bypassedPackages.isNotEmpty) {
        final key = settings.perAppWhitelistMode
            ? 'include_package'
            : 'exclude_package';
        tunInbound[key] = settings.bypassedPackages;
      }
      inbounds.add(tunInbound);
    }

    final ruleSets = <Map<String, dynamic>>[];
    if (routing.mode == RoutingMode.rule) {
      if (routing.bypassIranDomains && hasGeoIpIr) {
        ruleSets.add({
          'type': 'local',
          'tag': 'geoip-ir',
          'format': 'binary',
          'path': effectiveRuleSets['geoip-ir'],
        });
      }
      if (routing.bypassIranDomains && hasGeoSiteIr) {
        ruleSets.add({
          'type': 'local',
          'tag': 'geosite-ir',
          'format': 'binary',
          'path': effectiveRuleSets['geosite-ir'],
        });
      }
      if (routing.blockAdsDomains && hasAdsSet) {
        ruleSets.add({
          'type': 'local',
          'tag': 'geosite-category-ads-all',
          'format': 'binary',
          'path': effectiveRuleSets['geosite-category-ads-all'],
        });
      }
    }

    final routeRules = <Map<String, dynamic>>[
      {'action': 'sniff'},
      {'protocol': 'dns', 'action': 'hijack-dns'},
    ];

    if (routing.strictIpMode) {
      routeRules.add({
        'ip_cidr': ['::/0'],
        'action': 'reject',
      });
      if (routing.blockWebRtcLeak) {
        routeRules.add({
          'network': 'udp',
          'port': [3478, 19302],
          'action': 'reject',
        });
      }
    }

    if (routing.blockQuic) {
      routeRules.add({
        'network': 'udp',
        'port': [443],
        'action': 'reject',
      });
    }

    String finalOutbound;
    switch (routing.mode) {
      case RoutingMode.direct:
        finalOutbound = 'direct';
      case RoutingMode.global:
        if (routing.bypassLan) {
          routeRules.add({'ip_is_private': true, 'outbound': 'direct'});
        }
        if (hasPinnedSensitive) {
          routeRules.add({
            'domain_suffix': routing.sensitiveDomains,
            'outbound': sensitiveTag,
          });
        }
        finalOutbound = proxyTag;
      case RoutingMode.rule:
        if (routing.bypassLan) {
          routeRules.add({'ip_is_private': true, 'outbound': 'direct'});
        }
        if (routing.blockAdsDomains) {
          if (hasAdsSet) {
            routeRules.add({
              'rule_set': ['geosite-category-ads-all'],
              'action': 'reject',
            });
          }
          routeRules.add({
            'domain_suffix': [
              'doubleclick.net',
              'googlesyndication.com',
              'adservice.google.com',
              'ads.yahoo.com',
              'pagead2.googlesyndication.com',
            ],
            'action': 'reject',
          });
        }
        if (hasPinnedSensitive) {
          routeRules.add({
            'domain_suffix': routing.sensitiveDomains,
            'outbound': sensitiveTag,
          });
        }
        for (final rule in routing.customRules) {
          if (!rule.enabled || rule.value.trim().isEmpty) continue;
          final mapped = _buildRouteRule(rule, proxyTag);
          if (mapped != null) routeRules.add(mapped);
        }
        if (routing.bypassIranDomains) {
          final irTags = <String>[
            if (hasGeoSiteIr) 'geosite-ir',
            if (hasGeoIpIr) 'geoip-ir',
          ];
          if (irTags.isNotEmpty) {
            routeRules.add({
              'rule_set': irTags,
              'outbound': 'direct',
            });
          }
          routeRules.add({
            'domain_suffix': ['.ir'],
            'outbound': 'direct',
          });
        }
        finalOutbound = proxyTag;
    }

    final config = <String, dynamic>{
      'log': {
        'level': 'info',
        'timestamp': true,
      },
      'dns': {
        'servers': dnsServers,
        if (dnsRules.isNotEmpty) 'rules': dnsRules,
        'final': routing.mode == RoutingMode.direct ? 'direct-dns' : 'remote-dns',
        'strategy': routing.strictIpMode ? 'ipv4_only' : 'prefer_ipv4',
      },
      'inbounds': inbounds,
      'outbounds': outbounds,
      if (endpoints.isNotEmpty) 'endpoints': endpoints,
      'route': {
        'auto_detect_interface': !forAndroid,
        'default_domain_resolver': 'direct-dns',
        if (ruleSets.isNotEmpty) 'rule_set': ruleSets,
        'rules': routeRules,
        'final': finalOutbound,
      },
      'experimental': {
        'clash_api': {
          'external_controller': '127.0.0.1:${settings.clashPort}',
          if (clashSecret.isNotEmpty) 'secret': clashSecret,
        },
      },
    };

    return config;
  }

  static void _appendNode(
    VpnProfile profile, {
    required String tag,
    String? detourTag,
    required List<Map<String, dynamic>> outbounds,
    required List<Map<String, dynamic>> endpoints,
  }) {
    if (profile.protocol == VpnProtocol.wireguard) {
      endpoints.add(
        _buildWireGuardEndpoint(profile, tag: tag, detourTag: detourTag),
      );
    } else {
      outbounds.add(_buildOutbound(profile, tag: tag, detourTag: detourTag));
    }
  }

  static String buildJsonString({
    required VpnProfile profile,
    VpnProfile? sensitiveProfile,
    VpnProfile? detourProfile,
    List<VpnProfile> failoverProfiles = const [],
    Map<String, String> ruleSetPaths = const {},
    required AppSettings settings,
    required RoutingSettings routing,
    required ConnectionMode mode,
    String clashSecret = '',
    bool forAndroid = false,
  }) {
    return const JsonEncoder.withIndent('  ').convert(
      build(
        profile: profile,
        sensitiveProfile: sensitiveProfile,
        detourProfile: detourProfile,
        failoverProfiles: failoverProfiles,
        ruleSetPaths: ruleSetPaths,
        settings: settings,
        routing: routing,
        mode: mode,
        clashSecret: clashSecret,
        forAndroid: forAndroid,
      ),
    );
  }

  static Map<String, dynamic>? _buildRouteRule(
    RoutingRule rule,
    String proxyTag,
  ) {
    final values = rule.value
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (values.isEmpty) return null;

    final map = <String, dynamic>{};
    switch (rule.matchType) {
      case RuleMatchType.domainSuffix:
        map['domain_suffix'] = values;
      case RuleMatchType.domainKeyword:
        map['domain_keyword'] = values;
      case RuleMatchType.domainExact:
        map['domain'] = values;
      case RuleMatchType.ipCidr:
        map['ip_cidr'] = values;
      case RuleMatchType.processName:
        map['process_name'] = values;
    }

    switch (rule.action) {
      case RuleAction.proxy:
        map['outbound'] = proxyTag;
      case RuleAction.direct:
        map['outbound'] = 'direct';
      case RuleAction.block:
        map['action'] = 'reject';
    }
    return map;
  }

  static Map<String, dynamic> _buildWireGuardEndpoint(
    VpnProfile p, {
    required String tag,
    String? detourTag,
  }) {
    return {
      'type': 'wireguard',
      'tag': tag,
      if (detourTag != null && detourTag.isNotEmpty) 'detour': detourTag,
      'address': p.wgAddresses.isNotEmpty ? p.wgAddresses : ['10.0.0.2/32'],
      'private_key': p.wgPrivateKey ?? '',
      if (p.wgMtu != null && p.wgMtu! > 0) 'mtu': p.wgMtu,
      'peers': [
        {
          'address': p.server,
          'port': p.port,
          'public_key': p.wgPublicKey ?? '',
          if (p.wgPresharedKey != null && p.wgPresharedKey!.isNotEmpty)
            'pre_shared_key': p.wgPresharedKey,
          if (p.wgReserved != null && p.wgReserved!.isNotEmpty)
            'reserved': p.wgReserved,
          'allowed_ips': ['0.0.0.0/0', '::/0'],
        },
      ],
    };
  }

  static Map<String, dynamic> _buildOutbound(
    VpnProfile p, {
    required String tag,
    String? detourTag,
  }) {
    final out = <String, dynamic>{
      'tag': tag,
      'server': p.server,
      'server_port': p.port,
      if (detourTag != null && detourTag.isNotEmpty) 'detour': detourTag,
    };

    switch (p.protocol) {
      case VpnProtocol.vless:
        out['type'] = 'vless';
        out['uuid'] = p.uuid ?? '';
        if (p.flow != null && p.flow!.isNotEmpty) out['flow'] = p.flow;
        _attachTransport(out, p);
        _attachTls(out, p);
        _attachMultiplex(out, p);

      case VpnProtocol.vmess:
        out['type'] = 'vmess';
        out['uuid'] = p.uuid ?? '';
        out['security'] = p.vmessSecurity ?? 'auto';
        if (p.alterId != null && p.alterId! > 0) out['alter_id'] = p.alterId;
        _attachTransport(out, p);
        _attachTls(out, p);
        _attachMultiplex(out, p);

      case VpnProtocol.trojan:
        out['type'] = 'trojan';
        out['password'] = p.password ?? '';
        _attachTransport(out, p);
        _attachTls(out, p);
        _attachMultiplex(out, p);

      case VpnProtocol.shadowsocks:
        out['type'] = 'shadowsocks';
        out['method'] = p.method ?? 'aes-256-gcm';
        out['password'] = p.password ?? '';
        if (p.plugin != null && p.plugin!.isNotEmpty) {
          out['plugin'] = p.plugin;
          if (p.pluginOpts != null && p.pluginOpts!.isNotEmpty) {
            out['plugin_opts'] = p.pluginOpts;
          }
        }
        _attachMultiplex(out, p);

      case VpnProtocol.hysteria2:
        out['type'] = 'hysteria2';
        out['password'] = p.password ?? '';
        if (p.upMbps != null && p.upMbps! > 0) out['up_mbps'] = p.upMbps;
        if (p.downMbps != null && p.downMbps! > 0) out['down_mbps'] = p.downMbps;
        if (p.obfsType != null && p.obfsType!.isNotEmpty) {
          out['obfs'] = {
            'type': p.obfsType,
            'password': p.obfsPassword ?? '',
          };
        }
        _attachTls(out, p, forceTls: true);

      case VpnProtocol.tuic:
        out['type'] = 'tuic';
        out['uuid'] = p.uuid ?? '';
        out['password'] = p.password ?? '';
        out['congestion_control'] = p.congestionControl ?? 'bbr';
        out['udp_relay_mode'] = p.udpRelayMode ?? 'native';
        _attachTls(out, p, forceTls: true);

      case VpnProtocol.socks:
        out['type'] = 'socks';
        if (p.uuid != null && p.uuid!.isNotEmpty) out['username'] = p.uuid;
        if (p.password != null && p.password!.isNotEmpty) out['password'] = p.password;

      case VpnProtocol.http:
        out['type'] = 'http';
        if (p.uuid != null && p.uuid!.isNotEmpty) out['username'] = p.uuid;
        if (p.password != null && p.password!.isNotEmpty) out['password'] = p.password;
        _attachTls(out, p);

      case VpnProtocol.wireguard:
        throw StateError('WireGuard must be built as an endpoint');
    }

    return out;
  }

  static void _attachTransport(Map<String, dynamic> out, VpnProfile p) {
    switch (p.transport) {
      case TransportType.tcp:
        return;
      case TransportType.ws:
        out['transport'] = {
          'type': 'ws',
          if (p.path != null && p.path!.isNotEmpty) 'path': p.path,
          if (p.host != null && p.host!.isNotEmpty)
            'headers': {'Host': p.host},
        };
      case TransportType.grpc:
        out['transport'] = {
          'type': 'grpc',
          if (p.serviceName != null && p.serviceName!.isNotEmpty)
            'service_name': p.serviceName,
        };
      case TransportType.httpupgrade:
        out['transport'] = {
          'type': 'httpupgrade',
          if (p.path != null && p.path!.isNotEmpty) 'path': p.path,
          if (p.host != null && p.host!.isNotEmpty) 'host': p.host,
        };
      case TransportType.http:
        out['transport'] = {
          'type': 'http',
          if (p.path != null && p.path!.isNotEmpty) 'path': p.path,
          if (p.host != null && p.host!.isNotEmpty) 'host': [p.host],
        };
    }
  }

  static void _attachTls(
    Map<String, dynamic> out,
    VpnProfile p, {
    bool forceTls = false,
  }) {
    if (!forceTls && p.tlsSecurity == SecurityType.none) return;

    final tls = <String, dynamic>{
      'enabled': true,
      if (p.sni != null && p.sni!.isNotEmpty) 'server_name': p.sni,
      if (p.allowInsecure) 'insecure': true,
      if (p.alpn.isNotEmpty) 'alpn': p.alpn,
    };

    if (p.fingerprint != null && p.fingerprint!.isNotEmpty) {
      tls['utls'] = {
        'enabled': true,
        'fingerprint': p.fingerprint,
      };
    }

    if (p.tlsSecurity == SecurityType.reality) {
      tls['reality'] = {
        'enabled': true,
        'public_key': p.realityPublicKey ?? '',
        if (p.realityShortId != null && p.realityShortId!.isNotEmpty)
          'short_id': p.realityShortId,
      };
    }

    if (p.tlsFragment) {
      tls['fragment'] = true;
      tls['fragment_fallback_delay'] =
          (p.tlsFragmentFallbackDelay?.isNotEmpty == true)
              ? p.tlsFragmentFallbackDelay
              : '500ms';
    }

    out['tls'] = tls;
  }

  static void _attachMultiplex(Map<String, dynamic> out, VpnProfile p) {
    if (!p.muxEnabled) return;
    if (p.protocol == VpnProtocol.vless && (p.flow ?? '').contains('vision')) {
      return; // sing-box forbids multiplex alongside xtls-rprx-vision flow
    }
    out['multiplex'] = {
      'enabled': true,
      'protocol': (p.muxProtocol?.isNotEmpty == true) ? p.muxProtocol : 'h2mux',
      if (p.muxMaxConnections != null && p.muxMaxConnections! > 0)
        'max_connections': p.muxMaxConnections,
      if (p.muxPadding) 'padding': true,
    };
  }
}
