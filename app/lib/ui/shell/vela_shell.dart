import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../../features/home/home_view.dart';
import '../../features/logs/logs_view.dart';
import '../../features/profiles/profiles_view.dart';
import '../../features/routing/routing_view.dart';
import '../../features/settings/settings_view.dart';
import '../l10n/vela_strings.dart';
import '../theme/vela_theme.dart';
import '../widgets/vela_widgets.dart';

class VelaShell extends StatefulWidget {
  final VelaController controller;
  const VelaShell({super.key, required this.controller});

  @override
  State<VelaShell> createState() => _VelaShellState();
}

class _VelaShellState extends State<VelaShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = VelaStrings(c.isPersian);
    final isWide = MediaQuery.sizeOf(context).width >= 800;
    final connected = c.telemetry.status == ConnectionStateStatus.connected;

    final destinations = [
      (Icons.bolt_rounded, s.navHome),
      (Icons.dns_rounded, s.navProfiles),
      (Icons.shield_outlined, s.navRouting),
      (Icons.terminal_rounded, s.navLogs),
      (Icons.tune_rounded, s.navSettings),
    ];

    final pages = [
      HomeView(
        key: const ValueKey(0),
        controller: c,
        onNavigateToProfiles: () => setState(() => _index = 1),
        onNavigateToRouting: () => setState(() => _index = 2),
      ),
      ProfilesView(key: const ValueKey(1), controller: c),
      RoutingView(key: const ValueKey(2), controller: c),
      LogsView(key: const ValueKey(3), controller: c),
      SettingsView(key: const ValueKey(4), controller: c),
    ];

    final glowColor = switch (c.telemetry.status) {
      ConnectionStateStatus.connected => VelaColors.primary,
      ConnectionStateStatus.connecting => VelaColors.warning,
      ConnectionStateStatus.error => VelaColors.danger,
      ConnectionStateStatus.disconnected => VelaColors.secondary,
    };

    return Scaffold(
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: VelaColors.surface,
              surfaceTintColor: Colors.transparent,
              title: Row(
                children: [
                  VelaBrandLogo(size: 30, connected: connected),
                  const SizedBox(width: 10),
                  const Text(
                    'Vela VPN',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                ],
              ),
              actions: [
                if (c.routing.strictIpMode)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.verified_user_rounded,
                      color: VelaColors.primary,
                      size: 20,
                    ),
                  ),
                IconButton(
                  tooltip: c.isPersian ? 'English' : 'فارسی',
                  onPressed: () => c.updateSettings(
                    c.settings.copyWith(
                      languageCode: c.isPersian ? 'en' : 'fa',
                    ),
                  ),
                  icon: const Icon(Icons.translate_rounded, size: 20),
                ),
              ],
            ),
      body: Column(
        children: [
          if (Platform.isWindows && isWide)
            _DesktopTitleBar(
              connected: connected,
              strictIpMode: c.routing.strictIpMode,
              strictLabel: s.strictIpShield,
              statusLabel: switch (c.telemetry.status) {
                ConnectionStateStatus.connected => s.connected,
                ConnectionStateStatus.connecting => s.connecting,
                ConnectionStateStatus.error => s.error,
                ConnectionStateStatus.disconnected => s.disconnected,
              },
              statusColor: glowColor,
            ),
          Expanded(
            child: Row(
              children: [
                if (isWide)
                  Material(
                    color: VelaColors.surface,
                    child: Container(
                      width: 222,
                      decoration: const BoxDecoration(
                        border: BorderDirectional(
                          end: BorderSide(color: VelaColors.hairline),
                        ),
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: 14),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A0F18),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: VelaColors.hairline),
                              ),
                              child: Row(
                                children: [
                                  VelaBrandLogo(size: 34, connected: connected),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Vela VPN',
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        LtrText(
                                          c.telemetry.coreVersion.isNotEmpty
                                              ? c.telemetry.coreVersion
                                                  .replaceFirst('sing-box version ', 'sing-box ')
                                              : 'sing-box core',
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
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              itemCount: destinations.length,
                              itemBuilder: (ctx, i) {
                                final item = destinations[i];
                                final selected = _index == i;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _index = i),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      curve: Curves.easeOutCubic,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? VelaColors.primary.withValues(alpha: 0.12)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: selected
                                              ? VelaColors.primary.withValues(alpha: 0.28)
                                              : Colors.transparent,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            item.$1,
                                            size: 20,
                                            color: selected
                                                ? VelaColors.primary
                                                : VelaColors.textMuted,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              item.$2,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: selected
                                                    ? VelaColors.textPrimary
                                                    : VelaColors.textMuted,
                                              ),
                                            ),
                                          ),
                                          AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            width: selected ? 4 : 0,
                                            height: selected ? 16 : 0,
                                            decoration: BoxDecoration(
                                              color: VelaColors.primary,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (Platform.isWindows) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (c.telemetry.isAdmin
                                              ? VelaColors.primary
                                              : VelaColors.textMuted)
                                          .withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          c.telemetry.isAdmin
                                              ? Icons.verified_user_rounded
                                              : Icons.person_outline_rounded,
                                          size: 15,
                                          color: c.telemetry.isAdmin
                                              ? VelaColors.primary
                                              : VelaColors.textMuted,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            c.telemetry.isAdmin
                                                ? (c.isPersian ? 'دسترسی Admin' : 'Admin Mode')
                                                : (c.isPersian ? 'کاربر عادی' : 'Standard User'),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: c.telemetry.isAdmin
                                                  ? VelaColors.primary
                                                  : VelaColors.textMuted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                OutlinedButton.icon(
                                  onPressed: () => c.updateSettings(
                                    c.settings.copyWith(
                                      languageCode: c.isPersian ? 'en' : 'fa',
                                    ),
                                  ),
                                  icon: const Icon(Icons.translate_rounded, size: 16),
                                  label: Text(c.isPersian ? 'English' : 'فارسی'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.easeOut,
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0.0, -0.55),
                                radius: 1.08,
                                colors: [
                                  glowColor.withValues(alpha: connected ? 0.11 : 0.05),
                                  VelaColors.bg,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.015),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: pages[_index],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              backgroundColor: VelaColors.surface,
              indicatorColor: VelaColors.primary.withValues(alpha: 0.16),
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: destinations
                  .map(
                    (d) => NavigationDestination(
                      icon: Icon(d.$1),
                      label: d.$2,
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _DesktopTitleBar extends StatelessWidget {
  final bool connected;
  final bool strictIpMode;
  final String strictLabel;
  final String statusLabel;
  final Color statusColor;

  const _DesktopTitleBar({
    required this.connected,
    required this.strictIpMode,
    required this.strictLabel,
    required this.statusLabel,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFF0A0F18),
        border: Border(
          bottom: BorderSide(color: VelaColors.hairline),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    VelaBrandLogo(size: 20, connected: connected),
                    const SizedBox(width: 9),
                    const Text(
                      'Vela VPN',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: VelaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (strictIpMode) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VelaColors.secondary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified_user_rounded,
                              size: 11,
                              color: VelaColors.secondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              strictLabel,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: VelaColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          _WindowBtn(
            icon: Icons.remove_rounded,
            onTap: () => windowManager.minimize(),
          ),
          _WindowBtn(
            icon: Icons.crop_square_rounded,
            iconSize: 14,
            onTap: () async {
              if (await windowManager.isMaximized()) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            },
          ),
          _WindowBtn(
            icon: Icons.close_rounded,
            isClose: true,
            onTap: () => windowManager.close(),
          ),
        ],
      ),
    );
  }
}

class _WindowBtn extends StatefulWidget {
  final IconData icon;
  final double iconSize;
  final bool isClose;
  final VoidCallback onTap;

  const _WindowBtn({
    required this.icon,
    this.iconSize = 17,
    this.isClose = false,
    required this.onTap,
  });

  @override
  State<_WindowBtn> createState() => _WindowBtnState();
}

class _WindowBtnState extends State<_WindowBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? (widget.isClose ? VelaColors.danger : Colors.white.withValues(alpha: 0.08))
        : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 44,
          height: 40,
          color: bg,
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: widget.iconSize,
            color: _hovered && widget.isClose
                ? Colors.white
                : VelaColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
