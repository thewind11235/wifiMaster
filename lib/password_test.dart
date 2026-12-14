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
  final List<PasswordTestFound> _found = [];
  List<PasswordTestResult>? _results;
  String? _error;
  bool _cancelling = false;
  bool _stopped = false;
  // Số mạng trong Lịch sử dùng mỗi mật khẩu — để hiện "đã dùng cho N mạng" ngay
  // cạnh mật khẩu đang thử. Nạp một lần lúc mở hộp thoại.
  Map<String, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    Api.passwordCounts().then((c) {
      if (mounted) setState(() => _counts = c);
    }).catchError((_) {});
    _start();
  }

  Future<void> _start() async {
    final sub = Api.passwordTestEvents.listen((e) {
      if (!mounted) return;
      setState(() {
        if (e.progress != null) _progress = e.progress;
        if (e.found != null) _found.add(e.found!);
      });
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
    final theme = Theme.of(context);
    final mono = const TextStyle(fontFamily: 'monospace');
    final ssid = p?.current ?? '';
    final pw = p?.password ?? '';
    final pwDone = p?.pwDone ?? 0;
    final pwTotal = p?.pwTotal ?? 0;
    // Thanh tiến độ chạy theo số mật khẩu (mượt hơn) khi đã biết tổng; chưa biết thì theo số mạng.
    final double? barValue = pwTotal > 0
        ? pwDone / pwTotal
        : total == 0
            ? null
            : done / total;
    return SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_cancelling
            ? tr('Đang dừng, giữ lại các mạng đã thử xong…')
            : tr('Đang thử mật khẩu cho các mạng đang thấy…')),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: barValue),
        const SizedBox(height: 12),
        if (total == 0)
          Text(tr('Đang chuẩn bị…'), style: theme.textTheme.bodySmall)
        else ...[
          if (pwTotal > 0)
            Text(tr('Đã thử {0}/{1} mật khẩu', [pwDone, pwTotal]),
                style: theme.textTheme.titleSmall),
          Text(tr('Tiến độ: {0}/{1} mạng', [done, total]), style: theme.textTheme.bodySmall),
          if (ssid.isNotEmpty) ...[
            const SizedBox(height: 8),
            _kv(context, tr('Đang thử mạng:'), ssid, null),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Mật khẩu:'), style: theme.textTheme.bodySmall),
              const SizedBox(width: 6),
              Expanded(child: Text(pw.isEmpty ? '…' : pw, style: mono)),
              if (pw.isNotEmpty) ...[
                const SizedBox(width: 8),
                _usedCount(context, _counts[pw] ?? 0),
              ],
            ]),
          ],
        ],
        if (_found.isNotEmpty) ...[
          const Divider(height: 24),
          Text(tr('Đã tìm được ({0})', [_found.length]),
              style: theme.textTheme.titleSmall?.copyWith(color: Colors.green.shade600)),
          const SizedBox(height: 4),
          for (final f in _found)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.check_circle, size: 18, color: Colors.green.shade600),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.ssid, style: theme.textTheme.bodyMedium),
                    Text(f.password, style: mono),
                  ]),
                ),
              ]),
            ),
        ],
      ]),
    );
  }

  // Số mạng trong Lịch sử đã dùng mật khẩu đang thử. >0: nhãn nổi bật kèm dấu tích;
  // 0 (mật khẩu chưa từng dùng, vd suy từ tên mạng): chữ nhỏ xám.
  Widget _usedCount(BuildContext context, int n) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    if (n <= 0) {
      return Text(tr('{0} mạng', [0]), style: theme.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_circle, size: 12, color: c.onPrimaryContainer),
        const SizedBox(width: 3),
        Text(tr('{0} mạng', [n]),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.onPrimaryContainer)),
      ]),
    );
  }

  // Một dòng "nhãn: giá trị" cho phần đang thử, nhãn nhỏ xám, giá trị nổi bật.
  Widget _kv(BuildContext context, String label, String value, TextStyle? valueStyle) {
    final theme = Theme.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: theme.textTheme.bodySmall),
      const SizedBox(width: 6),
      Expanded(
        child: Text(value, style: (valueStyle ?? theme.textTheme.bodyMedium)?.copyWith()),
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
