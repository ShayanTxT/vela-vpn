import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:yaml/yaml.dart';

import '../models/vpn_models.dart';

class UriParseException implements Exception {
  final String message;
  const UriParseException(this.message);

  @override
  String toString() => 'UriParseException: $message';
}

const _uuidGen = Uuid();

/// Decodes standard or URL-safe Base64 strings even when padding `=` is omitted.
String decodeBase64Flex(String raw) {
  final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), '');
  if (cleaned.isEmpty) {
    throw const UriParseException('Empty base64 payload');
  }
  final normalized = cleaned.replaceAll('-', '+').replaceAll('_', '/');
  final remainder = normalized.length % 4;
  final padded = remainder == 0
      ? normalized
      : normalized + '=' * (4 - remainder);
  return utf8.decode(base64.decode(padded), allowMalformed: false);
}

/// Parses either a single share URI, WireGuard INI config, multi-line list, or Base64 bundle.
List<VpnProfile> parseManyProfiles(String rawInput, {String? subscriptionId}) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) return [];

  // Check if entire input is a WireGuard INI config file.
  if (trimmed.contains('[Interface]') && trimmed.contains('[Peer]')) {
    final wg = tryParseWireGuardConf(trimmed, subscriptionId: subscriptionId);
    if (wg != null) return [wg];
  }

  // Try direct lines first.
  var lines = _splitCandidateLines(trimmed);
  var profiles = _parseLines(lines, subscriptionId: subscriptionId);

  // If nothing parsed and input looks like Base64 bundle, decode and re-parse.
  if (profiles.isEmpty && !trimmed.contains('://')) {
    try {
      final decoded = decodeBase64Flex(trimmed);
      lines = _splitCandidateLines(decoded);
      profiles = _parseLines(lines, subscriptionId: subscriptionId);
    } catch (_) {
      // Ignore invalid base64 fallback
    }
  }

  // Fallback: Clash/Mihomo YAML `proxies:` section.
  if (profiles.isEmpty && (trimmed.contains('proxies:') || trimmed.contains('server:'))) {
    profiles = _tryParseClashYaml(trimmed, subscriptionId: subscriptionId);
  }

  // Fallback: Raw sing-box / JSON outbound config.
  if (profiles.isEmpty && (trimmed.startsWith('{') || trimmed.startsWith('['))) {
    profiles = _tryParseSingBoxJson(trimmed, subscriptionId: subscriptionId);
  }

  return profiles;
}

