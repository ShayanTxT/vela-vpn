import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vela_vpn/core/config/singbox_config_builder.dart';
import 'package:vela_vpn/core/models/vpn_models.dart';
import 'package:vela_vpn/core/parser/uri_parser.dart';

void main() {
  test('SingBoxConfigBuilder generates valid sing-box 1.14 configs across protocols', () {
    final samples = [
      'vless://11111111-1111-1111-1111-111111111111@vless.example.com:443?type=tcp&security=reality&pbk=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&fp=chrome&sni=google.com&sid=01ab&flow=xtls-rprx-vision#VLESS',
      'trojan://pw@tr.example.com:443?type=ws&path=%2Fws&host=tr.example.com#Trojan',
      'ss://YWVzLTI1Ni1nY206c2VjcmV0@ss.example.com:8388#SS',
      'hy2://pw@hy.example.com:443?obfs=salamander&obfs-password=opw&sni=hy.example.com#Hy2',
      'tuic://11111111-1111-1111-1111-111111111111:pw@tuic.example.com:443?alpn=h3#Tuic',
      'wg://AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=@wg.example.com:51820?publickey=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=&address=10.0.0.2/32#WG',
    ];

    const settings = AppSettings(connectionMode: ConnectionMode.tun);
    const routing = RoutingSettings(
      mode: RoutingMode.rule,
      bypassLan: true,
      bypassIranDomains: true,
      blockAdsDomains: true,
      strictIpMode: true,
      blockWebRtcLeak: true,
      sensitiveProfileId: 'pinned-node',
      sensitiveDomains: ['openai.com', 'binance.com'],
      customRules: [
        RoutingRule(
          id: 'r1',
          name: 'Work',
          matchType: RuleMatchType.domainSuffix,
          value: 'internal.company.com',
          action: RuleAction.direct,
        ),
      ],
    );

    final sensitiveNode = parseSingleUri(
      'vless://22222222-2222-2222-2222-222222222222@clean.example.com:443?security=tls#CleanStaticIP',
    ).copyWith(id: 'pinned-node');

    final singBoxExe = File('../core/bin/sing-box.exe');
    final tempDir = singBoxExe.existsSync()
        ? Directory.systemTemp.createTempSync('vela-sb-check-')
        : null;

    try {
      for (final uri in samples) {
        final profile = parseSingleUri(uri);
        final jsonStr = SingBoxConfigBuilder.buildJsonString(
          profile: profile,
          sensitiveProfile: sensitiveNode,
          settings: settings,
          routing: routing,
          mode: ConnectionMode.tun,
          clashSecret: 'secret',
        );

        expect(jsonStr, contains('"clash_api"'));
        expect(jsonStr, contains('"ipv4_only"'));
        expect(jsonStr, contains('"sensitive-node"'));
        if (tempDir != null) {
          final f = File('${tempDir.path}/${profile.protocol.name}.json');
          f.writeAsStringSync(jsonStr);
          final res = Process.runSync(singBoxExe.path, ['check', '-c', f.path]);
          expect(
            res.exitCode,
            0,
            reason: 'sing-box check failed for ${profile.protocol}: ${res.stderr}',
          );
        }
      }
    } finally {
      tempDir?.deleteSync(recursive: true);
    }
  });

  test('SingBoxConfigBuilder builds valid Geo rule_set, auto-failover, chain detour, fragment & mux', () {
    final mainNode = parseSingleUri(
      'vless://11111111-1111-1111-1111-111111111111@edge.example.com:443?security=tls&sni=edge.example.com&fragment=1&mux=1#Main',
    );
    final detourNode = parseSingleUri(
      'wg://AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=@warp.example.com:51820?publickey=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=&address=10.0.0.2/32#Warp',
    ).copyWith(id: 'detour-warp');
    final backupNode = parseSingleUri(
      'trojan://pw2@backup.example.com:443?sni=backup.example.com#Backup',
    ).copyWith(id: 'backup-1');

    final rulesMap = <String, String>{};
    for (final name in ['geoip-ir', 'geosite-ir', 'geosite-category-ads-all']) {
      final f = File('../core/bin/rulesets/$name.srs');
      if (f.existsSync()) rulesMap[name] = f.absolute.path;
    }

    const settings = AppSettings(
      connectionMode: ConnectionMode.tun,
      perAppSplitEnabled: true,
      perAppWhitelistMode: true,
      bypassedPackages: ['com.android.chrome'],
    );
    const routing = RoutingSettings(
      mode: RoutingMode.rule,
      bypassLan: true,
      bypassIranDomains: true,
      blockAdsDomains: true,
      strictIpMode: true,
      blockWebRtcLeak: true,
      autoFailover: true,
      blockQuic: true,
      useGeoRuleSets: true,
    );

    final androidCfg = SingBoxConfigBuilder.buildJsonString(
      profile: mainNode,
      detourProfile: detourNode,
      failoverProfiles: [backupNode],
      ruleSetPaths: rulesMap,
      settings: settings,
      routing: routing,
      mode: ConnectionMode.tun,
      forAndroid: true,
    );

    expect(androidCfg, contains('"auto-failover"'));
    expect(androidCfg, contains('"urltest"'));
    expect(androidCfg, contains('"detour": "detour-node"'));
    expect(androidCfg, contains('"fragment": true'));
    expect(androidCfg, contains('"multiplex"'));
    expect(androidCfg, contains('"include_package"'));
    expect(androidCfg, contains('"::/0"'));
    if (rulesMap.isNotEmpty) {
      expect(androidCfg, contains('"geosite-ir"'));
      expect(androidCfg, contains('"geosite-category-ads-all"'));
    }

    final desktopCfg = SingBoxConfigBuilder.buildJsonString(
      profile: mainNode,
      detourProfile: detourNode,
      failoverProfiles: [backupNode],
      ruleSetPaths: rulesMap,
      settings: settings,
      routing: routing,
      mode: ConnectionMode.systemProxy,
      clashSecret: 'secret',
    );
    final singBoxExe = File('../core/bin/sing-box.exe');
    if (singBoxExe.existsSync()) {
      final tmp = Directory.systemTemp.createTempSync('vela-full-check-');
      try {
        final cfgFile = File('${tmp.path}/full.json')..writeAsStringSync(desktopCfg);
        final res = Process.runSync(singBoxExe.path, ['check', '-c', cfgFile.path]);
        expect(
          res.exitCode,
          0,
          reason: 'sing-box check failed on full features: ${res.stderr}',
        );
      } finally {
        tmp.deleteSync(recursive: true);
      }
    }
  });
}
