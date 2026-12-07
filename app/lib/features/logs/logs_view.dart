import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/vpn_models.dart';
import '../../core/state/vela_controller.dart';
import '../../core/utils/formatters.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/vela_widgets.dart';

class LogsView extends StatefulWidget {
  final VelaController controller;
  const LogsView({super.key, required this.controller});

  @override
  State<LogsView> createState() => _LogsViewState();
}

class _LogsViewState extends State<LogsView> {
  int _tab = 0;
  String _filter = '';
  List<ActiveConnection> _connections = const [];
  Timer? _connTimer;

  @override
  void initState() {
    super.initState();
    _refreshConnections();
    _connTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refreshConnections(),
    );
  }

  Future<void> _refreshConnections() async {
    if (_tab != 1) return;
    final list = await widget.controller.engine.fetchActiveConnections();
    if (mounted) {
      setState(() => _connections = list);
    }
  }

  @override
  void dispose() {
    _connTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = VelaStrings(c.isPersian);
    final logs = c.logs.where((l) {
      if (_filter.isEmpty) return true;
      return l.line.toLowerCase().contains(_filter.toLowerCase());
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VelaCard(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 280,
                  child: VelaSegmentedToggle<int>(
                    value: _tab,
                    options: [
                      VelaSegmentOption(value: 0, label: s.liveLogs),
                      VelaSegmentOption(value: 1, label: s.activeConnections),
                    ],
                    onChanged: (v) {
                      setState(() => _tab = v);
                      if (v == 1) _refreshConnections();
                    },
                  ),
                ),
                if (_tab == 0) ...[
                  SizedBox(
                    width: 220,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: s.fa ? 'فیلتر لاگ...' : 'Filter logs...',
                        isDense: true,
                        prefixIcon: const Icon(Icons.filter_list, size: 18),
                      ),
                      onChanged: (v) => setState(() => _filter = v.trim()),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      final all = logs.map((e) => '[${e.stream}] ${e.line}').join('\n');
                      Clipboard.setData(ClipboardData(text: all));
                    },
                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                    label: Text(s.fa ? 'کپی' : 'Copy'),
                  ),
                  OutlinedButton.icon(
                    onPressed: c.clearLogs,
                    icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                    label: Text(s.clear),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    onPressed: _refreshConnections,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(s.fa ? 'بروزرسانی' : 'Refresh'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await c.engine.closeAllConnections();
                      await _refreshConnections();
                    },
                    icon: const Icon(Icons.close_fullscreen_rounded, size: 16),
                    label: Text(s.closeAll),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: VelaCard(
              padding: const EdgeInsets.all(12),
              color: const Color(0xFF0A0F18),
              child: _tab == 0
                  ? (logs.isEmpty
                      ? Center(
                          child: Text(
                            s.fa ? 'لاگی ثبت نشده است.' : 'No logs yet.',
                            style: const TextStyle(color: VelaColors.textMuted),
                          ),
                        )
                      : Directionality(
                          textDirection: TextDirection.ltr,
                          child: ListView.builder(
                            reverse: true,
                            itemCount: logs.length,
                            itemBuilder: (ctx, i) {
                              final item = logs[logs.length - 1 - i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: SelectableText(
                                  '[${item.stream}] ${item.line}',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: item.line.toLowerCase().contains('error')
                                        ? VelaColors.danger
                                        : VelaColors.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ))
                  : (_connections.isEmpty
                      ? Center(
                          child: Text(
                            s.fa ? 'اتصال فعالی وجود ندارد.' : 'No active connections.',
                            style: const TextStyle(color: VelaColors.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _connections.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (ctx, i) {
                            final conn = _connections[i];
                            final dest = conn.host.isNotEmpty
                                ? '${conn.host}:${conn.destinationPort}'
                                : '${conn.destinationIp}:${conn.destinationPort}';
                            return ListTile(
                              dense: true,
                              title: LtrText(dest),
                              subtitle: LtrText(
                                '${conn.network.toUpperCase()} • ${conn.chains.join(' → ')} • ${conn.rule}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: VelaColors.textMuted,
                                ),
                              ),
                              trailing: LtrText(
                                '↓ ${formatBytes(conn.download)}  ↑ ${formatBytes(conn.upload)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            );
                          },
                        )),
            ),
          ),
        ],
      ),
    );
  }
}
