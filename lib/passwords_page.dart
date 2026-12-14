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
  // Số mạng trong Lịch sử đã mở được bằng mỗi mật khẩu (mật khẩu -> số lần).
  // Dùng để hiện thống kê và xếp mật khẩu hay thành công lên đầu.
  Map<String, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final custom = await readLocalPasswordBook();
    if (mounted) setState(() => _custom = custom);
    // Thống kê số lần thành công theo Lịch sử (các mạng đã lưu kèm mật khẩu).
    Api.passwordCounts().then((c) {
      if (mounted) setState(() => _counts = c);
    }).catchError((_) {});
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

  /// Xếp [list] theo số mạng mở được (nhiều nhất lên đầu); cùng số thì giữ thứ tự gốc.
  List<String> _byCount(List<String> list) {
    final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
    indexed.sort((a, b) {
      final c = (_counts[b.$2] ?? 0).compareTo(_counts[a.$2] ?? 0);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  /// Nhãn số mạng đã mở được bằng mật khẩu (ẩn khi chưa mở được mạng nào).
  Widget _countBadge(int n) {
    final c = Theme.of(context).colorScheme;
    return Tooltip(
      message: tr('Số mạng đã mở được bằng mật khẩu này'),
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle, size: 13, color: c.onPrimaryContainer),
          const SizedBox(width: 3),
          Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.onPrimaryContainer)),
        ]),
      ),
    );
  }

  /// Mật khẩu hay dùng rút ra từ TOÀN BỘ Lịch sử: mật khẩu được đặt cho từ 2 mạng
  /// trở lên, xếp theo số mạng (nhiều nhất lên đầu, cùng số thì theo bảng chữ cái).
  List<MapEntry<String, int>> _frequent() {
    final list = _counts.entries.where((e) => e.value >= 2).toList();
    list.sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final custom = _custom;
    final frequent = _frequent();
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
                  if (frequent.isNotEmpty) ...[
                    _header(tr('Hay dùng trong Lịch sử ({0})', [frequent.length])),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Text(
                        tr('Mật khẩu bạn đã đặt cho nhiều mạng. App ưu tiên thử các mật khẩu này trước khi quét.'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    for (final e in frequent) _commonTile(e.key, e.value),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      tr('Xếp theo số mạng mở được, nhiều nhất lên đầu. Khi quét, app cũng thử các mật khẩu này trước.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                    for (final p in _byCount(custom)) _customTile(p, _counts[p] ?? 0),
                  _header(tr('Mật khẩu thông dụng ({0})', [commonPasswords.length])),
                  for (final p in _byCount(commonPasswords)) _commonTile(p, _counts[p] ?? 0),
                ],
              ),
            ),
    );
  }

  Widget _customTile(String p, int n) {
    final c = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(Icons.key, size: 20, color: c.primary),
      title: Text(p, style: const TextStyle(fontFamily: 'monospace')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (n > 0) _countBadge(n),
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

  Widget _commonTile(String p, int n) {
    final c = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(Icons.key_outlined, size: 20, color: c.onSurfaceVariant),
      title: Text(p, style: const TextStyle(fontFamily: 'monospace')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (n > 0) _countBadge(n),
        IconButton(
          tooltip: tr('Chép mật khẩu'),
          icon: const Icon(Icons.copy, size: 20),
          onPressed: () => _copyText(p),
        ),
      ]),
      onTap: () => _copyText(p),
    );
  }
}
