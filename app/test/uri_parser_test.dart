import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vela_vpn/core/models/vpn_models.dart';
import 'package:vela_vpn/core/parser/uri_parser.dart';

void main() {
  group('UriParser', () {
    test('parses VLESS Reality with Vision flow', () {
      const uri =
          'vless://11111111-1111-1111-1111-111111111111@de.example.com:443'
          '?type=tcp&security=reality&pbk=PubKey123&fp=chrome&sni=google.com'
          '&sid=abcd&flow=xtls-rprx-vision#Germany%20Reality';
      final p = parseSingleUri(uri);
      expect(p.protocol, VpnProtocol.vless);
      expect(p.name, 'Germany Reality');
      expect(p.server, 'de.example.com');
      expect(p.port, 443);
      expect(p.uuid, '11111111-1111-1111-1111-111111111111');
      expect(p.tlsSecurity, SecurityType.reality);
      expect(p.realityPublicKey, 'PubKey123');
      expect(p.realityShortId, 'abcd');
      expect(p.sni, 'google.com');
      expect(p.flow, 'xtls-rprx-vision');
    });

    test('parses VMess Base64 JSON with WebSocket TLS', () {
      final jsonMap = {
        'v': '2',
        'ps': 'NL WS',
        'add': 'nl.example.com',
        'port': '8443',
        'id': '22222222-2222-2222-2222-222222222222',
        'aid': '0',
        'scy': 'auto',
        'net': 'ws',
        'host': 'cdn.example.com',
        'path': '/ray',
        'tls': 'tls',
        'sni': 'cdn.example.com',
      };
      final uri = 'vmess://${base64Encode(utf8.encode(jsonEncode(jsonMap)))}';
      final p = parseSingleUri(uri);
      expect(p.protocol, VpnProtocol.vmess);
      expect(p.name, 'NL WS');
      expect(p.transport, TransportType.ws);
      expect(p.host, 'cdn.example.com');
      expect(p.path, '/ray');
      expect(p.tlsSecurity, SecurityType.tls);
    });

    test('parses Trojan, Hysteria2, and TUIC', () {
      final trojan = parseSingleUri(
        'trojan://pass123@tr.example.com:443?sni=tr.example.com&type=grpc&serviceName=grpcSvc#TrojanNode',
      );
      expect(trojan.protocol, VpnProtocol.trojan);
      expect(trojan.transport, TransportType.grpc);
      expect(trojan.serviceName, 'grpcSvc');

      final hy2 = parseSingleUri(
        'hy2://hyPass@hy.example.com:443?obfs=salamander&obfs-password=obfspw&sni=hy.example.com&insecure=1#Hy2Node',
      );
      expect(hy2.protocol, VpnProtocol.hysteria2);
      expect(hy2.obfsType, 'salamander');
      expect(hy2.obfsPassword, 'obfspw');
      expect(hy2.allowInsecure, isTrue);

      final tuic = parseSingleUri(
        'tuic://33333333-3333-3333-3333-333333333333:tuicPass@tuic.example.com:443?congestion_control=bbr&alpn=h3#TuicNode',
      );
      expect(tuic.protocol, VpnProtocol.tuic);
      expect(tuic.uuid, '33333333-3333-3333-3333-333333333333');
      expect(tuic.password, 'tuicPass');
      expect(tuic.alpn, ['h3']);
    });

    test('parses Shadowsocks SIP002 and legacy format', () {
      final userInfo =
          base64UrlEncode(utf8.encode('aes-256-gcm:secret')).replaceAll('=', '');
      final sip002 = parseSingleUri('ss://$userInfo@ss.example.com:8388#SS1');
      expect(sip002.protocol, VpnProtocol.shadowsocks);
      expect(sip002.method, 'aes-256-gcm');
      expect(sip002.password, 'secret');

      final legacyPayload =
          base64Encode(utf8.encode('chacha20-ietf-poly1305:pw2@ss2.example.com:9000'));
      final legacy = parseSingleUri('ss://$legacyPayload#SS2');
      expect(legacy.server, 'ss2.example.com');
      expect(legacy.port, 9000);
      expect(legacy.method, 'chacha20-ietf-poly1305');
    });

    test('parses WireGuard INI config and Base64 subscription bundle', () {
      const wgConf = '''
[Interface]
PrivateKey = AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
Address = 10.66.0.2/32
MTU = 1280

[Peer]
PublicKey = BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=
Endpoint = wg.example.com:51820
''';
      final wgList = parseManyProfiles(wgConf);
      expect(wgList.length, 1);
      expect(wgList.first.protocol, VpnProtocol.wireguard);
      expect(wgList.first.wgMtu, 1280);

      final rawLines = [
        'vless://11111111-1111-1111-1111-111111111111@a.example.com:443?security=tls#N1',
        'hy2://pw@b.example.com:443#N2',
      ].join('\n');
      final b64Bundle = base64Encode(utf8.encode(rawLines));
      final batch = parseManyProfiles(b64Bundle);
      expect(batch.length, 2);
      expect(batch[0].name, 'N1');
      expect(batch[1].protocol, VpnProtocol.hysteria2);
    });

    test('parses Clash YAML proxies fallback', () {
      const yaml = '''
proxies:
  - name: Clash-VLESS
    type: vless
    server: clash.example.com
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
    tls: true
    network: ws
    ws-opts:
      path: /ws
      headers:
        Host: clash.example.com
''';
      final parsed = parseManyProfiles(yaml);
      expect(parsed.length, 1);
      expect(parsed.first.name, 'Clash-VLESS');
      expect(parsed.first.transport, TransportType.ws);
      expect(parsed.first.path, '/ws');
    });

    test('parses Shadowsocks SIP003 plugin, fragment/mux params, and raw sing-box JSON', () {
      final userInfo =
          base64UrlEncode(utf8.encode('aes-256-gcm:pw')).replaceAll('=', '');
      final ss = parseSingleUri(
        'ss://$userInfo@ss.example.com:8388?plugin=obfs-local%3Bobfs%3Dtls%3Bobfs-host%3Dcdn.example.com&mux=1#SS-Plugin',
      );
      expect(ss.plugin, 'obfs-local');
      expect(ss.pluginOpts, 'obfs=tls;obfs-host=cdn.example.com');
      expect(ss.muxEnabled, isTrue);

      final vlessFrag = parseSingleUri(
        'vless://11111111-1111-1111-1111-111111111111@frag.example.com:443?security=tls&sni=frag.example.com&fragment=1&mux=1#Frag',
      );
      expect(vlessFrag.tlsFragment, isTrue);
      expect(vlessFrag.muxEnabled, isTrue);

      const rawJson = '''
      {
        "outbounds": [
          {
            "type": "vless",
            "tag": "JSON-VLESS",
            "server": "json.example.com",
            "server_port": 443,
            "uuid": "11111111-1111-1111-1111-111111111111",
            "tls": {"enabled": true, "server_name": "json.example.com", "fragment": true},
            "multiplex": {"enabled": true, "protocol": "h2mux"}
          }
        ]
      }
      ''';
      final jsonParsed = parseManyProfiles(rawJson);
      expect(jsonParsed.length, 1);
      expect(jsonParsed.first.name, 'JSON-VLESS');
      expect(jsonParsed.first.tlsFragment, isTrue);
      expect(jsonParsed.first.muxEnabled, isTrue);
    });
  });
}
