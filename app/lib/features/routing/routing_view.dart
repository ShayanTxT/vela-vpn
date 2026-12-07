import 'dart:io';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/vela_widgets.dart';
import 'app_picker_dialog.dart';

class RoutingView extends StatelessWidget {
  final VelaController controller;
  const RoutingView({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = VelaStrings(controller.isPersian);
    final routing = controller.routing;
    final settings = controller.settings;
    final realProfiles =
        controller.profiles.where((p) => !p.isInfoNode).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Dedicated Strict IP & Sensitive Sites Guard Card
        VelaCard(
          borderColor: routing.strictIpMode
              ? VelaColors.secondary.withValues(alpha: 0.45)
              : VelaColors.hairline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: VelaColors.secondary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: VelaColors.secondary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.strictIpShield,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          s.strictIpDesc,
                          style: const TextStyle(
                            fontSize: 12,
                            color: VelaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.fa
                      ? 'قفل IPv4 خروجی (جلوگیری از نشت IPv6)'
                      : 'Lock IPv4 Exit (Prevent IPv6 Rotation)',
                ),
                value: routing.strictIpMode,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(strictIpMode: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.fa
                      ? 'مسدودسازی پورت‌های STUN/WebRTC (ضد نشت IP مرورگر)'
                      : 'Block STUN/WebRTC UDP Ports (3478, 19302)',
                ),
                value: routing.blockWebRtcLeak,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(blockWebRtcLeak: v),
                ),
              ),
              const Divider(height: 20),
              Text(
                s.fa
                    ? 'سرور ثابت اختصاصی برای سایت‌های حساس به IP'
                    : 'Dedicated Pinned Server for IP-Sensitive Domains',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: realProfiles.any((p) => p.id == routing.sensitiveProfileId)
                    ? routing.sensitiveProfileId
                    : null,
                decoration: InputDecoration(
                  hintText: s.fa ? 'استفاده از سرور اصلی فعال' : 'Use active main server',
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      s.fa ? 'استفاده از سرور اصلی فعال (پیش‌فرض)' : 'Use active main server (default)',
                    ),
                  ),
                  ...realProfiles.map(
                    (p) => DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text('${p.name} (${p.protocolLabel})'),
                    ),
                  ),
                ],
                onChanged: (id) => controller.setSensitiveProfile(id),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    s.fa ? 'دامنه‌های حساس:' : 'Sensitive Domains:',
                    style: const TextStyle(fontSize: 12.5, color: VelaColors.textMuted),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _showAddDomainDialog(context, s),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(s.fa ? 'افزودن دامنه' : 'Add Domain'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: routing.sensitiveDomains.map((d) {
                  return InputChip(
                    label: LtrText(d, style: const TextStyle(fontSize: 12)),
                    onDeleted: () {
                      final next = routing.sensitiveDomains
                          .where((item) => item != d)
                          .toList();
                      controller.updateRouting(
                        routing.copyWith(sensitiveDomains: next),
                      );
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.routingMode,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 12),
              VelaSegmentedToggle<RoutingMode>(
                value: routing.mode,
                accentFill: true,
                options: [
                  VelaSegmentOption(value: RoutingMode.rule, label: s.ruleMode),
                  VelaSegmentOption(value: RoutingMode.global, label: s.globalMode),
                  VelaSegmentOption(value: RoutingMode.direct, label: s.directMode),
                ],
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(mode: v),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.bypassLan),
                value: routing.bypassLan,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(bypassLan: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.bypassIran),
                value: routing.bypassIranDomains,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(bypassIranDomains: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.blockAds),
                value: routing.blockAdsDomains,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(blockAdsDomains: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.fa
                      ? 'استفاده از دیتابیس داخلی GeoIP / GeoSite (.srs)'
                      : 'Use Bundled GeoIP / GeoSite Rule-Sets (.srs)',
                ),
                value: routing.useGeoRuleSets,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(useGeoRuleSets: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.killSwitch),
                value: routing.killSwitch,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(killSwitch: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.autoFailover),
                value: routing.autoFailover,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(autoFailover: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.blockQuic),
                value: routing.blockQuic,
                onChanged: (v) => controller.updateRouting(
                  routing.copyWith(blockQuic: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (Platform.isAndroid) ...[
          VelaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      s.splitTunneling,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final chosen = await showAndroidAppPickerDialog(
                          context: context,
                          engine: controller.engine,
                          initialSelected: settings.bypassedPackages,
                          strings: s,
                        );
                        if (chosen != null) {
                          await controller.updateSettings(
                            settings.copyWith(
                              perAppSplitEnabled: chosen.isNotEmpty || settings.perAppSplitEnabled,
                              bypassedPackages: chosen,
                            ),
                            reconnectIfActive: true,
                          );
                        }
                      },
                      icon: const Icon(Icons.apps_rounded, size: 17),
                      label: Text(s.fa ? 'انتخاب اپ‌ها' : 'Choose Apps'),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.fa
                        ? 'فعال‌سازی تفکیک برنامه‌ها'
                        : 'Enable Per-App Split Tunneling',
                  ),
                  value: settings.perAppSplitEnabled,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(perAppSplitEnabled: v),
                    reconnectIfActive: true,
                  ),
                ),
                if (settings.perAppSplitEnabled)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: VelaSegmentedToggle<bool>(
                      value: settings.perAppWhitelistMode,
                      options: [
                        VelaSegmentOption(
                          value: false,
                          label: s.fa ? 'دور زدن VPN (Bypass)' : 'Exclude Selected',
                        ),
                        VelaSegmentOption(
                          value: true,
                          label: s.fa ? 'فقط همین اپ‌ها (Whitelist)' : 'Only Selected',
                        ),
                      ],
                      onChanged: (v) => controller.updateSettings(
                        settings.copyWith(perAppWhitelistMode: v),
                        reconnectIfActive: true,
                      ),
                    ),
                  ),
                if (settings.bypassedPackages.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: settings.bypassedPackages.map((pkg) {
                      return InputChip(
                        label: LtrText(pkg, style: const TextStyle(fontSize: 11.5)),
                        onDeleted: () {
                          final next = settings.bypassedPackages
                              .where((e) => e != pkg)
                              .toList();
                          controller.updateSettings(
                            settings.copyWith(bypassedPackages: next),
                            reconnectIfActive: true,
                          );
                        },
                      );
                    }).toList(),
                  )
                else
                  Text(
                    s.fa
                        ? 'هنوز برنامه‌ای انتخاب نشده است.'
                        : 'No applications selected yet.',
                    style: const TextStyle(fontSize: 12, color: VelaColors.textMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        VelaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    s.customRules,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddRuleDialog(context, s),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(s.addRule),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (routing.customRules.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    s.fa
                        ? 'هنوز قانون سفارشی اضافه نکرده‌اید.'
                        : 'No custom routing rules defined.',
                    style: const TextStyle(color: VelaColors.textMuted),
                  ),
                )
              else
                ...routing.customRules.map((rule) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Switch(
                      value: rule.enabled,
                      onChanged: (v) {
                        final updated = routing.customRules
                            .map((r) => r.id == rule.id ? r.copyWith(enabled: v) : r)
                            .toList();
                        controller.updateRouting(routing.copyWith(customRules: updated));
                      },
                    ),
                    title: Text(rule.name),
                    subtitle: LtrText(
                      '${rule.matchType.name}: ${rule.value} → ${rule.action.name.toUpperCase()}',
                      style: const TextStyle(color: VelaColors.textMuted, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () {
                        final updated = routing.customRules
                            .where((r) => r.id != rule.id)
                            .toList();
                        controller.updateRouting(routing.copyWith(customRules: updated));
                      },
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showAddDomainDialog(BuildContext context, VelaStrings s) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.fa ? 'افزودن دامنه حساس' : 'Add Sensitive Domain'),
        content: TextField(
          controller: ctrl,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'Domain suffix (e.g. paypal.com)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.fa ? 'لغو' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final d = ctrl.text.trim().toLowerCase();
              if (d.isEmpty) return;
              final next = {...controller.routing.sensitiveDomains, d}.toList();
              controller.updateRouting(
                controller.routing.copyWith(sensitiveDomains: next),
              );
              Navigator.pop(ctx);
            },
            child: Text(s.fa ? 'افزودن' : 'Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddRuleDialog(BuildContext context, VelaStrings s) async {
    final nameCtrl = TextEditingController();
    final valCtrl = TextEditingController();
    var matchType = RuleMatchType.domainSuffix;
    var action = RuleAction.direct;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.addRule),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.fa ? 'عنوان قانون' : 'Rule Name',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<RuleMatchType>(
                  initialValue: matchType,
                  decoration: InputDecoration(
                    labelText: s.fa ? 'نوع تطبیق' : 'Match Type',
                  ),
                  items: const [
                    DropdownMenuItem(value: RuleMatchType.domainSuffix, child: Text('Domain Suffix')),
                    DropdownMenuItem(value: RuleMatchType.domainKeyword, child: Text('Domain Keyword')),
                    DropdownMenuItem(value: RuleMatchType.domainExact, child: Text('Exact Domain')),
                    DropdownMenuItem(value: RuleMatchType.ipCidr, child: Text('IP CIDR')),
                    DropdownMenuItem(value: RuleMatchType.processName, child: Text('Process Name')),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => matchType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: valCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: s.fa ? 'مقدار (جداشده با کاما)' : 'Value (comma separated)',
                    hintText: matchType == RuleMatchType.processName
                        ? 'chrome.exe, Telegram.exe'
                        : 'example.com, internal.local',
                  ),
                ),
                if (Platform.isWindows && matchType == RuleMatchType.processName) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () async {
                        final picked = await showProcessPickerDialog(
                          context: ctx,
                          engine: controller.engine,
                          strings: s,
                        );
                        if (picked != null && picked.isNotEmpty) {
                          final current = valCtrl.text.trim();
                          valCtrl.text =
                              current.isEmpty ? picked : '$current, $picked';
                        }
                      },
                      icon: const Icon(Icons.memory_rounded, size: 16),
                      label: Text(
                        s.fa ? 'انتخاب از برنامه‌های در حال اجرا' : 'Pick Running App',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<RuleAction>(
                  initialValue: action,
                  decoration: InputDecoration(
                    labelText: s.fa ? 'عملیات' : 'Action',
                  ),
                  items: const [
                    DropdownMenuItem(value: RuleAction.proxy, child: Text('Proxy')),
                    DropdownMenuItem(value: RuleAction.direct, child: Text('Direct')),
                    DropdownMenuItem(value: RuleAction.block, child: Text('Block')),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => action = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.fa ? 'لغو' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = valCtrl.text.trim();
                if (val.isEmpty) return;
                final newRule = RoutingRule(
                  id: const Uuid().v4(),
                  name: nameCtrl.text.trim().isEmpty ? val : nameCtrl.text.trim(),
                  matchType: matchType,
                  value: val,
                  action: action,
                );
                controller.updateRouting(
                  controller.routing.copyWith(
                    customRules: [...controller.routing.customRules, newRule],
                  ),
                );
                Navigator.pop(ctx);
              },
              child: Text(s.fa ? 'ذخیره' : 'Add'),
            ),
          ],
        ),
      ),
    );
  }
}
