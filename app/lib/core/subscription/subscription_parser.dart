import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/vpn_models.dart';
import '../parser/uri_parser.dart';

class SubscriptionUserInfo {
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final int? expireEpochSeconds;

  const SubscriptionUserInfo({
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireEpochSeconds,
  });

  static SubscriptionUserInfo? parseHeader(String? headerValue) {
    if (headerValue == null || headerValue.trim().isEmpty) return null;
    final parts = headerValue.split(';');
    int? up;
    int? down;
    int? total;
    int? expire;
    for (final part in parts) {
      final kv = part.split('=');
      if (kv.length != 2) continue;
      final key = kv[0].trim().toLowerCase();
      final val = int.tryParse(kv[1].trim());
      switch (key) {
        case 'upload':
          up = val;
        case 'download':
          down = val;
        case 'total':
          total = val;
        case 'expire':
          expire = val;
      }
    }
    if (up == null && down == null && total == null && expire == null) {
      return null;
    }
    return SubscriptionUserInfo(
      uploadBytes: up,
      downloadBytes: down,
      totalBytes: total,
      expireEpochSeconds: expire,
    );
  }
}

class SubscriptionFetchResult {
  final List<VpnProfile> profiles;
  final SubscriptionUserInfo? userInfo;
  final String? title;

  const SubscriptionFetchResult({
    required this.profiles,
    this.userInfo,
    this.title,
  });
}

class SubscriptionService {
  final http.Client _client;

  SubscriptionService({http.Client? client}) : _client = client ?? http.Client();

  Future<SubscriptionFetchResult> fetchSubscription(
    String url, {
    required String subscriptionId,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const FormatException('Invalid subscription URL (must start with http:// or https://)');
    }

    final response = await _client.get(
      uri,
      headers: const {
        'User-Agent': 'VelaVPN/1.0 (sing-box; v2rayN-compatible)',
        'Accept': '*/*',
      },
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('HTTP ${response.statusCode} while fetching subscription');
    }

    final headersLower = <String, String>{
      for (final entry in response.headers.entries) entry.key.toLowerCase(): entry.value,
    };

    final userInfo = SubscriptionUserInfo.parseHeader(headersLower['subscription-userinfo']);
    final title = _decodeProfileTitle(headersLower['profile-title']);
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);

    final profiles = parseManyProfiles(body, subscriptionId: subscriptionId);
    if (profiles.isEmpty) {
      throw const FormatException('No supported proxy profiles found in subscription response');
    }

    return SubscriptionFetchResult(
      profiles: profiles,
      userInfo: userInfo,
      title: title,
    );
  }

  static String? _decodeProfileTitle(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.toLowerCase().startsWith('base64:')) {
      try {
        return decodeBase64Flex(trimmed.substring(7));
      } catch (_) {
        return trimmed;
      }
    }
    return trimmed;
  }
}
