import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/vela_widgets.dart';

class SettingsView extends StatelessWidget {
  final VelaController controller;
  const SettingsView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = VelaStrings(controller.isPersian);
    final settings = controller.settings;
    final telemetry = controller.telemetry;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.language,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 10),
              VelaSegmentedToggle<String>(
                value: settings.languageCode,
                accentFill: true,
                options: const [
                  VelaSegmentOption(value: 'fa', label: 'فارسی (RTL)'),
                  VelaSegmentOption(value: 'en', label: 'English (LTR)'),
                ],
                onChanged: (v) => controller.updateSettings(
                  settings.copyWith(languageCode: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (Platform.isWindows) ...[
          VelaCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.adminElevation),
              subtitle: Text(
                telemetry.isAdmin
                    ? s.elevatedOk
                    : (s.fa
                        ? 'برای حالت TUN روی ویندوز دسترسی Administrator لازم است.'
                        : 'Required for TUN VPN mode on Windows.'),
                style: const TextStyle(color: VelaColors.textMuted),
              ),
              trailing: telemetry.isAdmin
                  ? const Icon(Icons.verified_user_rounded, color: VelaColors.primary)
                  : FilledButton.tonal(
                      onPressed: () async {
                        try {
                          await controller.engine.requestElevation();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.toString())),
                            );
                          }
                        }
                      },
                      child: Text(s.elevateNow),
                    ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.portsAndNetwork,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: settings.mixedPort.toString(),
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.fa ? 'پورت Mixed (SOCKS/HTTP)' : 'Mixed Port',
                      ),
                      onFieldSubmitted: (v) {
                        final port = int.tryParse(v);
                        if (port != null && port > 0 && port <= 65535) {
                          controller.updateSettings(
                            settings.copyWith(mixedPort: port),
                            reconnectIfActive: true,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      initialValue: settings.clashPort.toString(),
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.fa ? 'پورت Clash API' : 'Clash API Port',
                      ),
                      onFieldSubmitted: (v) {
                        final port = int.tryParse(v);
                        if (port != null && port > 0 && port <= 65535) {
                          controller.updateSettings(
                            settings.copyWith(clashPort: port),
                            reconnectIfActive: true,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.fa
                      ? 'اشتراک‌گذاری روی شبکه محلی (Allow LAN)'
                      : 'Allow LAN connections',
                ),
                value: settings.allowLan,
                onChanged: (v) => controller.updateSettings(
                  settings.copyWith(allowLan: v),
                  reconnectIfActive: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.dnsAndCore,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: settings.remoteDns,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Remote DoH Server'),
                      onFieldSubmitted: (v) {
                        if (v.trim().isNotEmpty) {
                          controller.updateSettings(
                            settings.copyWith(remoteDns: v.trim()),
                            reconnectIfActive: true,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      initialValue: settings.directDns,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Direct DNS Server'),
                      onFieldSubmitted: (v) {
                        if (v.trim().isNotEmpty) {
                          controller.updateSettings(
                            settings.copyWith(directDns: v.trim()),
                            reconnectIfActive: true,
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: settings.tunStack,
                decoration: const InputDecoration(labelText: 'TUN Stack'),
                items: const [
                  DropdownMenuItem(value: 'mixed', child: Text('mixed (Recommended)')),
                  DropdownMenuItem(value: 'gvisor', child: Text('gvisor')),
                  DropdownMenuItem(value: 'system', child: Text('system')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    controller.updateSettings(
                      settings.copyWith(tunStack: v),
                      reconnectIfActive: true,
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.appBehavior,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              if (Platform.isWindows) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.fa
                        ? 'کوچک کردن در System Tray هنگام بستن پنجره'
                        : 'Minimize to System Tray on close',
                  ),
                  value: settings.minimizeToTray,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(minimizeToTray: v),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.runAtStartup),
                  value: settings.runAtStartup,
                  onChanged: (v) async {
                    try {
                      await controller.setRunAtStartup(v);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.fa ? 'اتصال خودکار هنگام باز شدن برنامه' : 'Auto-connect on launch',
                ),
                value: settings.autoConnect,
                onChanged: (v) => controller.updateSettings(
                  settings.copyWith(autoConnect: v),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.backupRestore,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _exportBackup(context, s),
                    icon: const Icon(Icons.upload_file_rounded, size: 17),
                    label: Text(s.exportJson),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _importBackup(context, s),
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: Text(s.importJson),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _exportBackup(BuildContext context, VelaStrings s) async {
    final payload = const JsonEncoder.withIndent('  ').convert({
      'settings': controller.settings.toJson(),
      'routing': controller.routing.toJson(),
      'subscriptions': controller.subscriptions.map((e) => e.toJson()).toList(),
      'profiles': controller.profiles.map((e) => e.toJson()).toList(),
    });
    final savedUri = await FilePicker.saveFile(
      dialogTitle: s.exportJson,
      fileName: 'vela-vpn-backup.json',
      allowedExtensions: ['json'],
      bytes: utf8.encode(payload),
    );
    if (savedUri == null) return;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.fa ? 'فایل بکاپ ذخیره شد.' : 'Backup saved.')),
      );
    }
  }

  Future<void> _importBackup(BuildContext context, VelaStrings s) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked.isEmpty) return;
    final bytes = await picked.first.readAsBytes();
    final content = utf8.decode(bytes);
    if (content.isEmpty) return;
    final map = jsonDecode(content) as Map<String, dynamic>;
    if (map['settings'] is Map) {
      await controller.updateSettings(
        AppSettings.fromJson(Map<String, dynamic>.from(map['settings'] as Map)),
      );
    }
    if (map['routing'] is Map) {
      await controller.updateRouting(
        RoutingSettings.fromJson(Map<String, dynamic>.from(map['routing'] as Map)),
      );
    }
    if (map['profiles'] is List) {
      for (final item in map['profiles'] as List) {
        await controller.addManualProfile(
          VpnProfile.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.fa ? 'تنظیمات بازیابی شد.' : 'Backup restored.')),
      );
    }
  }
}
