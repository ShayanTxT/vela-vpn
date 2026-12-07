import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../../core/utils/formatters.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/connect_ring_button.dart';
import '../../ui/widgets/speed_sparkline.dart';
import '../../ui/widgets/vela_widgets.dart';

class HomeView extends StatelessWidget {
  final VelaController controller;
  final VoidCallback onNavigateToProfiles;
  final VoidCallback onNavigateToRouting;

  const HomeView({
    super.key,
    required this.controller,
    required this.onNavigateToProfiles,
    required this.onNavigateToRouting,
  });

  @override
  Widget build(BuildContext context) {
    final s = VelaStrings(controller.isPersian);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 700;
        if (isDesktop) {
          return _buildDesktopCockpit(context, s);
        }
        return _buildMobileLayout(context, s);
      },
    );
  }

  Widget _buildDesktopCockpit(BuildContext context, VelaStrings s) {
    final telemetry = controller.telemetry;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Primary column: Hero Connect Orb + Exit IP Shield + Live Speed Sparkline
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _HeroStageCard(
                    controller: controller,
                    strings: s,
                    onConnectPressed: () => controller.toggleConnection(
                      onElevationPrompt: () => _askElevationDialog(context, s),
                    ),
                    onQuickClipboardImport: () => _quickPaste(context, s),
                    onOpenProfiles: onNavigateToProfiles,
                    onOpenRouting: onNavigateToRouting,
                  ),
                ),
                if (controller.exitIpChangedAlert) ...[
                  const SizedBox(height: 10),
                  _ErrorBanner(
                    message: s.fa
                        ? 'هشدار سپر IP: آی‌پی خروجی تغییر کرد (${controller.exitIp?.ip ?? ''}). قبل از باز کردن سایت‌های حساس بررسی کنید.'
                        : 'Strict IP Alert: Exit IP rotated to ${controller.exitIp?.ip ?? ''}. Verify before opening sensitive sites.',
                    onDismiss: controller.dismissIpChangeAlert,
                  ),
                ],
                if (controller.bannerMessage != null ||
                    (telemetry.lastError?.isNotEmpty == true)) ...[
                  const SizedBox(height: 10),
                  _ErrorBanner(
                    message: controller.bannerMessage ?? telemetry.lastError!,
                    onDismiss: controller.clearBanner,
                  ),
                ],
                const SizedBox(height: 12),
                _TelemetryCard(controller: controller, strings: s),
              ],
            ),
          ),
          const SizedBox(width: 16),

          // Secondary column: Mode Controls + Subscription-Isolated Server Switcher
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ModeControlsCard(controller: controller, strings: s),
                const SizedBox(height: 12),
                Expanded(
                  child: _QuickServerPanel(
                    controller: controller,
                    strings: s,
                    onOpenProfiles: onNavigateToProfiles,
                    onQuickPaste: () => _quickPaste(context, s),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context, VelaStrings s) {
    final telemetry = controller.telemetry;
    final profile = controller.selectedProfile;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MobileProfileSelector(
            controller: controller,
            profile: profile,
            strings: s,
            onOpenProfiles: onNavigateToProfiles,
          ),
          const SizedBox(height: 12),
          _ModeControlsCard(controller: controller, strings: s),
          const SizedBox(height: 12),
          _HeroStageCard(
            controller: controller,
            strings: s,
            compact: true,
            onConnectPressed: () => controller.toggleConnection(
              onElevationPrompt: () => _askElevationDialog(context, s),
            ),
            onQuickClipboardImport: () => _quickPaste(context, s),
            onOpenProfiles: onNavigateToProfiles,
            onOpenRouting: onNavigateToRouting,
          ),
          if (controller.exitIpChangedAlert) ...[
            const SizedBox(height: 12),
            _ErrorBanner(
              message: s.fa
                  ? 'هشدار سپر IP: آی‌پی خروجی تغییر کرد (${controller.exitIp?.ip ?? ''}).'
                  : 'Strict IP Alert: Exit IP rotated to ${controller.exitIp?.ip ?? ''}.',
              onDismiss: controller.dismissIpChangeAlert,
            ),
          ],
          if (controller.bannerMessage != null ||
              (telemetry.lastError?.isNotEmpty == true)) ...[
            const SizedBox(height: 12),
            _ErrorBanner(
              message: controller.bannerMessage ?? telemetry.lastError!,
              onDismiss: controller.clearBanner,
            ),
          ],
          const SizedBox(height: 12),
          _TelemetryCard(controller: controller, strings: s),
        ],
      ),
    );
  }

  Future<void> _quickPaste(BuildContext context, VelaStrings s) async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.fa ? 'کلیپ‌بورد خالی است.' : 'Clipboard is empty.')),
        );
      }
      return;
    }
    try {
      final count = await controller.importFromText(text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.fa
                  ? '$count سرور با موفقیت اضافه شد.'
                  : 'Imported $count profile(s).',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<bool> _askElevationDialog(BuildContext context, VelaStrings s) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.adminElevation),
        content: Text(
          s.fa
              ? 'حالت TUN تمام ترافیک سیستم را از تونل عبور می‌دهد و در ویندوز نیازمند اجرای هسته با دسترسی Administrator (پنجره UAC) است. آیا مایل به ارتقای دسترسی هستید؟'
              : 'TUN mode routes all system traffic and requires Administrator privileges (UAC) on Windows. Elevate the core controller now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.fa ? 'انصراف' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.elevateNow),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

class _HeroStageCard extends StatelessWidget {
  final VelaController controller;
  final VelaStrings strings;
  final bool compact;
  final VoidCallback onConnectPressed;
  final VoidCallback onQuickClipboardImport;
  final VoidCallback onOpenProfiles;
  final VoidCallback onOpenRouting;

  const _HeroStageCard({
    required this.controller,
    required this.strings,
    this.compact = false,
    required this.onConnectPressed,
    required this.onQuickClipboardImport,
    required this.onOpenProfiles,
    required this.onOpenRouting,
  });

  @override
  Widget build(BuildContext context) {
    final telemetry = controller.telemetry;
    final profile = controller.selectedProfile;
    final strictOn = controller.routing.strictIpMode;
    final pinned = controller.sensitiveProfile;
    final exitIp = controller.exitIp;

    final statusLabel = switch (telemetry.status) {
      ConnectionStateStatus.connected => strings.connected,
      ConnectionStateStatus.connecting => strings.connecting,
      ConnectionStateStatus.error => strings.error,
      ConnectionStateStatus.disconnected => strings.disconnected,
    };

    final statusColor = switch (telemetry.status) {
      ConnectionStateStatus.connected => VelaColors.primary,
      ConnectionStateStatus.connecting => VelaColors.warning,
      ConnectionStateStatus.error => VelaColors.danger,
      ConnectionStateStatus.disconnected => VelaColors.textMuted,
    };

    final buttonLabel = switch (telemetry.status) {
      ConnectionStateStatus.connected => strings.fa ? 'قطع اتصال' : 'Disconnect',
      ConnectionStateStatus.connecting => strings.fa ? 'در حال اتصال' : 'Connecting',
      ConnectionStateStatus.error => strings.fa ? 'تلاش مجدد' : 'Retry',
      ConnectionStateStatus.disconnected => strings.fa ? 'اتصال' : 'Connect',
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: compact ? 18 : 16,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: telemetry.status == ConnectionStateStatus.connected
              ? VelaColors.primary.withValues(alpha: 0.30)
              : VelaColors.hairline,
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            statusColor.withValues(alpha: 0.09),
            VelaColors.surface,
          ],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top row: status + Strict IP Shield toggle + real delay test
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: statusColor.withValues(alpha: 0.32)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (telemetry.status == ConnectionStateStatus.connected) ...[
                      const SizedBox(width: 10),
                      LtrText(
                        formatDuration(telemetry.uptimeSeconds),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: VelaColors.textSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // 1-Click Strict IP Shield toggle for sensitive sites
                    Material(
                      color: strictOn
                          ? VelaColors.secondary.withValues(alpha: 0.16)
                          : VelaColors.surfaceElevated,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: strictOn
                              ? VelaColors.secondary.withValues(alpha: 0.45)
                              : VelaColors.hairline,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: controller.toggleStrictIpMode,
                        onLongPress: onOpenRouting,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                strictOn
                                    ? Icons.verified_user_rounded
                                    : Icons.shield_outlined,
                                size: 14,
                                color: strictOn
                                    ? VelaColors.secondary
                                    : VelaColors.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                strings.strictIpShield,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: strictOn
                                      ? VelaColors.secondary
                                      : VelaColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (telemetry.status == ConnectionStateStatus.connected)
                      Material(
                        color: VelaColors.surfaceElevated,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: const BorderSide(color: VelaColors.hairline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: controller.testActiveDelay,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.speed_rounded,
                                  size: 14,
                                  color: VelaColors.primary,
                                ),
                                const SizedBox(width: 5),
                                LtrText(
                                  controller.activeRealDelayMs != null
                                      ? (controller.activeRealDelayMs! > 0
                                          ? '${controller.activeRealDelayMs} ms'
                                          : 'Timeout')
                                      : strings.realDelay,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          SizedBox(height: compact ? 14 : 4),

          // Center Plasma Orb
          ConnectRingButton(
            status: telemetry.status,
            isBusy: controller.isBusy,
            label: buttonLabel,
            onPressed: onConnectPressed,
          ),

          SizedBox(height: compact ? 14 : 4),

          // Bottom strip: Exit IP Check Pill + Active Server + Pinned Sensitive Server
          Column(
            children: [
              // Exit IP verification pill
              Material(
                color: const Color(0xFF0A0F18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: exitIp != null && exitIp.viaProxy
                        ? VelaColors.primary.withValues(alpha: 0.30)
                        : VelaColors.hairline,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: controller.isCheckingIp ? null : controller.refreshExitIp,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (controller.isCheckingIp)
                          const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            exitIp != null
                                ? Icons.public_rounded
                                : Icons.radar_rounded,
                            size: 15,
                            color: exitIp != null && exitIp.viaProxy
                                ? VelaColors.primary
                                : VelaColors.textMuted,
                          ),
                        const SizedBox(width: 8),
                        if (exitIp != null)
                          Flexible(
                            child: LtrText(
                              '${exitIp.ip}${exitIp.countryCode.isNotEmpty ? ' • ${exitIp.countryCode}' : ''}${exitIp.isp.isNotEmpty ? ' • ${exitIp.isp}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: VelaColors.textSecondary,
                              ),
                            ),
                          )
                        else
                          Text(
                            strings.checkExitIp,
                            style: const TextStyle(
                              fontSize: 12,
                              color: VelaColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (profile == null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: onQuickClipboardImport,
                      icon: const Icon(Icons.content_paste_go_rounded, size: 16),
                      label: Text(strings.importClipboard),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenProfiles,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(strings.navProfiles),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ProtocolBadge(label: profile.protocolLabel),
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: VelaColors.textSecondary,
                      ),
                    ),
                    if (pinned != null && pinned.id != profile.id)
                      GestureDetector(
                        onTap: onOpenRouting,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: VelaColors.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '📌 ${pinned.name}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: VelaColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    if (controller.routing.killSwitch)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VelaColors.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Kill Switch',
                          style: const TextStyle(
                            fontSize: 11,
                            color: VelaColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (controller.routing.autoFailover)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VelaColors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Failover',
                          style: TextStyle(
                            fontSize: 11,
                            color: VelaColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeControlsCard extends StatelessWidget {
  final VelaController controller;
  final VelaStrings strings;

  const _ModeControlsCard({
    required this.controller,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    final routing = controller.routing;

    return VelaCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (Platform.isWindows) ...[
            Text(
              strings.connectionMode,
              style: const TextStyle(
                color: VelaColors.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 7),
            VelaSegmentedToggle<ConnectionMode>(
              value: settings.connectionMode,
              accentFill: true,
              options: [
                VelaSegmentOption(
                  value: ConnectionMode.systemProxy,
                  label: strings.systemProxy,
                  icon: Icons.public_rounded,
                ),
                VelaSegmentOption(
                  value: ConnectionMode.tun,
                  label: strings.tunMode,
                  icon: Icons.shield_outlined,
                ),
                VelaSegmentOption(
                  value: ConnectionMode.manual,
                  label: strings.manualMode,
                  icon: Icons.lan_outlined,
                ),
              ],
              onChanged: (mode) => controller.updateSettings(
                settings.copyWith(connectionMode: mode),
                reconnectIfActive: true,
              ),
            ),
            const SizedBox(height: 11),
          ],
          Text(
            strings.routingMode,
            style: const TextStyle(
              color: VelaColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          VelaSegmentedToggle<RoutingMode>(
            value: routing.mode,
            options: [
              VelaSegmentOption(
                value: RoutingMode.rule,
                label: strings.ruleMode,
                icon: Icons.alt_route_rounded,
              ),
              VelaSegmentOption(
                value: RoutingMode.global,
                label: strings.globalMode,
                icon: Icons.language_rounded,
              ),
              VelaSegmentOption(
                value: RoutingMode.direct,
                label: strings.directMode,
                icon: Icons.bolt_rounded,
              ),
            ],
            onChanged: (mode) => controller.updateRouting(
              routing.copyWith(mode: mode),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickServerPanel extends StatelessWidget {
  final VelaController controller;
  final VelaStrings strings;
  final VoidCallback onOpenProfiles;
  final VoidCallback onQuickPaste;

  const _QuickServerPanel({
    required this.controller,
    required this.strings,
    required this.onOpenProfiles,
    required this.onQuickPaste,
  });

  @override
  Widget build(BuildContext context) {
    final activeGroup = controller.activeGroupFilter;
    final visibleProfiles = controller.profilesForGroup(activeGroup);
    final selectedProfile = controller.selectedProfile;
    final manualCount = controller.profilesForGroup(VelaController.manualGroupId).length;
    final subs = controller.subscriptions;

    return VelaCard(
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Real Ping + Fastest + Manage
          Row(
            children: [
              Expanded(
                child: Text(
                  controller.isPinging
                      ? '${strings.testing} ${controller.pingTested}/${controller.pingTotal}'
                      : '${strings.servers} (${visibleProfiles.length})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              if (visibleProfiles.isNotEmpty) ...[
                IconButton(
                  tooltip: strings.pingAll,
                  onPressed: controller.isPinging
                      ? null
                      : () => controller.pingAllProfiles(groupId: activeGroup),
                  icon: controller.isPinging
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.network_ping_rounded, size: 18, color: VelaColors.primary),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: strings.selectFastest,
                  onPressed: controller.isPinging
                      ? null
                      : () => controller.selectFastestProfile(groupId: activeGroup),
                  icon: const Icon(Icons.flash_on_rounded, size: 18, color: VelaColors.secondary),
                  visualDensity: VisualDensity.compact,
                ),
              ],
              TextButton(
                onPressed: onOpenProfiles,
                child: Text(strings.fa ? 'مدیریت' : 'Manage'),
              ),
            ],
          ),

          // Live ping progress line
          if (controller.isPinging) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: controller.pingTotal > 0
                  ? controller.pingTested / controller.pingTotal
                  : null,
              minHeight: 3,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: VelaColors.surfaceElevated,
            ),
          ],

          // Subscription Group Isolation Tabs
          if (subs.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _GroupTabChip(
                    label: '${strings.allGroups} (${controller.profiles.length})',
                    selected: activeGroup == null,
                    onTap: () => controller.setGroupFilter(null),
                  ),
                  if (manualCount > 0) ...[
                    const SizedBox(width: 6),
                    _GroupTabChip(
                      label: '${strings.manualGroup} ($manualCount)',
                      selected: activeGroup == VelaController.manualGroupId,
                      onTap: () => controller.setGroupFilter(VelaController.manualGroupId),
                    ),
                  ],
                  for (final sub in subs) ...[
                    const SizedBox(width: 6),
                    _GroupTabChip(
                      label: '${sub.name} (${controller.profilesForGroup(sub.id).length})',
                      selected: activeGroup == sub.id,
                      onTap: () => controller.setGroupFilter(sub.id),
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),
          Expanded(
            child: visibleProfiles.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: VelaColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.cloud_queue_rounded,
                            color: VelaColors.primary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          strings.noProfileSelected,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.addServerHint,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: VelaColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: onQuickPaste,
                          icon: const Icon(Icons.content_paste_rounded, size: 15),
                          label: Text(strings.importClipboard),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: visibleProfiles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (ctx, i) {
                      final item = visibleProfiles[i];
                      final selected = item.id == selectedProfile?.id;
                      final isPinned = item.id == controller.routing.sensitiveProfileId;
                      final isInfo = item.isInfoNode;

                      return Material(
                        color: isInfo
                            ? const Color(0xFF0A0E16)
                            : (selected
                                ? VelaColors.primary.withValues(alpha: 0.11)
                                : const Color(0xFF0A0F18)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: selected
                                ? VelaColors.primary.withValues(alpha: 0.55)
                                : VelaColors.hairline,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: isInfo ? null : () => controller.selectProfile(item.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isInfo
                                      ? Icons.info_outline_rounded
                                      : (selected
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded),
                                  size: 17,
                                  color: isInfo
                                      ? VelaColors.textMuted
                                      : (selected
                                          ? VelaColors.primary
                                          : VelaColors.textMuted),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              item.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isInfo
                                                    ? VelaColors.textMuted
                                                    : VelaColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (isPinned) ...[
                                            const SizedBox(width: 5),
                                            const Text('📌', style: TextStyle(fontSize: 11)),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      LtrText(
                                        isInfo
                                            ? strings.infoBannerTag
                                            : '${item.protocolLabel} • ${item.server}:${item.port}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: VelaColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isInfo && item.latencyMs != null) ...[
                                  const SizedBox(width: 8),
                                  LatencyBadge(latencyMs: item.latencyMs!),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _GroupTabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _GroupTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? VelaColors.primary.withValues(alpha: 0.16)
                : const Color(0xFF090D16),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? VelaColors.primary.withValues(alpha: 0.5)
                  : VelaColors.hairline,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? VelaColors.primary : VelaColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _TelemetryCard extends StatelessWidget {
  final VelaController controller;
  final VelaStrings strings;

  const _TelemetryCard({
    required this.controller,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final telemetry = controller.telemetry;

    return VelaCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  icon: Icons.south_rounded,
                  color: VelaColors.primary,
                  label: strings.downloadSpeed,
                  value: formatSpeed(telemetry.downBps),
                  subValue: formatBytes(telemetry.downloadTotal),
                ),
              ),
              Expanded(
                child: _MetricTile(
                  icon: Icons.north_rounded,
                  color: VelaColors.secondary,
                  label: strings.uploadSpeed,
                  value: formatSpeed(telemetry.upBps),
                  subValue: formatBytes(telemetry.uploadTotal),
                ),
              ),
              Expanded(
                child: _MetricTile(
                  icon: Icons.donut_large_rounded,
                  color: VelaColors.textSecondary,
                  label: strings.totalTraffic,
                  value: formatBytes(telemetry.downloadTotal + telemetry.uploadTotal),
                  subValue: telemetry.coreVersion.isNotEmpty
                      ? telemetry.coreVersion.replaceFirst('sing-box version ', 'v')
                      : 'sing-box',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SpeedSparkline(samples: controller.speedHistory, height: 64),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String subValue;

  const _MetricTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.subValue,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: VelaColors.textMuted, fontSize: 11.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        LtrText(
          value,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        LtrText(
          subValue,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: VelaColors.textMuted,
            fontSize: 11,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _MobileProfileSelector extends StatelessWidget {
  final VelaController controller;
  final VpnProfile? profile;
  final VelaStrings strings;
  final VoidCallback onOpenProfiles;

  const _MobileProfileSelector({
    required this.controller,
    required this.profile,
    required this.strings,
    required this.onOpenProfiles,
  });

  @override
  Widget build(BuildContext context) {
    final realProfiles = controller.profiles.where((p) => !p.isInfoNode).toList();
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: realProfiles.isEmpty ? onOpenProfiles : () => _showPicker(context),
      child: VelaCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: VelaColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.dns_rounded, color: VelaColors.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: profile == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.noProfileSelected,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        Text(
                          strings.addServerHint,
                          style: const TextStyle(color: VelaColors.textMuted, fontSize: 12),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                profile!.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ProtocolBadge(label: profile!.protocolLabel),
                          ],
                        ),
                        const SizedBox(height: 2),
                        LtrText(
                          '${profile!.server}:${profile!.port}',
                          style: const TextStyle(color: VelaColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
            ),
            if (profile?.latencyMs != null) ...[
              LatencyBadge(latencyMs: profile!.latencyMs!),
              const SizedBox(width: 6),
            ],
            const Icon(Icons.unfold_more_rounded, color: VelaColors.textMuted),
          ],
        ),
      ),
    );
  }

  void _showPicker(BuildContext context) {
    final items = controller.profiles.where((p) => !p.isInfoNode).toList();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: VelaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (ctx, i) {
          final item = items[i];
          final selected = item.id == profile?.id;
          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected ? VelaColors.primary : VelaColors.hairline,
              ),
            ),
            tileColor: selected
                ? VelaColors.primary.withValues(alpha: 0.08)
                : VelaColors.surfaceElevated,
            title: Text(item.name),
            subtitle: LtrText('${item.protocolLabel} • ${item.server}:${item.port}'),
            trailing: item.latencyMs != null
                ? LatencyBadge(latencyMs: item.latencyMs!)
                : null,
            onTap: () {
              Navigator.pop(ctx);
              controller.selectProfile(item.id);
            },
          );
        },
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;
  const _ErrorBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: VelaColors.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VelaColors.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: VelaColors.danger, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: VelaColors.textPrimary),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            icon: const Icon(Icons.close, size: 16),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
