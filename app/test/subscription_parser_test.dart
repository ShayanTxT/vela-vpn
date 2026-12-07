import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vela_vpn/core/subscription/subscription_parser.dart';

void main() {
  test('SubscriptionService parses base64 payload and subscription-userinfo header', () async {
    final body = base64Encode(utf8.encode([
      'vless://11111111-1111-1111-1111-111111111111@node1.example.com:443?security=tls#Node1',
      'trojan://secret@node2.example.com:443#Node2',
    ].join('\n')));

    final client = MockClient((req) async {
      return http.Response(
        body,
        200,
        headers: {
          'subscription-userinfo': 'upload=1048576; download=2097152; total=10737418240; expire=1893456000',
          'profile-title': 'base64:${base64Encode(utf8.encode('Vela Team'))}',
        },
      );
    });

    final service = SubscriptionService(client: client);
    final res = await service.fetchSubscription(
      'https://sub.example.com/api/v1/client/subscribe',
      subscriptionId: 'sub-1',
    );

    expect(res.title, 'Vela Team');
    expect(res.profiles.length, 2);
    expect(res.profiles.first.subscriptionId, 'sub-1');
    expect(res.userInfo?.uploadBytes, 1048576);
    expect(res.userInfo?.downloadBytes, 2097152);
    expect(res.userInfo?.totalBytes, 10737418240);
    expect(res.userInfo?.expireEpochSeconds, 1893456000);
  });
}