List<String> _splitCandidateLines(String input) {
  return input
      .split(RegExp(r'[\r\n]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();
}

List<VpnProfile> _parseLines(List<String> lines, {String? subscriptionId}) {
  final results = <VpnProfile>[];
  for (final line in lines) {
    try {
      final parsed = parseSingleUri(line, subscriptionId: subscriptionId);
      results.add(parsed);
    } catch (_) {
      // Skip unparseable lines in batch mode
    }
  }
  return results;
}

/// Parses a single VPN share link (`vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://`, `tuic://`, `wg://`, `socks://`, `http://`).
VpnProfile parseSingleUri(String rawUri, {String? subscriptionId}) {
  final trimmed = rawUri.trim();
  if (trimmed.isEmpty) {
    throw const UriParseException('Empty URI');
  }

  final schemeIdx = trimmed.indexOf('://');
  if (schemeIdx <= 0) {
    throw UriParseException('Missing URI scheme in "$trimmed"');
  }
  final scheme = trimmed.substring(0, schemeIdx).toLowerCase();

  return switch (scheme) {
    'vless' => _parseVless(trimmed, subscriptionId: subscriptionId),
    'vmess' => _parseVmess(trimmed, subscriptionId: subscriptionId),
    'trojan' => _parseTrojan(trimmed, subscriptionId: subscriptionId),
    'ss' => _parseShadowsocks(trimmed, subscriptionId: subscriptionId),
    'hy2' || 'hysteria2' => _parseHysteria2(trimmed, subscriptionId: subscriptionId),
    'tuic' => _parseTuic(trimmed, subscriptionId: subscriptionId),
    'wg' || 'wireguard' => _parseWireGuardUri(trimmed, subscriptionId: subscriptionId),
    'socks' || 'socks5' => _parseSimpleProxy(trimmed, VpnProtocol.socks, subscriptionId: subscriptionId),
    'http' || 'https' => _parseSimpleProxy(trimmed, VpnProtocol.http, subscriptionId: subscriptionId),
    _ => throw UriParseException('Unsupported scheme: $scheme'),
  };
}

String _decodeName(String? fragment, String fallback) {
  if (fragment == null || fragment.trim().isEmpty) return fallback;
  try {
    final decoded = Uri.decodeComponent(fragment).trim();
    return decoded.isEmpty ? fallback : decoded;
  } catch (_) {
    return fragment.trim();
  }
}

TransportType _parseTransport(String? raw) {
  return switch ((raw ?? 'tcp').toLowerCase()) {
    'ws' || 'websocket' => TransportType.ws,
    'grpc' => TransportType.grpc,
    'httpupgrade' => TransportType.httpupgrade,
    'http' || 'h2' => TransportType.http,
    _ => TransportType.tcp,
  };
}

SecurityType _parseSecurity(String? raw, {bool hasRealityKey = false}) {
  if (hasRealityKey) return SecurityType.reality;
  return switch ((raw ?? 'none').toLowerCase()) {
    'tls' || 'xtls' => SecurityType.tls,
    'reality' => SecurityType.reality,
    _ => SecurityType.none,
  };
}

List<String> _splitAlpn(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

bool _isTruthy(String? val) {
  final v = (val ?? '').toLowerCase();
  return v == '1' || v == 'true' || v == 'yes';
}

VpnProfile _parseVless(String raw, {String? subscriptionId}) {
  final uri = Uri.parse(raw);
  if (uri.host.isEmpty || uri.port <= 0) {
    throw const UriParseException('VLESS URI missing host or port');
  }
  final q = uri.queryParameters;
  final uuid = Uri.decodeComponent(uri.userInfo);
  if (uuid.isEmpty) {
    throw const UriParseException('VLESS URI missing UUID');
  }
  final pbk = q['pbk'] ?? q['publicKey'];
  final sec = _parseSecurity(q['security'], hasRealityKey: pbk != null && pbk.isNotEmpty);
  final name = _decodeName(uri.fragment, '${uri.host}:${uri.port}');

  return VpnProfile(
    id: _uuidGen.v4(),
    name: name,
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.vless,
    server: uri.host,
    port: uri.port,
    uuid: uuid,
    flow: q['flow']?.isNotEmpty == true ? q['flow'] : null,
    transport: _parseTransport(q['type']),
    path: q['path'],
    host: q['host'],
    serviceName: q['serviceName'],
    tlsSecurity: sec,
    sni: q['sni']?.isNotEmpty == true ? q['sni'] : q['peer'],
    alpn: _splitAlpn(q['alpn']),
    fingerprint: q['fp']?.isNotEmpty == true ? q['fp'] : 'chrome',
    allowInsecure: _isTruthy(q['allowInsecure']) || _isTruthy(q['insecure']),
    realityPublicKey: pbk,
    realityShortId: q['sid'] ?? q['shortId'],
    tlsFragment: _isTruthy(q['fragment']),
    tlsFragmentFallbackDelay: q['fragment_fallback_delay'],
    muxEnabled: _isTruthy(q['mux']),
    muxProtocol: q['muxProtocol'],
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseVmess(String raw, {String? subscriptionId}) {
  final encoded = raw.substring('vmess://'.length).split('#').first.trim();
  final decoded = decodeBase64Flex(encoded);
  final map = jsonDecode(decoded) as Map<String, dynamic>;

  final host = (map['add'] ?? '').toString().trim();
  final port = int.tryParse((map['port'] ?? '').toString()) ?? 0;
  final uuid = (map['id'] ?? '').toString().trim();
  if (host.isEmpty || port <= 0 || uuid.isEmpty) {
    throw const UriParseException('VMess payload missing add/port/id');
  }

  final ps = (map['ps'] ?? '').toString().trim();
  final net = (map['net'] ?? 'tcp').toString();
  final tls = (map['tls'] ?? '').toString().toLowerCase();
  final sni = (map['sni'] ?? map['host'] ?? '').toString().trim();

  return VpnProfile(
    id: _uuidGen.v4(),
    name: ps.isEmpty ? '$host:$port' : ps,
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.vmess,
    server: host,
    port: port,
    uuid: uuid,
    vmessSecurity: (map['scy'] ?? 'auto').toString(),
    alterId: int.tryParse((map['aid'] ?? '0').toString()) ?? 0,
    transport: _parseTransport(net),
    path: map['path']?.toString(),
    host: map['host']?.toString(),
    serviceName: net == 'grpc' ? map['path']?.toString() : null,
    tlsSecurity: tls == 'tls' ? SecurityType.tls : SecurityType.none,
    sni: sni.isEmpty ? null : sni,
    alpn: _splitAlpn(map['alpn']?.toString()),
    fingerprint: map['fp']?.toString(),
    allowInsecure: _isTruthy(map['skip-cert-verify']?.toString()),
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseTrojan(String raw, {String? subscriptionId}) {
  final uri = Uri.parse(raw);
  if (uri.host.isEmpty || uri.port <= 0) {
    throw const UriParseException('Trojan URI missing host or port');
  }
  final password = Uri.decodeComponent(uri.userInfo);
  if (password.isEmpty) {
    throw const UriParseException('Trojan URI missing password');
  }
  final q = uri.queryParameters;
  final pbk = q['pbk'] ?? q['publicKey'];
  final sec = q.containsKey('security') || (pbk != null && pbk.isNotEmpty)
      ? _parseSecurity(q['security'], hasRealityKey: pbk != null && pbk.isNotEmpty)
      : SecurityType.tls;

  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(uri.fragment, '${uri.host}:${uri.port}'),
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.trojan,
    server: uri.host,
    port: uri.port,
    password: password,
    transport: _parseTransport(q['type']),
    path: q['path'],
    host: q['host'],
    serviceName: q['serviceName'],
    tlsSecurity: sec,
    sni: q['sni']?.isNotEmpty == true ? q['sni'] : uri.host,
    alpn: _splitAlpn(q['alpn']),
    fingerprint: q['fp'],
    allowInsecure: _isTruthy(q['allowInsecure']) || _isTruthy(q['insecure']),
    realityPublicKey: pbk,
    realityShortId: q['sid'],
    tlsFragment: _isTruthy(q['fragment']),
    tlsFragmentFallbackDelay: q['fragment_fallback_delay'],
    muxEnabled: _isTruthy(q['mux']),
    muxProtocol: q['muxProtocol'],
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseShadowsocks(String raw, {String? subscriptionId}) {
  final withoutScheme = raw.substring('ss://'.length);
  String? fragment;
  var mainPart = withoutScheme;
  final hashIdx = withoutScheme.indexOf('#');
  if (hashIdx >= 0) {
    fragment = withoutScheme.substring(hashIdx + 1);
    mainPart = withoutScheme.substring(0, hashIdx);
  }

  // Parse SIP003 plugin / mux query parameters if present.
  String? pluginName;
  String? pluginOpts;
  bool muxEnabled = false;
  final qIdx = mainPart.indexOf('?');
  if (qIdx >= 0) {
    final queryStr = mainPart.substring(qIdx + 1);
    mainPart = mainPart.substring(0, qIdx);
    final q = Uri.splitQueryString(queryStr);
    final rawPlugin = q['plugin']?.trim();
    if (rawPlugin != null && rawPlugin.isNotEmpty) {
      final semi = rawPlugin.indexOf(';');
      if (semi > 0) {
        pluginName = rawPlugin.substring(0, semi).trim();
        pluginOpts = rawPlugin.substring(semi + 1).trim();
      } else {
        pluginName = rawPlugin;
      }
    }
    muxEnabled = _isTruthy(q['mux']);
  }

  late String method;
  late String password;
  late String host;
  late int port;

  if (mainPart.contains('@')) {
    final atIdx = mainPart.lastIndexOf('@');
    final userPart = mainPart.substring(0, atIdx);
    final addrPart = mainPart.substring(atIdx + 1);

    String creds;
    if (userPart.contains(':')) {
      creds = Uri.decodeComponent(userPart);
    } else {
      creds = decodeBase64Flex(userPart);
    }
    final colonIdx = creds.indexOf(':');
    if (colonIdx <= 0) {
      throw const UriParseException('Shadowsocks credentials missing method:password');
    }
    method = creds.substring(0, colonIdx);
    password = creds.substring(colonIdx + 1);

    final parsedAddr = Uri.parse('ss://$addrPart');
    host = parsedAddr.host;
    port = parsedAddr.port;
  } else {
    // Legacy full-base64 format: ss://base64(method:password@host:port)
    final decoded = decodeBase64Flex(mainPart);
    final atIdx = decoded.lastIndexOf('@');
    if (atIdx <= 0) {
      throw const UriParseException('Legacy Shadowsocks URI missing @');
    }
    final creds = decoded.substring(0, atIdx);
    final addrPart = decoded.substring(atIdx + 1);
    final colonIdx = creds.indexOf(':');
    if (colonIdx <= 0) {
      throw const UriParseException('Legacy Shadowsocks missing method:password');
    }
    method = creds.substring(0, colonIdx);
    password = creds.substring(colonIdx + 1);
    final parsedAddr = Uri.parse('ss://$addrPart');
    host = parsedAddr.host;
    port = parsedAddr.port;
  }

  if (host.isEmpty || port <= 0) {
    throw const UriParseException('Shadowsocks URI missing host or port');
  }

  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(fragment, '$host:$port'),
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.shadowsocks,
    server: host,
    port: port,
    method: method,
    password: password,
    plugin: pluginName,
    pluginOpts: pluginOpts,
    muxEnabled: muxEnabled,
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseHysteria2(String raw, {String? subscriptionId}) {
  final normalized = raw.startsWith('hysteria2://')
      ? raw
      : 'hysteria2://${raw.substring('hy2://'.length)}';
  final uri = Uri.parse(normalized);
  if (uri.host.isEmpty) {
    throw const UriParseException('Hysteria2 URI missing host');
  }
  final port = uri.port > 0 ? uri.port : 443;
  final password = Uri.decodeComponent(uri.userInfo);
  final q = uri.queryParameters;

  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(uri.fragment, '${uri.host}:$port'),
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.hysteria2,
    server: uri.host,
    port: port,
    password: password,
    tlsSecurity: SecurityType.tls,
    sni: q['sni']?.isNotEmpty == true ? q['sni'] : uri.host,
    alpn: _splitAlpn(q['alpn']),
    allowInsecure: _isTruthy(q['insecure']) || _isTruthy(q['allowInsecure']),
    obfsType: q['obfs'],
    obfsPassword: q['obfs-password'],
    upMbps: int.tryParse(q['upmbps'] ?? ''),
    downMbps: int.tryParse(q['downmbps'] ?? ''),
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseTuic(String raw, {String? subscriptionId}) {
  final uri = Uri.parse(raw);
  if (uri.host.isEmpty || uri.port <= 0) {
    throw const UriParseException('TUIC URI missing host or port');
  }
  final decodedUser = Uri.decodeComponent(uri.userInfo);
  final colonIdx = decodedUser.indexOf(':');
  final uuid = colonIdx >= 0 ? decodedUser.substring(0, colonIdx) : decodedUser;
  final password = colonIdx >= 0 ? decodedUser.substring(colonIdx + 1) : '';
  final q = uri.queryParameters;

  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(uri.fragment, '${uri.host}:${uri.port}'),
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.tuic,
    server: uri.host,
    port: uri.port,
    uuid: uuid,
    password: password,
    tlsSecurity: SecurityType.tls,
    sni: q['sni']?.isNotEmpty == true ? q['sni'] : uri.host,
    alpn: _splitAlpn(q['alpn']),
    allowInsecure: _isTruthy(q['allow_insecure']) || _isTruthy(q['insecure']),
    congestionControl: q['congestion_control'] ?? 'bbr',
    udpRelayMode: q['udp_relay_mode'] ?? 'native',
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseWireGuardUri(String raw, {String? subscriptionId}) {
  final uri = Uri.parse(raw);
  if (uri.host.isEmpty || uri.port <= 0) {
    throw const UriParseException('WireGuard URI missing host or port');
  }
  final q = uri.queryParameters;
  final privateKey = Uri.decodeComponent(uri.userInfo).isNotEmpty
      ? Uri.decodeComponent(uri.userInfo)
      : (q['privatekey'] ?? q['private_key'] ?? '');
  final publicKey = q['publickey'] ?? q['public_key'] ?? '';
  if (privateKey.isEmpty || publicKey.isEmpty) {
    throw const UriParseException('WireGuard URI missing private or public key');
  }
  final addresses = (q['address'] ?? '10.0.0.2/32')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  List<int>? reserved;
  if ((q['reserved'] ?? '').isNotEmpty) {
    reserved = q['reserved']!
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
  }

  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(uri.fragment, '${uri.host}:${uri.port}'),
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.wireguard,
    server: uri.host,
    port: uri.port,
    wgPrivateKey: privateKey,
    wgPublicKey: publicKey,
    wgPresharedKey: q['presharedkey'] ?? q['psk'],
    wgAddresses: addresses,
    wgReserved: reserved,
    wgMtu: int.tryParse(q['mtu'] ?? ''),
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

VpnProfile? tryParseWireGuardConf(String confText, {String? subscriptionId, String? name}) {
  final iface = <String, String>{};
  final peer = <String, String>{};
  var section = '';
  for (final rawLine in confText.split(RegExp(r'[\r\n]+'))) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim().toLowerCase();
      continue;
    }
    final eqIdx = line.indexOf('=');
    if (eqIdx <= 0) continue;
    final k = line.substring(0, eqIdx).trim().toLowerCase();
    final v = line.substring(eqIdx + 1).trim();
    if (section == 'interface') iface[k] = v;
    if (section == 'peer') peer[k] = v;
  }

  final priv = iface['privatekey'];
  final pub = peer['publickey'];
  final endpoint = peer['endpoint'];
  if (priv == null || pub == null || endpoint == null) return null;

  final parsedEndpoint = Uri.parse('wg://$endpoint');
  if (parsedEndpoint.host.isEmpty || parsedEndpoint.port <= 0) return null;

  final addrs = (iface['address'] ?? '10.0.0.2/32')
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  return VpnProfile(
    id: _uuidGen.v4(),
    name: name ?? '${parsedEndpoint.host}:${parsedEndpoint.port}',
    subscriptionId: subscriptionId,
    protocol: VpnProtocol.wireguard,
    server: parsedEndpoint.host,
    port: parsedEndpoint.port,
    wgPrivateKey: priv,
    wgPublicKey: pub,
    wgPresharedKey: peer['presharedkey'],
    wgAddresses: addrs,
    wgMtu: int.tryParse(iface['mtu'] ?? ''),
    rawUri: confText,
    createdAt: DateTime.now(),
  );
}

VpnProfile _parseSimpleProxy(
  String raw,
  VpnProtocol protocol, {
  String? subscriptionId,
}) {
  final uri = Uri.parse(raw);
  if (uri.host.isEmpty || uri.port <= 0) {
    throw const UriParseException('Proxy URI missing host or port');
  }
  String? user;
  String? pass;
  if (uri.userInfo.isNotEmpty) {
    final decoded = Uri.decodeComponent(uri.userInfo);
    final idx = decoded.indexOf(':');
    if (idx >= 0) {
      user = decoded.substring(0, idx);
      pass = decoded.substring(idx + 1);
    } else {
      user = decoded;
    }
  }
  return VpnProfile(
    id: _uuidGen.v4(),
    name: _decodeName(uri.fragment, '${uri.host}:${uri.port}'),
    subscriptionId: subscriptionId,
    protocol: protocol,
    server: uri.host,
    port: uri.port,
    uuid: user,
    password: pass,
    tlsSecurity: uri.scheme.toLowerCase() == 'https'
        ? SecurityType.tls
        : SecurityType.none,
    rawUri: raw,
    createdAt: DateTime.now(),
  );
}

List<VpnProfile> _tryParseClashYaml(String yamlText, {String? subscriptionId}) {
  try {
    final doc = loadYaml(yamlText);
    if (doc is! YamlMap || doc['proxies'] is! YamlList) return [];
    final proxies = doc['proxies'] as YamlList;
    final out = <VpnProfile>[];
    for (final item in proxies) {
      if (item is! YamlMap) continue;
      final type = (item['type'] ?? '').toString().toLowerCase();
      final name = (item['name'] ?? '').toString();
      final server = (item['server'] ?? '').toString();
      final port = int.tryParse((item['port'] ?? '').toString()) ?? 0;
      if (server.isEmpty || port <= 0) continue;

      final wsOpts = item['ws-opts'] is YamlMap ? item['ws-opts'] as YamlMap : null;
      final wsHeaders = wsOpts != null && wsOpts['headers'] is YamlMap
          ? wsOpts['headers'] as YamlMap
          : null;
      final grpcOpts = item['grpc-opts'] is YamlMap ? item['grpc-opts'] as YamlMap : null;
      final realityOpts = item['reality-opts'] is YamlMap ? item['reality-opts'] as YamlMap : null;

      VpnProfile? p;
      switch (type) {
        case 'vless':
          p = VpnProfile(
            id: _uuidGen.v4(),
            name: name.isEmpty ? '$server:$port' : name,
            subscriptionId: subscriptionId,
            protocol: VpnProtocol.vless,
            server: server,
            port: port,
            uuid: item['uuid']?.toString(),
            flow: item['flow']?.toString(),
            transport: _parseTransport(item['network']?.toString()),
            path: wsOpts?['path']?.toString(),
            host: wsHeaders?['Host']?.toString(),
            serviceName: grpcOpts?['grpc-service-name']?.toString(),
            tlsSecurity: _parseSecurity(
              _isTruthy(item['tls']?.toString()) ? 'tls' : 'none',
              hasRealityKey: realityOpts?['public-key'] != null,
            ),
            sni: (item['servername'] ?? item['sni'])?.toString(),
            fingerprint: item['client-fingerprint']?.toString() ?? 'chrome',
            allowInsecure: _isTruthy(item['skip-cert-verify']?.toString()),
            realityPublicKey: realityOpts?['public-key']?.toString(),
            realityShortId: realityOpts?['short-id']?.toString(),
            rawUri: 'clash://$name',
            createdAt: DateTime.now(),
          );
        case 'vmess':
          p = VpnProfile(
            id: _uuidGen.v4(),
            name: name.isEmpty ? '$server:$port' : name,
            subscriptionId: subscriptionId,
            protocol: VpnProtocol.vmess,
            server: server,
            port: port,
            uuid: item['uuid']?.toString(),
            vmessSecurity: item['cipher']?.toString() ?? 'auto',
            alterId: int.tryParse((item['alterId'] ?? '0').toString()) ?? 0,
            transport: _parseTransport(item['network']?.toString()),
            path: wsOpts?['path']?.toString(),
            host: wsHeaders?['Host']?.toString(),
            tlsSecurity: _isTruthy(item['tls']?.toString())
                ? SecurityType.tls
                : SecurityType.none,
            sni: item['servername']?.toString(),
            allowInsecure: _isTruthy(item['skip-cert-verify']?.toString()),
            rawUri: 'clash://$name',
            createdAt: DateTime.now(),
          );
        case 'trojan':
          p = VpnProfile(
            id: _uuidGen.v4(),
            name: name.isEmpty ? '$server:$port' : name,
            subscriptionId: subscriptionId,
            protocol: VpnProtocol.trojan,
            server: server,
            port: port,
            password: item['password']?.toString(),
            transport: _parseTransport(item['network']?.toString()),
            path: wsOpts?['path']?.toString(),
            host: wsHeaders?['Host']?.toString(),
            tlsSecurity: SecurityType.tls,
            sni: item['sni']?.toString() ?? server,
            allowInsecure: _isTruthy(item['skip-cert-verify']?.toString()),
            rawUri: 'clash://$name',
            createdAt: DateTime.now(),
          );
        case 'ss':
          p = VpnProfile(
            id: _uuidGen.v4(),
            name: name.isEmpty ? '$server:$port' : name,
            subscriptionId: subscriptionId,
            protocol: VpnProtocol.shadowsocks,
            server: server,
            port: port,
            method: item['cipher']?.toString(),
            password: item['password']?.toString(),
            rawUri: 'clash://$name',
            createdAt: DateTime.now(),
          );
        case 'hysteria2':
          p = VpnProfile(
            id: _uuidGen.v4(),
            name: name.isEmpty ? '$server:$port' : name,
            subscriptionId: subscriptionId,
            protocol: VpnProtocol.hysteria2,
            server: server,
            port: port,
            password: item['password']?.toString(),
            tlsSecurity: SecurityType.tls,
            sni: item['sni']?.toString() ?? server,
            allowInsecure: _isTruthy(item['skip-cert-verify']?.toString()),
            obfsType: item['obfs']?.toString(),
            obfsPassword: item['obfs-password']?.toString(),
            rawUri: 'clash://$name',
            createdAt: DateTime.now(),
          );
      }
      if (p != null) out.add(p);
    }
    return out;
  } catch (_) {
    return [];
  }
}

/// Parses raw sing-box JSON configs, outbound arrays, or single outbound JSON objects.
List<VpnProfile> _tryParseSingBoxJson(String rawJson, {String? subscriptionId}) {
  try {
    final decoded = jsonDecode(rawJson);
    final candidates = <Map<String, dynamic>>[];
    if (decoded is Map<String, dynamic>) {
      if (decoded['outbounds'] is List) {
        for (final o in decoded['outbounds'] as List) {
          if (o is Map) candidates.add(Map<String, dynamic>.from(o));
        }
      }
      if (decoded['endpoints'] is List) {
        for (final ep in decoded['endpoints'] as List) {
          if (ep is Map) candidates.add(Map<String, dynamic>.from(ep));
        }
      }
      if (candidates.isEmpty && decoded['type'] != null) {
        candidates.add(decoded);
      }
    } else if (decoded is List) {
      for (final item in decoded) {
        if (item is Map) candidates.add(Map<String, dynamic>.from(item));
      }
    }

    final results = <VpnProfile>[];
    for (final m in candidates) {
      final profile = _singBoxMapToProfile(m, subscriptionId: subscriptionId);
      if (profile != null) results.add(profile);
    }
    return results;
  } catch (_) {
    return [];
  }
}

VpnProfile? _singBoxMapToProfile(
  Map<String, dynamic> m, {
  String? subscriptionId,
}) {
  final type = (m['type'] ?? '').toString().toLowerCase();
  final tag = (m['tag'] ?? '').toString().trim();

  if (type == 'wireguard') {
    final peers = m['peers'] as List?;
    if (peers == null || peers.isEmpty || peers.first is! Map) return null;
    final peer = Map<String, dynamic>.from(peers.first as Map);
    final server = (peer['address'] ?? m['server'] ?? '').toString();
    final port = (peer['port'] as num?)?.toInt() ?? 51820;
    if (server.isEmpty) return null;
    return VpnProfile(
      id: _uuidGen.v4(),
      name: tag.isEmpty ? '$server:$port' : tag,
      subscriptionId: subscriptionId,
      protocol: VpnProtocol.wireguard,
      server: server,
      port: port,
      wgPrivateKey: m['private_key']?.toString(),
      wgPublicKey: peer['public_key']?.toString(),
      wgPresharedKey: peer['pre_shared_key']?.toString(),
      wgAddresses: (m['address'] as List?)?.map((e) => e.toString()).toList() ??
          const ['10.0.0.2/32'],
      wgReserved:
          (peer['reserved'] as List?)?.map((e) => (e as num).toInt()).toList(),
      wgMtu: (m['mtu'] as num?)?.toInt(),
      rawUri: jsonEncode(m),
      createdAt: DateTime.now(),
    );
  }

  final server = (m['server'] ?? '').toString();
  final port = (m['server_port'] as num?)?.toInt() ?? 0;
  if (server.isEmpty || port <= 0) return null;

  final proto = switch (type) {
    'vless' => VpnProtocol.vless,
    'vmess' => VpnProtocol.vmess,
    'trojan' => VpnProtocol.trojan,
    'shadowsocks' => VpnProtocol.shadowsocks,
    'hysteria2' => VpnProtocol.hysteria2,
    'tuic' => VpnProtocol.tuic,
    'socks' => VpnProtocol.socks,
    'http' => VpnProtocol.http,
    _ => null,
  };
  if (proto == null) return null;

  final transportMap = m['transport'] is Map
      ? Map<String, dynamic>.from(m['transport'] as Map)
      : null;
  final wsHeaders = transportMap?['headers'] is Map
      ? Map<String, dynamic>.from(transportMap!['headers'] as Map)
      : null;
  final tlsMap = m['tls'] is Map
      ? Map<String, dynamic>.from(m['tls'] as Map)
      : null;
  final utlsMap = tlsMap?['utls'] is Map
      ? Map<String, dynamic>.from(tlsMap!['utls'] as Map)
      : null;
  final realityMap = tlsMap?['reality'] is Map
      ? Map<String, dynamic>.from(tlsMap!['reality'] as Map)
      : null;
  final muxMap = m['multiplex'] is Map
      ? Map<String, dynamic>.from(m['multiplex'] as Map)
      : null;
  final obfsMap = m['obfs'] is Map
      ? Map<String, dynamic>.from(m['obfs'] as Map)
      : null;

  final sec = realityMap?['enabled'] == true
      ? SecurityType.reality
      : (tlsMap?['enabled'] == true ? SecurityType.tls : SecurityType.none);

  String? hostHeader = wsHeaders?['Host']?.toString();
  hostHeader ??= transportMap?['host'] is List && (transportMap!['host'] as List).isNotEmpty
      ? (transportMap['host'] as List).first.toString()
      : transportMap?['host']?.toString();

  return VpnProfile(
    id: _uuidGen.v4(),
    name: tag.isEmpty ? '$server:$port' : tag,
    subscriptionId: subscriptionId,
    protocol: proto,
    server: server,
    port: port,
    uuid: (m['uuid'] ?? m['username'])?.toString(),
    password: m['password']?.toString(),
    flow: m['flow']?.toString(),
    method: m['method']?.toString(),
    vmessSecurity: proto == VpnProtocol.vmess ? m['security']?.toString() : null,
    alterId: (m['alter_id'] as num?)?.toInt(),
    plugin: m['plugin']?.toString(),
    pluginOpts: m['plugin_opts']?.toString(),
    transport: _parseTransport(transportMap?['type']?.toString()),
    path: transportMap?['path']?.toString(),
    host: hostHeader,
    serviceName: transportMap?['service_name']?.toString(),
    tlsSecurity: sec,
    sni: tlsMap?['server_name']?.toString(),
    alpn: (tlsMap?['alpn'] as List?)?.map((e) => e.toString()).toList() ?? const [],
    fingerprint: utlsMap?['fingerprint']?.toString(),
    allowInsecure: tlsMap?['insecure'] == true,
    realityPublicKey: realityMap?['public_key']?.toString(),
    realityShortId: realityMap?['short_id']?.toString(),
    tlsFragment: tlsMap?['fragment'] == true,
    tlsFragmentFallbackDelay: tlsMap?['fragment_fallback_delay']?.toString(),
    muxEnabled: muxMap?['enabled'] == true,
    muxProtocol: muxMap?['protocol']?.toString(),
    muxMaxConnections: (muxMap?['max_connections'] as num?)?.toInt(),
    muxPadding: muxMap?['padding'] == true,
    obfsType: obfsMap?['type']?.toString(),
    obfsPassword: obfsMap?['password']?.toString(),
    upMbps: (m['up_mbps'] as num?)?.toInt(),
    downMbps: (m['down_mbps'] as num?)?.toInt(),
    congestionControl: m['congestion_control']?.toString(),
    udpRelayMode: m['udp_relay_mode']?.toString(),
    rawUri: '',
    createdAt: DateTime.now(),
  );
}

/// Serializes a VpnProfile back into a shareable URI (for QR export / copy link).
String exportProfileUri(VpnProfile p) {
  if (p.rawUri.isNotEmpty && p.rawUri.contains('://') && !p.rawUri.startsWith('clash://')) {
    return p.rawUri;
  }
  final frag = Uri.encodeComponent(p.name);
  switch (p.protocol) {
    case VpnProtocol.vless:
      final params = <String, String>{
        'type': p.transport.name,
        if (p.tlsSecurity != SecurityType.none) 'security': p.tlsSecurity.name,
        if (p.sni != null) 'sni': p.sni!,
        if (p.flow != null) 'flow': p.flow!,
        if (p.fingerprint != null) 'fp': p.fingerprint!,
        if (p.realityPublicKey != null) 'pbk': p.realityPublicKey!,
        if (p.realityShortId != null) 'sid': p.realityShortId!,
        if (p.path != null) 'path': p.path!,
        if (p.host != null) 'host': p.host!,
        if (p.serviceName != null) 'serviceName': p.serviceName!,
        if (p.tlsFragment) 'fragment': '1',
        if (p.muxEnabled) 'mux': '1',
      };
      return Uri(
        scheme: 'vless',
        userInfo: p.uuid ?? '',
        host: p.server,
        port: p.port,
        queryParameters: params,
        fragment: p.name,
      ).toString();
    case VpnProtocol.vmess:
      final payload = jsonEncode({
        'v': '2',
        'ps': p.name,
        'add': p.server,
        'port': p.port.toString(),
        'id': p.uuid ?? '',
        'aid': (p.alterId ?? 0).toString(),
        'scy': p.vmessSecurity ?? 'auto',
        'net': p.transport.name,
        'host': p.host ?? '',
        'path': p.path ?? '',
        'tls': p.tlsSecurity == SecurityType.tls ? 'tls' : '',
        if (p.sni != null) 'sni': p.sni,
      });
      return 'vmess://${base64Encode(utf8.encode(payload))}';
    case VpnProtocol.trojan:
      final params = <String, String>{
        'type': p.transport.name,
        if (p.sni != null) 'sni': p.sni!,
        if (p.allowInsecure) 'allowInsecure': '1',
        if (p.tlsFragment) 'fragment': '1',
        if (p.muxEnabled) 'mux': '1',
      };
      return Uri(
        scheme: 'trojan',
        userInfo: p.password ?? '',
        host: p.server,
        port: p.port,
        queryParameters: params,
        fragment: p.name,
      ).toString();
    case VpnProtocol.shadowsocks:
      final userInfo = base64UrlEncode(utf8.encode('${p.method ?? 'aes-256-gcm'}:${p.password ?? ''}'))
          .replaceAll('=', '');
      final pluginQuery = (p.plugin != null && p.plugin!.isNotEmpty)
          ? '?plugin=${Uri.encodeComponent(p.pluginOpts != null && p.pluginOpts!.isNotEmpty ? '${p.plugin};${p.pluginOpts}' : p.plugin!)}'
          : '';
      return 'ss://$userInfo@${p.server}:${p.port}$pluginQuery#$frag';
    case VpnProtocol.hysteria2:
      final params = <String, String>{
        if (p.sni != null) 'sni': p.sni!,
        if (p.allowInsecure) 'insecure': '1',
        if (p.obfsType != null) 'obfs': p.obfsType!,
        if (p.obfsPassword != null) 'obfs-password': p.obfsPassword!,
      };
      return Uri(
        scheme: 'hy2',
        userInfo: p.password ?? '',
        host: p.server,
        port: p.port,
        queryParameters: params.isEmpty ? null : params,
        fragment: p.name,
      ).toString();
    case VpnProtocol.tuic:
      return Uri(
        scheme: 'tuic',
        userInfo: '${p.uuid ?? ''}:${p.password ?? ''}',
        host: p.server,
        port: p.port,
        queryParameters: {
          if (p.sni != null) 'sni': p.sni!,
          if (p.congestionControl != null) 'congestion_control': p.congestionControl!,
        },
        fragment: p.name,
      ).toString();
    case VpnProtocol.wireguard:
      return Uri(
        scheme: 'wg',
        userInfo: p.wgPrivateKey ?? '',
        host: p.server,
        port: p.port,
        queryParameters: {
          if (p.wgPublicKey != null) 'publickey': p.wgPublicKey!,
          if (p.wgAddresses.isNotEmpty) 'address': p.wgAddresses.join(','),
        },
        fragment: p.name,
      ).toString();
    case VpnProtocol.socks:
    case VpnProtocol.http:
      return Uri(
        scheme: p.protocol == VpnProtocol.socks ? 'socks' : 'http',
        userInfo: p.uuid != null ? '${p.uuid}:${p.password ?? ''}' : '',
        host: p.server,
        port: p.port,
        fragment: p.name,
      ).toString();
  }
}
