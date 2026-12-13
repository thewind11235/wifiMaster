import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth.dart';
import 'history_page.dart';
import 'l10n.dart';
import 'main.dart';
import 'password_book.dart';
import 'wifi.dart';

/// Sổ mật khẩu mẫu: các mật khẩu app sẽ thử khi quét Wi-Fi.
/// Gồm mật khẩu người dùng tự thêm (đồng bộ theo tài khoản) và danh sách
/// mật khẩu thông dụng dựng sẵn. Mật khẩu của từng mạng KHÔNG nằm ở đây —
/// chúng được lưu trong Lịch sử.
class PasswordsPage extends StatefulWidget {
  const PasswordsPage({super.key});
  @override
  State<PasswordsPage> createState() => _PasswordsPageState();
}

class _PasswordsPageState extends State<PasswordsPage> {
  List<String>? _custom; // null = đang tải

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final custom = await readLocalPasswordBook();
    if (mounted) setState(() => _custom = custom);
    // Danh sách thông dụng do máy chủ giữ: tải bản mới để chống trùng giống web.
    unawaited(refreshCommonPasswords().then((changed) {
      if (changed && mounted) setState(() {});
    }));
    // Đã đăng nhập: kéo sổ của tài khoản về (và đẩy mục chỉ-có-ở-máy lên).
    if (authToken != null) {
      final synced = await syncPasswordBook();
      if (mounted) setState(() => _custom = synced);
    }
  }

  Future<void> _add() async {
    final p = await showDialog<String>(
      context: context,
      builder: (_) => PasswordDialog(title: tr('Thêm mật khẩu'), action: tr('Lưu'), security: 'WPA3'),
    );
    if (p == null || !mounted) return;
    // Chống trùng: đã có trong sổ hoặc trong danh sách thông dụng thì thôi.
    if (isKnownSample(p, _custom ?? const [])) {
      toast(context, tr('Mật khẩu này đã có trong sổ'));
      return;
    }
    try {
      final next = await addSamplePassword(p);
      if (!mounted) return;
      setState(() => _custom = next);
      toast(context, tr('Đã thêm mật khẩu vào sổ'));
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

  Future<void> _copyText(String p) async {
    await Api.copy(p);
    if (mounted) toast(context, tr('Đã chép mật khẩu'));
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
  );

  @override
  Widget build(BuildContext context) {
    final custom = _custom;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mật khẩu mẫu'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(tr('Thêm mật khẩu')),
      ),
      body: custom == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 88),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      tr('Các mật khẩu mẫu app sẽ thử cho từng mạng khi quét. Mật khẩu của từng mạng được lưu trong Lịch sử.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      tr('Tổng cộng {0} mật khẩu mẫu', [custom.length + commonPasswords.length]),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  _header(tr('Đã lưu ({0})', [custom.length])),
                  if (custom.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Text(
                        tr('Chưa có mật khẩu nào.\nBấm Thêm để lưu một mật khẩu mẫu.'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final p in custom) _customTile(p),
                  _header(tr('Mật khẩu thông dụng ({0})', [commonPasswords.length])),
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
}
