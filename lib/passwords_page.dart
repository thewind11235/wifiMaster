import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth.dart';
import 'history_page.dart';
import 'l10n.dart';
import 'main.dart';
import 'password_book.dart';
import 'wifi.dart';

typedef _Entry = ({String ssid, String security, String password});

/// Các mật khẩu Wi-Fi thông dụng (tối thiểu 8 ký tự theo chuẩn WPA/WPA2).
const commonPasswords = <String>[
  // Dãy số phổ biến
  '12345678',
  '12345689',
  '123456789',
  '1234567890',
  '987654321',
  '87654321',
  '12341234',
  '12344321',
  '11223344',
  // Số lặp / số phong thuỷ
  '88888888',
  '66666666',
  '66668888',
  '6666!8888',
  '00000000',
  '11111111',
  '99999999',
  '77777777',
  '55555555',
  '22222222',
  // Phổ biến toàn cầu
  'password',
  'password1',
  'password123',
  'qwerty123',
  'qwertyui',
  'Aa123456',
  'Pass@123',
  'Admin@123',
  'admin123',
  'welcome1',
  'iloveyou',
  // Phổ biến tại Việt Nam
  'hoilamgi',
  'hoilamchi',
  'khongbiet',
  'khongmatkhau',
  'khongcopass',
  'anhyeuem',
  'emyeuanh',
  'camonquykhach',
  'bundaungon',
  'thecoffeehouse',
  'dookkivietnam',
];

/// Sổ mật khẩu Wi-Fi: các mạng app đã biết mật khẩu, thêm/sửa/xoá tại đây.
/// Mật khẩu được lưu bằng kho mã hoá của phần native, không lưu dạng thường.
class PasswordsPage extends StatefulWidget {
  const PasswordsPage({super.key});
  @override
  State<PasswordsPage> createState() => _PasswordsPageState();
}

