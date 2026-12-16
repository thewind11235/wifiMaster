import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'wifi.dart';

/// Màn hình quét mật khẩu (Android). Thay cho popup cũ: chọn mạng để quét
/// (một / vài / tất cả), rồi điều khiển Tạm dừng · Mạng trước · Mạng kế · Dừng.
/// Quét chiếm sóng Wi-Fi nên bị chặn khi Internet đang đi qua Wi-Fi — hãy chuyển
/// sang dữ liệu di động (4G) trước.
class ScanPage extends StatefulWidget {
  /// Các mạng thử được (WPA/WPA2/WPA3 cần mật khẩu) đang thấy quanh đây.
  final List<Nearby> networks;
  const ScanPage({super.key, required this.networks});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

enum _Phase { select, running, done }

class _ScanPageState extends State<ScanPage> {
  late final Set<String> _selected = {for (final n in widget.networks) n.ssid};
  _Phase _phase = _Phase.select;

  StreamSubscription<PasswordTestEvent>? _sub;
  PasswordTestProgress? _progress;
  final List<PasswordTestFound> _found = [];
  List<PasswordTestResult>? _results;
  String? _error;
  bool _paused = false;
  bool _cancelling = false;
  Map<String, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    Api.passwordCounts().then((c) {
      if (mounted) setState(() => _counts = c);
    }).catchError((_) {});
    // Nếu đã có lần quét đang chạy (mở lại app giữa chừng): gắn lại vào màn đang quét.
    Api.scanState().then((s) {
      if (!mounted || !s.running) return;
      setState(() {
        _phase = _Phase.running;
        _paused = s.paused;
        _progress = s.progress;
        _found
          ..clear()
          ..addAll(s.found);
      });
      _listen();
    }).catchError((_) {});
  }

  @override
  void dispose() {
    // KHÔNG dừng quét khi rời màn hình: quét chạy nền trong foreground service, có thông báo điều
    // khiển. Chỉ ngắt lắng nghe sự kiện.
    _sub?.cancel();
    super.dispose();
  }

  // Lắng nghe tiến độ / mạng tìm được / kết quả cuối từ luồng quét (dùng cho cả khi gắn lại).
  void _listen() {
    _sub ??= Api.passwordTestEvents.listen((e) {
      if (!mounted) return;
      setState(() {
        if (e.progress != null) _progress = e.progress;
        if (e.found != null) _found.add(e.found!);
        if (e.done != null) {
          final r = e.done!;
          if (r.length == 1 && r.first.status == 'error' && r.first.message != null) {
            _error = r.first.message;
          } else {
            _results = r;
          }
          _phase = _Phase.done;
        }
      });
    });
  }

