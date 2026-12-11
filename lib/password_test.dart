import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'wifi.dart';

/// Mở hộp thoại chạy thử mật khẩu rồi hiện kết quả.
/// Trả về danh sách kết quả, hoặc null nếu người dùng huỷ giữa chừng.
Future<List<PasswordTestResult>?> showPasswordTest(BuildContext context) => showDialog<List<PasswordTestResult>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PasswordTestDialog(),
    );

class _PasswordTestDialog extends StatefulWidget {
  const _PasswordTestDialog();
  @override
  State<_PasswordTestDialog> createState() => _PasswordTestDialogState();
}

class _PasswordTestDialogState extends State<_PasswordTestDialog> {
  PasswordTestProgress? _progress;
  List<PasswordTestResult>? _results;
  String? _error;
  bool _cancelling = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final sub = Api.passwordTestProgress.listen((p) {
      if (mounted) setState(() => _progress = p);
    });
    try {
      final r = await Api.testPasswords();
      if (!mounted) return;
      if (r.length == 1 && r.first.status == 'error' && r.first.message != null) {
        setState(() => _error = r.first.message);
      } else {
        setState(() => _results = r);
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? tr('Có lỗi xảy ra'));
    } finally {
      await sub.cancel();
    }
  }

  // Dừng giữa chừng: báo cho native dừng, KHÔNG đóng hộp thoại. Lần thử đang chạy
  // sẽ trả về những mạng đã thử xong — mật khẩu nào tìm được đã lưu và dùng được ngay.
  Future<void> _cancel() async {
    setState(() {
      _cancelling = true;
      _stopped = true;
    });
    await Api.cancelPasswordTest();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final error = _error;
    return AlertDialog(
      title: Text(tr('Thử mật khẩu trong sổ')),
      content: SizedBox(
        width: double.maxFinite,
        child: error != null
            ? Text(error)
            : results == null
                ? _running(context)
                : _done(context, results),
      ),
      actions: [
        if (results == null && error == null)
          TextButton(onPressed: _cancelling ? null : _cancel, child: Text(tr('Dừng')))
        else
          FilledButton(onPressed: () => Navigator.pop(context, results), child: Text(tr('Đóng'))),
      ],
    );
  }

  Widget _running(BuildContext context) {
    final p = _progress;
    final total = p?.total ?? 0;
    final done = p?.done ?? 0;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_cancelling
          ? tr('Đang dừng, giữ lại các mạng đã thử xong…')
          : tr('Đang thử mật khẩu cho các mạng đang thấy…')),
      const SizedBox(height: 16),
      LinearProgressIndicator(value: total == 0 ? null : done / total),
      const SizedBox(height: 8),
      Text(
        total == 0 ? tr('Đang chuẩn bị…') : tr('Đã thử {0}/{1}: {2}', [done, total, p?.current ?? '']),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ]);
  }

  Widget _done(BuildContext context, List<PasswordTestResult> results) {
    final matched = results.where((r) => r.matched).toList();
    final wrong = results.where((r) => r.status == 'wrong').length;
    final unsupported = results.where((r) => r.unsupported).length;
    final skipped = results.where((r) => r.status == 'skipped').length;
    final nothing = matched.isEmpty && wrong == 0 && unsupported == 0 && skipped == 0;
    return SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_stopped) ...[
          Text(
            matched.isEmpty
                ? tr('Đã dừng. Chưa tìm được mật khẩu nào trong các mạng đã thử.')
                : tr('Đã dừng. Các mật khẩu tìm được dưới đây đã lưu và dùng được.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
        ],
        if (matched.isNotEmpty) ...[
          Text(tr('Mật khẩu đúng'), style: Theme.of(context).textTheme.titleSmall),
          for (final r in matched)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.check_circle, color: Colors.green.shade600),
              title: Text(r.ssid),
              subtitle: Text(r.password, style: const TextStyle(fontFamily: 'monospace')),
            ),
          const Divider(),
        ],
        if (wrong > 0) Text(tr('{0} mạng thử nhưng sai mật khẩu', [wrong])),
        if (unsupported > 0) Text(tr('{0} mạng máy không cho thử tự động', [unsupported])),
        if (skipped > 0) Text(tr('{0} mạng bị bỏ qua', [skipped])),
        if (nothing && !_stopped) Text(tr('Không có mạng nào để thử')),
        if (unsupported > 0) ...[
          const SizedBox(height: 12),
          Text(
            tr('Máy không cho app thử tự động trên một số mạng. Hãy kết nối thủ công trong Cài đặt Wi-Fi.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ]),
    );
  }
}