class _PasswordsPageState extends State<PasswordsPage> {
  List<Wifi>? _list;
  List<String> _custom = const [];
  final Map<String, String> _shown = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final all = await Api.list();
      final custom = await readLocalPasswordBook();
      if (mounted) {
        setState(() {
          _list = [for (final w in all) if (w.hasPassword) w];
          _custom = custom;
        });
      }
      // Signed in: pull the account's book (and push local-only items up).
      if (authToken != null) {
        final synced = await syncPasswordBook();
        if (mounted) setState(() => _custom = synced);
      }
    } on PlatformException {
      if (mounted) toast(context, tr('Có lỗi xảy ra'));
    }
  }

  Future<String?> _read(String ssid) async {
    try {
      return await Api.password(ssid);
    } on PlatformException {
      if (mounted) toast(context, tr('Không đọc được mật khẩu'));
      return null;
    }
  }

  Future<void> _save(_Entry r) async {
    try {
      await Api.saveNetwork(r.ssid, r.security, r.password);
      if (!mounted) return;
      toast(context, tr('Đã lưu mật khẩu cho "{0}"', [r.ssid]));
      await _load();
    } on PlatformException {
      if (mounted) toast(context, tr('Không lưu được mật khẩu'));
    }
  }

  Future<void> _add() async {
    final p = await showDialog<String>(
      context: context,
      builder: (_) => PasswordDialog(title: tr('Thêm mật khẩu'), action: tr('Lưu'), security: 'WPA3'),
    );
    if (p == null) return;
    try {
      final next = await addSamplePassword(p);
      if (!mounted) return;
      setState(() => _custom = next);
      toast(context, tr('Đã lưu mật khẩu'));
    } on PlatformException {
      if (mounted) toast(context, tr('Không lưu được mật khẩu'));
    }
  }

  Future<void> _removeCustom(String p) async {
    try {
      final next = await removeSamplePassword(p);
      if (mounted) setState(() => _custom = next);
    } on PlatformException {
      if (mounted) toast(context, tr('Có lỗi xảy ra'));
    }
  }

  Future<void> _edit(Wifi w) async {
    final p = await _read(w.ssid) ?? '';
    if (!mounted) return;
    final r = await showDialog<_Entry>(
      context: context,
      builder: (_) => PasswordEntryDialog(
        ssid: w.ssid,
        security: w.security.isEmpty ? 'WPA2' : w.security,
        password: p,
      ),
    );
    if (r != null) await _save(r);
  }

  Future<void> _toggle(String ssid) async {
    if (_shown.containsKey(ssid)) return setState(() => _shown.remove(ssid));
    final p = await _read(ssid);
    if (p != null && mounted) setState(() => _shown[ssid] = p);
  }

  Future<void> _copyText(String p) async {
    await Api.copy(p);
    if (mounted) toast(context, tr('Đã chép mật khẩu'));
  }

  Future<void> _copy(String ssid) async {
    final p = await _read(ssid);
    if (p == null) return;
    await _copyText(p);
  }

  Future<void> _delete(Wifi w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Xoá mật khẩu của "{0}"?', [w.ssid])),
        content: Text(tr('Mật khẩu bị xoá khỏi sổ. Mạng vẫn còn trong lịch sử và trên điện thoại.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Huỷ'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Xoá'))),
        ],
      ),
    );
    if (ok != true) return;
    await Api.setPassword(w.ssid, '');
    if (!mounted) return;
    setState(() => _shown.remove(w.ssid));
    toast(context, tr('Đã xoá mật khẩu của "{0}"', [w.ssid]));
    await _load();
  }

  // Gom mật khẩu của mọi mạng đã lưu vào sổ mẫu (bỏ tên mạng), để dùng khi quét
  // và đồng bộ lên tài khoản. Bỏ qua mật khẩu đã có sẵn trong sổ.
  Future<void> _copySavedToBook() async {
    final list = _list ?? const <Wifi>[];
    final have = _custom.toSet();
    final toAdd = <String>[];
    for (final w in list) {
      try {
        final p = await Api.password(w.ssid);
        if (p != null && p.isNotEmpty && have.add(p)) toAdd.add(p);
      } on PlatformException {
        // Mạng này đọc không được: bỏ qua, chép các mạng còn lại.
      }
    }
    if (!mounted) return;
    if (toAdd.isEmpty) {
      toast(context, tr('Mọi mật khẩu đã lưu đều có trong sổ rồi'));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Thêm {0} mật khẩu vào sổ?', [toAdd.length])),
        content: Text(tr('Chép mật khẩu của các mạng đã lưu vào sổ mẫu (không kèm tên mạng) để app thử khi quét. Sổ này đồng bộ lên tài khoản.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Huỷ'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Thêm'))),
        ],
      ),
    );
    if (ok != true) return;
    var next = _custom;
    for (final p in toAdd) {
      next = await addSamplePassword(p);
    }
    if (!mounted) return;
    setState(() => _custom = next);
    toast(context, tr('Đã thêm {0} mật khẩu vào sổ', [toAdd.length]));
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
  );

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Sổ mật khẩu')),
        actions: [
          if ((list ?? const []).isNotEmpty)
            IconButton(
              tooltip: tr('Thêm mật khẩu đã lưu vào sổ'),
              icon: const Icon(Icons.playlist_add),
              onPressed: _copySavedToBook,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(tr('Thêm mật khẩu')),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                children: [
                  _header(tr('Đã lưu')),
                  if (_custom.isEmpty && list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                      child: Text(
                        tr('Chưa có mật khẩu Wi-Fi nào.\nBấm Thêm để lưu mật khẩu cho một mạng.'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else ...[
                    for (final p in _custom) _customTile(p),
                    for (final w in list) _tile(w),
                  ],
                  _header(tr('Mật khẩu thông dụng')),
                  for (final p in commonPasswords) _commonTile(p),
                ],
              ),
            ),
    );
  }

  Widget _customTile(String p) {
    final c = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(Icons.key, size: 20, color: c.primary),
      title: Text(p, style: const TextStyle(fontFamily: 'monospace')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: tr('Chép mật khẩu'),
          icon: const Icon(Icons.copy, size: 20),
          onPressed: () => _copyText(p),
        ),
        IconButton(
          tooltip: tr('Xoá mật khẩu'),
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: () => _removeCustom(p),
        ),
      ]),
      onTap: () => _copyText(p),
    );
  }

  Widget _commonTile(String p) {
    final c = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(Icons.key_outlined, size: 20, color: c.onSurfaceVariant),
      title: Text(p, style: const TextStyle(fontFamily: 'monospace')),
      trailing: IconButton(
        tooltip: tr('Chép mật khẩu'),
        icon: const Icon(Icons.copy, size: 20),
        onPressed: () => _copyText(p),
      ),
      onTap: () => _copyText(p),
    );
  }

  Widget _tile(Wifi w) {
    final c = Theme.of(context).colorScheme;
    final shown = _shown[w.ssid];
    return ListTile(
      leading: Icon(Icons.wifi, color: c.primary),
      title: Text(w.ssid),
      subtitle: Text([
        securityLabel(w.security),
        w.security == 'OPEN' || w.security == 'OWE' ? tr('Không cần mật khẩu') : shown ?? '••••••••',
      ].join(' · ')),
      trailing: PopupMenuButton<VoidCallback>(
        onSelected: (f) => f(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => _toggle(w.ssid),
            child: Text(shown == null ? tr('Hiện mật khẩu') : tr('Ẩn mật khẩu')),
          ),
          PopupMenuItem(value: () => _copy(w.ssid), child: Text(tr('Chép mật khẩu'))),
          PopupMenuItem(value: () => _edit(w), child: Text(tr('Sửa mật khẩu'))),
          PopupMenuItem(value: () => _delete(w), child: Text(tr('Xoá mật khẩu'))),
        ],
      ),
    );
  }
}

