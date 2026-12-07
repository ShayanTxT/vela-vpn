import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/singbox_config_builder.dart';
import '../../core/models/vpn_models.dart';
import '../../core/parser/uri_parser.dart';
import '../../core/state/vela_controller.dart';
import '../../core/utils/formatters.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/vela_widgets.dart';
import 'profile_editor_dialog.dart';

class ProfilesView extends StatefulWidget {
  final VelaController controller;
  const ProfilesView({super.key, required this.controller});

  @override
  State<ProfilesView> createState() => _ProfilesViewState();
}

class _ProfilesViewState extends State<ProfilesView> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = VelaStrings(c.isPersian);
    final activeGroup = c.activeGroupFilter;

    final filtered = c.profilesForGroup(activeGroup).where((p) {
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        return p.name.toLowerCase().contains(q) ||
            p.server.toLowerCase().contains(q) ||
            p.protocolLabel.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final manualCount = c.profilesForGroup(VelaController.manualGroupId).length;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Action Bar
        VelaCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () => _importFromClipboard(context, c, s),
                    icon: const Icon(Icons.content_paste_go_rounded, size: 17),
                    label: Text(s.importClipboard),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddSubscriptionDialog(context, c, s),
                    icon: const Icon(Icons.rss_feed_rounded, size: 17),
                    label: Text(s.addSubscription),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showAddManualDialog(context, c, s),
                    icon: const Icon(Icons.add_link_rounded, size: 17),
                    label: Text(s.addManual),
                  ),
                  if (Platform.isAndroid)
                    OutlinedButton.icon(
                      onPressed: () => _scanQrCode(context, c, s),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                      label: Text(s.scanQr),
                    ),
                  OutlinedButton.icon(
                    onPressed: c.isPinging
                        ? null
                        : () => c.pingAllProfiles(groupId: activeGroup),
                    icon: c.isPinging
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_ping_rounded, size: 17),
                    label: Text(
                      c.isPinging
                          ? '${c.pingTested}/${c.pingTotal}'
                          : s.pingAll,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.isPinging
                        ? null
                        : () => c.selectFastestProfile(groupId: activeGroup),
                    icon: const Icon(Icons.flash_on_rounded, size: 17),
                    label: Text(s.selectFastest),
                  ),
                ],
              ),
              if (c.isPinging) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: c.pingTotal > 0 ? c.pingTested / c.pingTotal : null,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: VelaColors.surfaceElevated,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Isolated Subscriptions Carousel
        if (c.subscriptions.isNotEmpty) ...[
          Row(
            children: [
              Text(
                s.subscriptions,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: c.isRefreshingSubs ? null : c.refreshAllSubscriptions,
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: Text(s.refreshAll),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: c.subscriptions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (ctx, i) {
                final sub = c.subscriptions[i];
                final selected = activeGroup == sub.id;
                final count = c.profilesForGroup(sub.id).length;
                return _SubscriptionCard(
                  sub: sub,
                  serverCount: count,
                  selected: selected,
                  isPersian: c.isPersian,
                  onTap: () => c.setGroupFilter(selected ? null : sub.id),
                  onRename: () => _showRenameSubDialog(context, c, s, sub),
                  onSetAutoUpdate: (hours) =>
                      c.updateSubscriptionInterval(sub.id, hours),
                  onRefresh: () async {
                    try {
                      await c.refreshSubscription(sub.id);
                    } catch (e) {
                      if (ctx.mounted) _toast(ctx, e.toString());
                    }
                  },
                  onDelete: () => c.deleteSubscription(sub.id),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Group Filter Chips + Search
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text('${s.allGroups} (${c.profiles.length})'),
              selected: activeGroup == null,
              onSelected: (_) => c.setGroupFilter(null),
            ),
            if (manualCount > 0)
              ChoiceChip(
                label: Text('${s.manualGroup} ($manualCount)'),
                selected: activeGroup == VelaController.manualGroupId,
                onSelected: (_) => c.setGroupFilter(VelaController.manualGroupId),
              ),
            for (final sub in c.subscriptions)
              ChoiceChip(
                label: Text('${sub.name} (${c.profilesForGroup(sub.id).length})'),
                selected: activeGroup == sub.id,
                onSelected: (_) => c.setGroupFilter(sub.id),
              ),
          ],
        ),
        const SizedBox(height: 12),

        Row(
          children: [
            Text(
              '${s.servers} (${filtered.length})',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const Spacer(),
            SizedBox(
              width: 240,
              child: TextField(
                decoration: InputDecoration(
                  hintText: s.fa ? 'جستجوی سرور یا پروتکل...' : 'Search servers...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (filtered.isEmpty)
          VelaCard(
            padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 24),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: VelaColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.dns_outlined,
                    size: 28,
                    color: VelaColors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  s.fa ? 'هنوز سروری وجود ندارد' : 'No server profiles yet',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  s.addServerHint,
                  style: const TextStyle(color: VelaColors.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          )
        else
          ...filtered.map((p) {
            final isSelected = p.id == c.selectedProfile?.id;
            final isPinned = p.id == c.routing.sensitiveProfileId;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ProfileTile(
                profile: p,
                isSelected: isSelected,
                isPinnedSensitive: isPinned,
                strings: s,
                onTap: p.isInfoNode ? () {} : () => c.selectProfile(p.id),
                onEdit: () async {
                  final edited = await showProfileEditorDialog(
                    context: context,
                    profile: p,
                    allProfiles: c.profiles,
                    strings: s,
                  );
                  if (edited != null) {
                    await c.addManualProfile(edited);
                  }
                },
                onPinSensitive: () => c.setSensitiveProfile(isPinned ? null : p.id),
                onCopyUri: () {
                  final uri = exportProfileUri(p);
                  Clipboard.setData(ClipboardData(text: uri));
                  _toast(context, s.fa ? 'لینک سرور کپی شد.' : 'Profile URI copied.');
                },
                onShowQr: () => _showQrDialog(context, p),
                onInspectJson: () => _showConfigPreview(context, c, p),
                onDelete: () => c.deleteProfile(p.id),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showRenameSubDialog(
    BuildContext context,
    VelaController c,
    VelaStrings s,
    SubscriptionGroup sub,
  ) async {
    final ctrl = TextEditingController(text: sub.name);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.fa ? 'تغییر نام سابسکریپشن' : 'Rename Subscription'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: s.fa ? 'نام جدید' : 'New name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.fa ? 'لغو' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await c.renameSubscription(sub.id, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.fa ? 'ذخیره' : 'Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _importFromClipboard(
    BuildContext context,
    VelaController c,
    VelaStrings s,
  ) async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (context.mounted) {
        _toast(context, s.fa ? 'کلیپ‌بورد خالی است.' : 'Clipboard is empty.');
      }
      return;
    }
    try {
      final count = await c.importFromText(text);
      if (context.mounted) {
        _toast(
          context,
          s.fa ? '$count پروفایل اضافه شد.' : 'Imported $count profile(s).',
        );
      }
    } catch (e) {
      if (context.mounted) _toast(context, e.toString());
    }
  }

  Future<void> _scanQrCode(
    BuildContext context,
    VelaController c,
    VelaStrings s,
  ) async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _QrScanPage(title: s.scanQr)),
    );
    if (scanned == null || scanned.trim().isEmpty) return;
    try {
      final count = await c.importFromText(scanned);
      if (context.mounted) {
        _toast(
          context,
          s.fa ? '$count پروفایل اسکن شد.' : 'Imported $count profile(s).',
        );
      }
    } catch (e) {
      if (context.mounted) _toast(context, e.toString());
    }
  }

  Future<void> _showAddSubscriptionDialog(
    BuildContext context,
    VelaController c,
    VelaStrings s,
  ) async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.addSubscription),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: s.fa ? 'نام اشتراک (مثلاً اختصاصی / شخصی)' : 'Name (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'Subscription URL (https://...)',
                ),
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
            onPressed: () async {
              final url = urlCtrl.text.trim();
              if (url.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await c.addSubscription(name: nameCtrl.text, url: url);
                if (context.mounted) {
                  _toast(
                    context,
                    s.fa ? 'سابسکریپشن اضافه و بروزرسانی شد.' : 'Subscription added.',
                  );
                }
              } catch (e) {
                if (context.mounted) _toast(context, e.toString());
              }
            },
            child: Text(s.fa ? 'افزودن' : 'Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddManualDialog(
    BuildContext context,
    VelaController c,
    VelaStrings s,
  ) async {
    final textCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final hostCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '443');
    final secretCtrl = TextEditingController();
    var selectedProto = VpnProtocol.vless;
    var tabIndex = 0;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.addManual),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                VelaSegmentedToggle<int>(
                  value: tabIndex,
                  options: [
                    VelaSegmentOption(
                      value: 0,
                      label: s.fa ? 'چسباندن لینک / متن' : 'Paste URI / Bundle',
                    ),
                    VelaSegmentOption(
                      value: 1,
                      label: s.fa ? 'فرم دستی' : 'Manual Form',
                    ),
                  ],
                  onChanged: (v) => setLocal(() => tabIndex = v),
                ),
                const SizedBox(height: 14),
                if (tabIndex == 0)
                  TextField(
                    controller: textCtrl,
                    minLines: 4,
                    maxLines: 8,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText:
                          'vless://... / vmess://... / hy2://... / wg://... / [Interface]...',
                    ),
                  )
                else ...[
                  DropdownButtonFormField<VpnProtocol>(
                    initialValue: selectedProto,
                    decoration: InputDecoration(
                      labelText: s.fa ? 'پروتکل' : 'Protocol',
                    ),
                    items: const [
                      DropdownMenuItem(value: VpnProtocol.vless, child: Text('VLESS')),
                      DropdownMenuItem(value: VpnProtocol.trojan, child: Text('Trojan')),
                      DropdownMenuItem(value: VpnProtocol.shadowsocks, child: Text('Shadowsocks')),
                      DropdownMenuItem(value: VpnProtocol.hysteria2, child: Text('Hysteria2')),
                      DropdownMenuItem(value: VpnProtocol.socks, child: Text('SOCKS5')),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => selectedProto = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: s.fa ? 'نام سرور' : 'Profile Name',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: hostCtrl,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(labelText: 'Server Host / IP'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: portCtrl,
                          textDirection: TextDirection.ltr,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Port'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: secretCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: selectedProto == VpnProtocol.vless
                          ? 'UUID'
                          : 'Password / Secret',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.fa ? 'لغو' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (tabIndex == 0) {
                    final n = await c.importFromText(textCtrl.text);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      _toast(context, s.fa ? '$n مورد اضافه شد.' : 'Added $n profile(s).');
                    }
                  } else {
                    final host = hostCtrl.text.trim();
                    final port = int.tryParse(portCtrl.text.trim()) ?? 443;
                    if (host.isEmpty) return;
                    final profile = VpnProfile(
                      id: const Uuid().v4(),
                      name: nameCtrl.text.trim().isEmpty
                          ? '$host:$port'
                          : nameCtrl.text.trim(),
                      protocol: selectedProto,
                      server: host,
                      port: port,
                      uuid: selectedProto == VpnProtocol.vless ? secretCtrl.text.trim() : null,
                      password: selectedProto != VpnProtocol.vless ? secretCtrl.text.trim() : null,
                      method: selectedProto == VpnProtocol.shadowsocks ? 'aes-256-gcm' : null,
                      tlsSecurity: selectedProto == VpnProtocol.socks ||
                              selectedProto == VpnProtocol.shadowsocks
                          ? SecurityType.none
                          : SecurityType.tls,
                      sni: host,
                      rawUri: '',
                      createdAt: DateTime.now(),
                    );
                    await c.addManualProfile(profile);
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                } catch (e) {
                  if (context.mounted) _toast(context, e.toString());
                }
              },
              child: Text(s.fa ? 'ذخیره' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showQrDialog(BuildContext context, VpnProfile p) {
    final uri = exportProfileUri(p);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(data: uri, size: 220),
            ),
            const SizedBox(height: 12),
            SelectableText(
              uri,
              maxLines: 3,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11.5, color: VelaColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: uri));
              Navigator.pop(ctx);
            },
            child: const Text('Copy URI'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showConfigPreview(
    BuildContext context,
    VelaController c,
    VpnProfile p,
  ) {
    final jsonStr = SingBoxConfigBuilder.buildJsonString(
      profile: p,
      sensitiveProfile: c.sensitiveProfile,
      detourProfile: c.resolveDetourProfile(p),
      failoverProfiles: c.failoverCandidatesFor(p),
      settings: c.settings,
      routing: c.routing,
      mode: c.settings.connectionMode,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('sing-box Config • ${p.name}'),
        content: SizedBox(
          width: 620,
          height: 440,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SingleChildScrollView(
              child: SelectableText(
                jsonStr,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: jsonStr));
              Navigator.pop(ctx);
            },
            child: const Text('Copy JSON'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SubscriptionCard extends StatelessWidget {
  final SubscriptionGroup sub;
  final int serverCount;
  final bool selected;
  final bool isPersian;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final ValueChanged<int> onSetAutoUpdate;
  final VoidCallback onRefresh;
  final VoidCallback onDelete;

  const _SubscriptionCard({
    required this.sub,
    required this.serverCount,
    required this.selected,
    required this.isPersian,
    required this.onTap,
    required this.onRename,
    required this.onSetAutoUpdate,
    required this.onRefresh,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final hasQuota = (sub.totalBytes ?? 0) > 0;
    final ratio = hasQuota
        ? (sub.usedBytes / sub.totalBytes!).clamp(0.0, 1.0)
        : 0.0;

    return SizedBox(
      width: 295,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: VelaCard(
          padding: const EdgeInsets.all(14),
          radius: 18,
          borderColor: selected ? VelaColors.primary : VelaColors.hairline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${sub.name} ($serverCount)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  PopupMenuButton<int>(
                    tooltip: isPersian ? 'بروزرسانی خودکار' : 'Auto-Update Interval',
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    onSelected: onSetAutoUpdate,
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 0,
                        child: Text(
                          '${sub.autoUpdateHours == 0 ? '✓ ' : ''}${isPersian ? 'غیرفعال' : 'Off'}',
                        ),
                      ),
                      for (final h in const [6, 12, 24, 72])
                        PopupMenuItem(
                          value: h,
                          child: Text(
                            '${sub.autoUpdateHours == h ? '✓ ' : ''}${isPersian ? 'هر $h ساعت' : 'Every ${h}h'}',
                          ),
                        ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    onPressed: onRename,
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    onPressed: onRefresh,
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    onPressed: onDelete,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const Spacer(),
              if (hasQuota) ...[
                LinearProgressIndicator(
                  value: ratio,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                  backgroundColor: VelaColors.surfaceElevated,
                ),
                const SizedBox(height: 6),
                LtrText(
                  '${formatBytes(sub.usedBytes)} / ${formatBytes(sub.totalBytes!)}',
                  style: const TextStyle(fontSize: 11.5, color: VelaColors.textMuted),
                ),
              ] else
                Text(
                  sub.lastError ??
                      (sub.lastUpdatedAt != null
                          ? '${isPersian ? 'بروزرسانی:' : 'Updated:'} ${sub.lastUpdatedAt!.hour.toString().padLeft(2, '0')}:${sub.lastUpdatedAt!.minute.toString().padLeft(2, '0')}'
                          : sub.url),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: sub.lastError != null
                        ? VelaColors.danger
                        : VelaColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final VpnProfile profile;
  final bool isSelected;
  final bool isPinnedSensitive;
  final VelaStrings strings;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onPinSensitive;
  final VoidCallback onCopyUri;
  final VoidCallback onShowQr;
  final VoidCallback onInspectJson;
  final VoidCallback onDelete;

  const _ProfileTile({
    required this.profile,
    required this.isSelected,
    required this.isPinnedSensitive,
    required this.strings,
    required this.onTap,
    required this.onEdit,
    required this.onPinSensitive,
    required this.onCopyUri,
    required this.onShowQr,
    required this.onInspectJson,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isInfo = profile.isInfoNode;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: VelaCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        radius: 16,
        color: isInfo
            ? const Color(0xFF0A0E16)
            : (isSelected
                ? VelaColors.primary.withValues(alpha: 0.08)
                : VelaColors.surface),
        borderColor: isSelected
            ? VelaColors.primary.withValues(alpha: 0.55)
            : VelaColors.hairline,
        child: Row(
          children: [
            Icon(
              isInfo
                  ? Icons.info_outline_rounded
                  : (isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded),
              size: 20,
              color: isInfo
                  ? VelaColors.textMuted
                  : (isSelected ? VelaColors.primary : VelaColors.textMuted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          profile.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: isInfo ? VelaColors.textMuted : VelaColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ProtocolBadge(
                        label: isInfo ? strings.infoBannerTag : profile.protocolLabel,
                        color: isInfo ? VelaColors.textMuted : VelaColors.secondary,
                      ),
                      if (isPinnedSensitive) ...[
                        const SizedBox(width: 6),
                        ProtocolBadge(
                          label: '📌 ${strings.pinnedSensitive}',
                          color: VelaColors.warning,
                        ),
                      ],
                      if (profile.tlsFragment) ...[
                        const SizedBox(width: 6),
                        const ProtocolBadge(
                          label: 'Fragment',
                          color: VelaColors.primary,
                        ),
                      ],
                      if (profile.muxEnabled) ...[
                        const SizedBox(width: 6),
                        const ProtocolBadge(
                          label: 'Mux',
                          color: VelaColors.primary,
                        ),
                      ],
                      if (profile.detourProfileId != null) ...[
                        const SizedBox(width: 6),
                        const ProtocolBadge(
                          label: 'Chain',
                          color: VelaColors.warning,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  LtrText(
                    '${profile.server}:${profile.port}'
                    '${profile.tlsSecurity == SecurityType.reality ? ' • Reality' : (profile.tlsSecurity == SecurityType.tls ? ' • TLS' : '')}',
                    style: const TextStyle(color: VelaColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (!isInfo && profile.latencyMs != null) ...[
              LatencyBadge(latencyMs: profile.latencyMs!),
              const SizedBox(width: 6),
            ],
            PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'edit':
                    onEdit();
                  case 'pin':
                    onPinSensitive();
                  case 'copy':
                    onCopyUri();
                  case 'qr':
                    onShowQr();
                  case 'json':
                    onInspectJson();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (_) => [
                if (!isInfo) ...[
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(strings.editProfile),
                  ),
                  PopupMenuItem(
                    value: 'pin',
                    child: Text(
                      isPinnedSensitive
                          ? (strings.fa ? 'لغو پین سایت‌های حساس' : 'Unpin Sensitive Sites')
                          : (strings.fa ? 'پین برای سایت‌های حساس 📌' : 'Pin for Sensitive Sites 📌'),
                    ),
                  ),
                ],
                const PopupMenuItem(value: 'copy', child: Text('Copy URI')),
                const PopupMenuItem(value: 'qr', child: Text('Share QR')),
                const PopupMenuItem(value: 'json', child: Text('Inspect sing-box JSON')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QrScanPage extends StatefulWidget {
  final String title;
  const _QrScanPage({required this.title});

  @override
  State<_QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<_QrScanPage> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: MobileScanner(
        onDetect: (capture) {
          if (_handled) return;
          for (final code in capture.barcodes) {
            final val = code.rawValue;
            if (val != null && val.trim().isNotEmpty) {
              _handled = true;
              Navigator.of(context).pop(val);
              break;
            }
          }
        },
      ),
    );
  }
}
