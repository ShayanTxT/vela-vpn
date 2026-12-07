import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class RuleSetAssets {
  static const _ruleFiles = <String, String>{
    'geoip-ir': 'assets/rulesets/geoip-ir.srs',
    'geosite-ir': 'assets/rulesets/geosite-ir.srs',
    'geosite-category-ads-all': 'assets/rulesets/geosite-category-ads-all.srs',
  };

  static Map<String, String>? _cached;

  /// Resolves or extracts local `.srs` rule-set files on disk for sing-box.
  static Future<Map<String, String>> ensureRuleSetPaths() async {
    if (_cached != null) return _cached!;

    final resolved = <String, String>{};

    // Fast path for Windows Release bundle or repo checkout.
    if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final cwd = Directory.current.path;
      final candidateDirs = [
        p.join(exeDir, 'data', 'flutter_assets', 'assets', 'rulesets'),
        p.join(exeDir, 'rulesets'),
        p.join(cwd, 'assets', 'rulesets'),
        p.join(cwd, '..', 'core', 'bin', 'rulesets'),
        p.join(cwd, 'core', 'bin', 'rulesets'),
      ];
      for (final dir in candidateDirs) {
        for (final entry in _ruleFiles.entries) {
          if (resolved.containsKey(entry.key)) continue;
          final file = File(p.normalize(p.join(dir, '${entry.key}.srs')));
          if (file.existsSync() && file.lengthSync() > 0) {
            resolved[entry.key] = file.path;
          }
        }
      }
      if (resolved.length == _ruleFiles.length) {
        _cached = resolved;
        return resolved;
      }
    }

    // Extract bundled Flutter assets into app support directory (Android / fallback).
    try {
      final supportDir = await getApplicationSupportDirectory();
      final outDir = Directory(p.join(supportDir.path, 'rulesets'));
      if (!await outDir.exists()) {
        await outDir.create(recursive: true);
      }

      for (final entry in _ruleFiles.entries) {
        if (resolved.containsKey(entry.key)) continue;
        final dstFile = File(p.join(outDir.path, '${entry.key}.srs'));
        try {
          final bytes = await rootBundle.load(entry.value);
          if (!await dstFile.exists() ||
              await dstFile.length() != bytes.lengthInBytes) {
            await dstFile.writeAsBytes(
              bytes.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
              flush: true,
            );
          }
          resolved[entry.key] = dstFile.path;
        } catch (_) {
          // Asset missing in test environment; caller falls back gracefully.
        }
      }
    } catch (_) {
      // path_provider / rootBundle unavailable (e.g. headless unit tests).
    }

    _cached = resolved;
    return resolved;
  }
}