/// Trả về mục mới, hoặc null nếu huỷ. [ssid] khác null thì sửa mục đó (không đổi tên).
class PasswordEntryDialog extends StatefulWidget {
  final String? ssid;
  final String security, password;

  /// Đang thêm mục mới (kể cả khi [ssid] đã điền sẵn) chứ không phải sửa mục có sẵn.
  final bool isNew;
  const PasswordEntryDialog({super.key, this.ssid, this.security = 'WPA2', this.password = '', this.isNew = false});
  @override
  State<PasswordEntryDialog> createState() => _PasswordEntryDialogState();
}

class _PasswordEntryDialogState extends State<PasswordEntryDialog> {
  late final _ssid = TextEditingController(text: widget.ssid ?? '');
  late final _pw = TextEditingController(text: widget.password);
  late String _security = widget.security;
  bool _hidden = true;
  String? _ssidError, _pwError;

  void _save() {
    final ssid = _ssid.text.trim();
    final ssidError = ssid.isEmpty ? tr('Tên mạng không được để trống') : null;
    final pwError = passwordError(_security, _pw.text);
    if (ssidError != null || pwError != null) {
      return setState(() {
        _ssidError = ssidError;
        _pwError = pwError;
      });
    }
    Navigator.pop(context, (ssid: ssid, security: _security, password: _pw.text));
  }

  @override
  void dispose() {
    _ssid.dispose();
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.ssid == null || widget.isNew ? tr('Thêm mật khẩu Wi-Fi') : tr('Sửa mật khẩu Wi-Fi')),
    content: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: _ssid,
          enabled: widget.ssid == null,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: tr('Tên mạng (SSID)'),
            errorText: _ssidError,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Text(tr('Loại bảo mật')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final s in const ['WPA2', 'WPA3', 'WEP'])
            ChoiceChip(
              label: Text(securityLabel(s)),
              selected: _security == s,
              onSelected: (_) => setState(() {
                _security = s;
                _pwError = null;
              }),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _pw,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: tr('Mật khẩu'),
            errorText: _pwError,
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _hidden ? tr('Hiện mật khẩu') : tr('Ẩn mật khẩu'),
              icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ),
        ),
      ]),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Huỷ'))),
      FilledButton(onPressed: _save, child: Text(tr('Lưu'))),
    ],
  );
}
