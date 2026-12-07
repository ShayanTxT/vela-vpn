import 'package:flutter/material.dart';

import '../../core/models/vpn_models.dart';
import '../../ui/l10n/vela_strings.dart';
import '../../ui/theme/vela_theme.dart';

Future<VpnProfile?> showProfileEditorDialog({
  required BuildContext context,
  required VpnProfile profile,
  required List<VpnProfile> allProfiles,
  required VelaStrings strings,
}) {
  return showDialog<VpnProfile>(
    context: context,
    builder: (ctx) => _ProfileEditorDialog(
      profile: profile,
      allProfiles: allProfiles,
      strings: strings,
    ),
  );
}

class _ProfileEditorDialog extends StatefulWidget {
  final VpnProfile profile;
  final List<VpnProfile> allProfiles;
  final VelaStrings strings;

  const _ProfileEditorDialog({
    required this.profile,
    required this.allProfiles,
    required this.strings,
  });

  @override
  State<_ProfileEditorDialog> createState() => _ProfileEditorDialogState();
}

class _ProfileEditorDialogState extends State<_ProfileEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _serverCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _uuidCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _flowCtrl;
  late final TextEditingController _methodCtrl;
  late final TextEditingController _pathCtrl;
  late final TextEditingController _hostCtrl;
  late final TextEditingController _serviceCtrl;
  late final TextEditingController _sniCtrl;
  late final TextEditingController _fpCtrl;
  late final TextEditingController _alpnCtrl;
  late final TextEditingController _pbkCtrl;
  late final TextEditingController _sidCtrl;

  late VpnProtocol _protocol;
  late TransportType _transport;
  late SecurityType _security;
  late bool _allowInsecure;
  late bool _tlsFragment;
  late bool _muxEnabled;
  late String _muxProtocol;
  String? _detourProfileId;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _nameCtrl = TextEditingController(text: p.name);
    _serverCtrl = TextEditingController(text: p.server);
    _portCtrl = TextEditingController(text: '${p.port}');
    _uuidCtrl = TextEditingController(text: p.uuid ?? '');
    _passwordCtrl = TextEditingController(text: p.password ?? '');
    _flowCtrl = TextEditingController(text: p.flow ?? '');
    _methodCtrl = TextEditingController(text: p.method ?? 'aes-256-gcm');
    _pathCtrl = TextEditingController(text: p.path ?? '');
    _hostCtrl = TextEditingController(text: p.host ?? '');
    _serviceCtrl = TextEditingController(text: p.serviceName ?? '');
    _sniCtrl = TextEditingController(text: p.sni ?? '');
    _fpCtrl = TextEditingController(text: p.fingerprint ?? '');
    _alpnCtrl = TextEditingController(text: p.alpn.join(','));
    _pbkCtrl = TextEditingController(text: p.realityPublicKey ?? '');
    _sidCtrl = TextEditingController(text: p.realityShortId ?? '');

    _protocol = p.protocol;
    _transport = p.transport;
    _security = p.tlsSecurity;
    _allowInsecure = p.allowInsecure;
    _tlsFragment = p.tlsFragment;
    _muxEnabled = p.muxEnabled;
    _muxProtocol = p.muxProtocol ?? 'h2mux';
    _detourProfileId = p.detourProfileId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _serverCtrl.dispose();
    _portCtrl.dispose();
    _uuidCtrl.dispose();
    _passwordCtrl.dispose();
    _flowCtrl.dispose();
    _methodCtrl.dispose();
    _pathCtrl.dispose();
    _hostCtrl.dispose();
    _serviceCtrl.dispose();
    _sniCtrl.dispose();
    _fpCtrl.dispose();
    _alpnCtrl.dispose();
    _pbkCtrl.dispose();
    _sidCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final chainable = widget.allProfiles
        .where((p) => !p.isInfoNode && p.id != widget.profile.id)
        .toList();

    return AlertDialog(
      title: Text('${s.editProfile} • ${widget.profile.name}'),
      content: SizedBox(
        width: 520,
        height: 480,
        child: ListView(
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(labelText: s.fa ? 'نام سرور' : 'Name'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<VpnProtocol>(
                    initialValue: _protocol,
                    decoration: InputDecoration(
                      labelText: s.fa ? 'پروتکل' : 'Protocol',
                    ),
                    items: VpnProtocol.values
                        .map(
                          (pr) => DropdownMenuItem(
                            value: pr,
                            child: Text(pr.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _protocol = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _serverCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'Server / Host'),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _portCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Port'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _uuidCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: _protocol == VpnProtocol.socks ||
                              _protocol == VpnProtocol.http
                          ? 'Username'
                          : 'UUID',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _passwordCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                ),
              ],
            ),
            if (_protocol == VpnProtocol.vless) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _flowCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'Flow (e.g. xtls-rprx-vision)',
                ),
              ),
            ],
            if (_protocol == VpnProtocol.shadowsocks) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _methodCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'Cipher Method (e.g. aes-256-gcm)',
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<TransportType>(
                    initialValue: _transport,
                    decoration: const InputDecoration(labelText: 'Transport'),
                    items: TransportType.values
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(t.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _transport = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<SecurityType>(
                    initialValue: _security,
                    decoration: const InputDecoration(labelText: 'Security'),
                    items: SecurityType.values
                        .map(
                          (sec) => DropdownMenuItem(
                            value: sec,
                            child: Text(sec.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _security = v);
                    },
                  ),
                ),
              ],
            ),
            if (_transport != TransportType.tcp) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _pathCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Path'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _hostCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Host Header'),
                    ),
                  ),
                  if (_transport == TransportType.grpc) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _serviceCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(labelText: 'gRPC Service'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (_security != SecurityType.none) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _sniCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'SNI'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _fpCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'uTLS Fingerprint'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _alpnCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'ALPN (comma)'),
                    ),
                  ),
                ],
              ),
            ],
            if (_security == SecurityType.reality) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _pbkCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Reality Public Key'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _sidCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'Short ID'),
                    ),
                  ),
                ],
              ),
            ],
            const Divider(height: 22),
            Text(
              s.fa
                  ? 'زنجیر پروکسی (Chain / Detour) و ضدفیلترینگ'
                  : 'Proxy Chain & Anti-DPI',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: VelaColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: chainable.any((p) => p.id == _detourProfileId)
                  ? _detourProfileId
                  : null,
              decoration: InputDecoration(
                labelText: s.fa
                    ? 'عبور از طریق سرور واسط (Chain / Warp)'
                    : 'Chain Through Detour Server (e.g. Warp / Relay)',
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(s.fa ? 'بدون سرور واسط (مستقیم)' : 'None (Direct)'),
                ),
                ...chainable.map(
                  (p) => DropdownMenuItem<String?>(
                    value: p.id,
                    child: Text('${p.name} (${p.protocolLabel})'),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _detourProfileId = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                s.fa
                    ? 'TLS Fragment (شکستن بسته Handshake برای عبور از فیلتر SNI)'
                    : 'TLS Fragment (Bypass SNI DPI)',
              ),
              value: _tlsFragment,
              onChanged: (v) => setState(() => _tlsFragment = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.fa ? 'Multiplex (Mux) اتصال چندرشته‌ای' : 'Enable Multiplex (Mux)'),
              value: _muxEnabled,
              onChanged: (v) => setState(() => _muxEnabled = v),
            ),
            if (_muxEnabled)
              DropdownButtonFormField<String>(
                initialValue: _muxProtocol,
                decoration: const InputDecoration(labelText: 'Mux Protocol'),
                items: const [
                  DropdownMenuItem(value: 'h2mux', child: Text('h2mux')),
                  DropdownMenuItem(value: 'smux', child: Text('smux')),
                  DropdownMenuItem(value: 'yamux', child: Text('yamux')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _muxProtocol = v);
                },
              ),
            if (_security != SecurityType.none)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.fa ? 'پذیرش گواهی نامعتبر (Allow Insecure)' : 'Allow Insecure TLS'),
                value: _allowInsecure,
                onChanged: (v) => setState(() => _allowInsecure = v),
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
          onPressed: () {
            final server = _serverCtrl.text.trim();
            final port = int.tryParse(_portCtrl.text.trim()) ?? widget.profile.port;
            if (server.isEmpty || port <= 0 || port > 65535) return;

            final alpnList = _alpnCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();

            final updated = widget.profile.copyWith(
              name: _nameCtrl.text.trim().isEmpty
                  ? '$server:$port'
                  : _nameCtrl.text.trim(),
              protocol: _protocol,
              server: server,
              port: port,
              uuid: _uuidCtrl.text.trim().isEmpty ? null : _uuidCtrl.text.trim(),
              password: _passwordCtrl.text.trim().isEmpty
                  ? null
                  : _passwordCtrl.text.trim(),
              flow: _flowCtrl.text.trim().isEmpty ? null : _flowCtrl.text.trim(),
              method: _methodCtrl.text.trim().isEmpty
                  ? null
                  : _methodCtrl.text.trim(),
              transport: _transport,
              path: _pathCtrl.text.trim().isEmpty ? null : _pathCtrl.text.trim(),
              host: _hostCtrl.text.trim().isEmpty ? null : _hostCtrl.text.trim(),
              serviceName:
                  _serviceCtrl.text.trim().isEmpty ? null : _serviceCtrl.text.trim(),
              tlsSecurity: _security,
              sni: _sniCtrl.text.trim().isEmpty ? null : _sniCtrl.text.trim(),
              fingerprint:
                  _fpCtrl.text.trim().isEmpty ? null : _fpCtrl.text.trim(),
              alpn: alpnList,
              allowInsecure: _allowInsecure,
              realityPublicKey:
                  _pbkCtrl.text.trim().isEmpty ? null : _pbkCtrl.text.trim(),
              realityShortId:
                  _sidCtrl.text.trim().isEmpty ? null : _sidCtrl.text.trim(),
              tlsFragment: _tlsFragment,
              tlsFragmentFallbackDelay: _tlsFragment ? '500ms' : null,
              muxEnabled: _muxEnabled,
              muxProtocol: _muxEnabled ? _muxProtocol : null,
              detourProfileId: _detourProfileId,
              clearDetour: _detourProfileId == null,
              rawUri: '', // Clear stale rawUri so URI export reflects edited fields
            );
            Navigator.pop(context, updated);
          },
          child: Text(s.fa ? 'ذخیره تغییرات' : 'Save Changes'),
        ),
      ],
    );
  }
}
