import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/bridge/vpn_engine.dart';
import '../../core/models/vpn_models.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';
import '../../ui/widgets/vela_widgets.dart';

Future<List<String>?> showAndroidAppPickerDialog({
  required BuildContext context,
  required VpnEngine engine,
  required List<String> initialSelected,
  required VelaStrings strings,
}) {
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => _AndroidAppPickerDialog(
      engine: engine,
      initialSelected: initialSelected,
      strings: strings,
    ),
  );
}

class _AndroidAppPickerDialog extends StatefulWidget {
  final VpnEngine engine;
  final List<String> initialSelected;
  final VelaStrings strings;

  const _AndroidAppPickerDialog({
    required this.engine,
    required this.initialSelected,
    required this.strings,
  });

  @override
  State<_AndroidAppPickerDialog> createState() =>
      _AndroidAppPickerDialogState();
}

class _AndroidAppPickerDialogState extends State<_AndroidAppPickerDialog> {
  late Set<String> _selected;
  List<InstalledAppInfo> _apps = const [];
  bool _loading = true;
  bool _showSystem = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected.toSet();
    _load();
  }

  Future<void> _load() async {
    final apps = await widget.engine.fetchInstalledApps();
    if (mounted) {
      setState(() {
        _apps = apps;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final filtered = _apps.where((app) {
      if (!_showSystem && app.isSystem) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        return app.appName.toLowerCase().contains(q) ||
            app.packageName.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return AlertDialog(
      title: Text(s.fa ? 'انتخاب برنامه‌ها' : 'Select Installed Apps'),
      content: SizedBox(
        width: 460,
        height: 440,
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: s.fa ? 'جستجوی برنامه یا پکیج...' : 'Search apps...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(s.fa ? 'نمایش برنامه‌های سیستمی' : 'Show system apps'),
              value: _showSystem,
              onChanged: (v) => setState(() => _showSystem = v ?? false),
            ),
            const Divider(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? Center(
                          child: Text(
                            s.fa ? 'برنامه‌ای پیدا نشد.' : 'No apps found.',
                            style: const TextStyle(color: VelaColors.textMuted),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (ctx, i) {
                            final app = filtered[i];
                            final checked = _selected.contains(app.packageName);
                            return CheckboxListTile(
                              value: checked,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              secondary: _buildIcon(app),
                              title: Text(
                                app.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: LtrText(
                                app.packageName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: VelaColors.textMuted,
                                ),
                              ),
                              onChanged: (v) {
                                setState(() {
                                  if (v == true) {
                                    _selected.add(app.packageName);
                                  } else {
                                    _selected.remove(app.packageName);
                                  }
                                });
                              },
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.fa ? 'لغو' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected.toList()..sort()),
          child: Text('${s.fa ? 'تأیید' : 'Apply'} (${_selected.length})'),
        ),
      ],
    );
  }

  Widget _buildIcon(InstalledAppInfo app) {
    final b64 = app.iconBase64;
    if (b64 != null && b64.isNotEmpty) {
      try {
        return Image.memory(
          base64Decode(b64),
          width: 30,
          height: 30,
          errorBuilder: (_, _, _) => const Icon(Icons.android_rounded, size: 26),
        );
      } catch (_) {}
    }
    return const Icon(Icons.android_rounded, size: 26);
  }
}

Future<String?> showProcessPickerDialog({
  required BuildContext context,
  required VpnEngine engine,
  required VelaStrings strings,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _ProcessPickerDialog(engine: engine, strings: strings),
  );
}

class _ProcessPickerDialog extends StatefulWidget {
  final VpnEngine engine;
  final VelaStrings strings;

  const _ProcessPickerDialog({required this.engine, required this.strings});

  @override
  State<_ProcessPickerDialog> createState() => _ProcessPickerDialogState();
}

class _ProcessPickerDialogState extends State<_ProcessPickerDialog> {
  List<String> _procs = const [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await widget.engine.fetchRunningProcesses();
    if (mounted) {
      setState(() {
        _procs = list;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final filtered = _procs.where((name) {
      if (_query.isEmpty) return true;
      return name.toLowerCase().contains(_query.toLowerCase());
    }).toList();

    return AlertDialog(
      title: Text(s.fa ? 'انتخاب برنامه در حال اجرا' : 'Pick Running Process'),
      content: SizedBox(
        width: 380,
        height: 360,
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: s.fa ? 'جستجوی نام فایل (.exe)...' : 'Filter process...',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final name = filtered[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.memory_rounded, size: 18),
                          title: LtrText(name),
                          onTap: () => Navigator.pop(context, name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.fa ? 'بستن' : 'Close'),
        ),
      ],
    );
  }
}