  Future<void> _start() async {
    if (_selected.isEmpty) return;
    final readiness = await Api.scanReadiness();
    if (!mounted) return;
    // Wi-Fi tắt: quét dùng chip Wi-Fi nên bắt buộc bật Wi-Fi. Chặn cứng.
    if (readiness == 'wifi_off') {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(tr('Hãy bật Wi-Fi')),
          content: Text(tr('Quét mật khẩu dùng chip Wi-Fi để thử nên bắt buộc BẬT Wi-Fi (đừng tắt). Để Internet không bị gián đoạn khi quét, bật thêm dữ liệu di động (4G).')),
          actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Đã hiểu')))],
        ),
      );
      return;
    }
    // Wi-Fi bật nhưng chưa bật 4G: khi quét sẽ mất Internet qua Wi-Fi. Cảnh báo, cho tiếp tục.
    if (readiness == 'no_cellular') {
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(tr('Nên bật dữ liệu di động (4G)')),
          content: Text(tr('Khi quét, Wi-Fi bị chiếm để thử mật khẩu nên Internet qua Wi-Fi sẽ tạm ngắt. Bật 4G để vẫn có mạng. Vẫn quét?')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Để sau'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Vẫn quét'))),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    // Miễn tối ưu pin: nếu chưa, quét sẽ dừng khi app chạy nền (MIUI/Doze). Nhắc một lần.
    if (!await Api.batteryUnrestricted()) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(tr('Cho phép chạy nền')),
          content: Text(tr('Để quét tiếp tục khi tắt màn hình hoặc chuyển sang app khác, hãy cho phép app chạy không giới hạn pin. Trên Xiaomi/Redmi, nên khoá app trong màn hình Gần đây để không bị vuốt-tắt.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Vẫn quét'))),
            FilledButton(
              onPressed: () {
                Api.requestBatteryUnrestricted();
                Navigator.pop(context);
              },
              child: Text(tr('Cho phép')),
            ),
          ],
        ),
      );
      if (!mounted) return;
    }
    setState(() {
      _phase = _Phase.running;
      _paused = false;
      _cancelling = false;
      _found.clear();
      _progress = null;
      _results = null;
      _error = null;
    });
    _listen();
    try {
      // Bắt đầu quét (chạy nền). Kết quả cuối đến qua sự kiện 'done', không phải trả về ở đây.
      await Api.testPasswords(targets: _selected.toList());
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message ?? tr('Có lỗi xảy ra');
          _phase = _Phase.done;
        });
      }
    }
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      Api.pausePasswordTest();
    } else {
      Api.resumePasswordTest();
    }
  }

  void _next() {
    if (_paused) setState(() => _paused = false);
    Api.nextPasswordNetwork();
  }

  void _prev() {
    if (_paused) setState(() => _paused = false);
    Api.prevPasswordNetwork();
  }

  void _stop() {
    setState(() => _cancelling = true);
    Api.cancelPasswordTest();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Quét mật khẩu'))),
      body: switch (_phase) {
        _Phase.select => _selectBody(context),
        _Phase.running => _runningBody(context),
        _Phase.done => _doneBody(context),
      },
    );
  }

  // ---- Chọn mạng ----
  Widget _selectBody(BuildContext context) {
    final theme = Theme.of(context);
    final nets = widget.networks;
    if (nets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(tr('Không có mạng nào để quét'),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
      );
    }
    final allSelected = _selected.length == nets.length;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          tr('Chọn các mạng muốn quét mật khẩu. App thử từ mật khẩu hay thành công nhất, rồi theo quy tắc tên mạng, rồi mật khẩu mẫu.'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
      CheckboxListTile(
        value: allSelected,
        onChanged: (_) => setState(() {
          if (allSelected) {
            _selected.clear();
          } else {
            _selected
              ..clear()
              ..addAll(nets.map((n) => n.ssid));
          }
        }),
        title: Text(allSelected ? tr('Bỏ chọn tất cả') : tr('Chọn tất cả'),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        secondary: Text(tr('{0}/{1}', [_selected.length, nets.length]), style: theme.textTheme.bodySmall),
        dense: true,
      ),
      const Divider(height: 1),
      Expanded(
        child: ListView.builder(
          itemCount: nets.length,
          itemBuilder: (_, i) {
            final n = nets[i];
            final on = _selected.contains(n.ssid);
            return CheckboxListTile(
              value: on,
              onChanged: (_) => setState(() {
                if (on) {
                  _selected.remove(n.ssid);
                } else {
                  _selected.add(n.ssid);
                }
              }),
              title: Text(n.ssid, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(n.security, style: theme.textTheme.bodySmall),
              secondary: Icon(_signalIcon(n.level), color: theme.colorScheme.onSurfaceVariant),
              dense: true,
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _selected.isEmpty ? null : _start,
              icon: const Icon(Icons.play_arrow),
              label: Text(_selected.length == 1
                  ? tr('Quét 1 mạng')
                  : tr('Quét {0} mạng', [_selected.length])),
            ),
          ),
        ),
      ),
    ]);
  }

  IconData _signalIcon(int level) => switch (level) {
        >= 4 => Icons.network_wifi,
        3 => Icons.network_wifi_3_bar,
        2 => Icons.network_wifi_2_bar,
        1 => Icons.network_wifi_1_bar,
        _ => Icons.signal_wifi_0_bar,
      };

  // ---- Đang quét ----
  Widget _runningBody(BuildContext context) {
    final theme = Theme.of(context);
    final mono = const TextStyle(fontFamily: 'monospace');
    final p = _progress;
    final total = p?.total ?? 0;
    final done = p?.done ?? 0;
    final ssid = p?.current ?? '';
    final pw = p?.password ?? '';
    final pwDone = p?.pwDone ?? 0;
    final pwTotal = p?.pwTotal ?? 0;
    final double? bar = _paused
        ? null
        : pwTotal > 0
            ? (pwDone / pwTotal).clamp(0.0, 1.0)
            : total == 0
                ? null
                : done / total;
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              _cancelling
                  ? tr('Đang dừng, giữ lại các mạng đã thử xong…')
                  : _paused
                      ? tr('Đã tạm dừng')
                      : tr('Đang quét mật khẩu…'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: bar),
            const SizedBox(height: 12),
            if (total == 0)
              Text(tr('Đang chuẩn bị…'), style: theme.textTheme.bodySmall)
            else ...[
              Row(children: [
                Text(tr('Mạng {0}/{1}', [done >= total ? total : done + 1, total]),
                    style: theme.textTheme.bodySmall),
                if (pwTotal > 0) ...[
                  const SizedBox(width: 12),
                  Text(tr('Mật khẩu {0}/{1}', [pwDone, pwTotal]),
                      style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ]),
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
        ),
      ),
      const Divider(height: 1),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _ctrl(context, Icons.skip_previous, tr('Mạng trước'), _cancelling ? null : _prev),
            _ctrl(context, _paused ? Icons.play_arrow : Icons.pause, _paused ? tr('Tiếp tục') : tr('Tạm dừng'),
                _cancelling ? null : _togglePause),
            _ctrl(context, Icons.skip_next, tr('Mạng kế'), _cancelling ? null : _next),
            _ctrl(context, Icons.stop, tr('Dừng'), _cancelling ? null : _stop, danger: true),
          ]),
        ),
      ),
    ]);
  }

  Widget _ctrl(BuildContext context, IconData icon, String label, VoidCallback? onTap, {bool danger = false}) {
    final c = Theme.of(context).colorScheme;
    final color = onTap == null ? c.onSurfaceVariant.withValues(alpha: 0.4) : (danger ? c.error : c.primary);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      IconButton.filledTonal(onPressed: onTap, icon: Icon(icon, color: color)),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(fontSize: 11, color: color)),
    ]);
  }

  // Số mạng trong Lịch sử đã dùng mật khẩu đang thử.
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

  Widget _kv(BuildContext context, String label, String value, TextStyle? valueStyle) {
    final theme = Theme.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: theme.textTheme.bodySmall),
      const SizedBox(width: 6),
      Expanded(child: Text(value, style: valueStyle ?? theme.textTheme.bodyMedium)),
    ]);
  }

  // ---- Xong ----
  Widget _doneBody(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;
    final results = _results ?? const <PasswordTestResult>[];
    final matched = results.where((r) => r.matched).toList();
    final wrong = results.where((r) => r.status == 'wrong').length;
    final unsupported = results.where((r) => r.unsupported).length;
    final skipped = results.where((r) => r.status == 'skipped').length;
    final nothing = matched.isEmpty && wrong == 0 && unsupported == 0 && skipped == 0;
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: error != null
              ? Text(error)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_cancelling)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        matched.isEmpty
                            ? tr('Đã dừng. Chưa tìm được mật khẩu nào trong các mạng đã thử.')
                            : tr('Đã dừng. Các mật khẩu tìm được dưới đây đã lưu và dùng được.'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (matched.isNotEmpty) ...[
                    Text(tr('Mật khẩu đúng'), style: theme.textTheme.titleSmall),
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
                  if (nothing && !_cancelling) Text(tr('Không có mạng nào để thử')),
                  if (unsupported > 0) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr('Máy không cho app thử tự động trên một số mạng. Hãy kết nối thủ công trong Cài đặt Wi-Fi.'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ]),
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Đóng'))),
          ),
        ),
      ),
    ]);
  }
}
