import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'main.dart';
import 'sharing.dart';
import 'wifi.dart';
import 'wifi_qr.dart';

/// Thẻ chi tiết một mạng do người dùng khác chia sẻ lên bản đồ chung.
class CommunityCard extends StatefulWidget {
  final Wifi wifi; // wifi.shared != null
  const CommunityCard({super.key, required this.wifi});
  @override
  State<CommunityCard> createState() => _CommunityCardState();
}

class _CommunityCardState extends State<CommunityCard> {
  bool _show = false, _busy = false;

  Wifi get w => widget.wifi;
  String get _password => w.shared!.password;

  Future<void> _copy(String text, String done) async {
    await Api.copy(text);
    if (mounted) toast(context, done);
  }

  Future<void> _connect() async {
    setState(() => _busy = true);
    var r = 'error';
    try {
      r = await Api.connect(w.ssid, w.security, _password);
      if (r == 'manual') {
        final s = await Api.connectSystem(w.ssid, w.security, _password);
        r = s == 'ok' ? 'requested' : s;
      }
    } on PlatformException {
      // Báo lỗi bên dưới.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    // Vào được thật bằng mật khẩu này: cộng thêm một lượt xác nhận.
    if (r == 'joined' || r == 'ok') await confirmShared(w.shared!.id);
    if (!mounted) return;
    toast(context, switch (r) {
      'joined' || 'ok' => tr('Đã chuyển sang "{0}"', [w.ssid]),
      'requested' => tr('Đã gửi yêu cầu kết nối "{0}"', [w.ssid]),
      'wrong' => tr('Sai mật khẩu hoặc không vào được "{0}"', [w.ssid]),
      'exists' => tr('Máy đã nhớ "{0}" từ trước', [w.ssid]),
      'cancelled' => tr('Đã huỷ'),
      _ => tr('Không kết nối được, hãy kiểm tra mật khẩu'),
    });
  }

  Future<void> _confirm() async {
    await confirmShared(w.shared!.id);
    if (mounted) toast(context, tr('Cảm ơn bạn đã xác nhận'));
  }

  Future<void> _report() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr('Báo cáo "{0}"', [w.ssid])),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'wrong_password'), child: Text(tr('Sai mật khẩu'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'private'), child: Text(tr('Mạng riêng, không nên công khai'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(c, 'gone'), child: Text(tr('Mạng không còn ở đây'))),
        ],
      ),
    );
    if (reason == null) return;
    final ok = await reportShared(w.shared!.id, reason);
    if (!mounted) return;
    toast(context, ok ? tr('Đã gửi báo cáo') : tr('Có lỗi xảy ra'));
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final n = w.shared!;
    return Card(
      elevation: 0,
      color: c.surfaceContainer,
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.public, size: 20, color: c.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(w.ssid, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(
                  [
                    securityLabel(w.security),
                    tr('{0} người đã vào được', [n.successCount]),
                    tr('Cập nhật {0}', [timeLabel(n.updatedAt.toLocal())]),
                  ].join(' · '),
                  style: small,
                ),
              ]),
            ),
            if (w.shareable)
              IconButton(
                tooltip: tr('Mã QR chia sẻ'),
                icon: const Icon(Icons.qr_code_rounded, size: 20),
                onPressed: () => showWifiQr(context, w),
              ),
            IconButton(
              tooltip: tr('Chép tên'),
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () => _copy(w.ssid, tr('Đã chép tên Wi-Fi')),
            ),
          ]),
          if (w.hasPassword)
            Row(children: [
              Icon(Icons.key, size: 18, color: c.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_show ? _password : '••••••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
              ),
              IconButton(
                tooltip: _show ? tr('Ẩn mật khẩu') : tr('Hiện mật khẩu'),
                icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                onPressed: () => setState(() => _show = !_show),
              ),
              IconButton(
                tooltip: tr('Chép mật khẩu'),
                icon: const Icon(Icons.copy, size: 20),
                onPressed: () => _copy(_password, tr('Đã chép mật khẩu')),
              ),
            ])
          else
            Row(children: [
              Icon(Icons.lock_open, size: 18, color: c.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(tr('Không cần mật khẩu'), style: small),
            ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.icon(
              onPressed: _busy || !w.shareable ? null : _connect,
              icon: const Icon(Icons.wifi, size: 18),
              label: Text(_busy ? tr('Đang kết nối…') : tr('Kết nối')),
            ),
            if (!n.mine) TextButton(onPressed: _confirm, child: Text(tr('Tôi đã vào được'))),
            TextButton(onPressed: _report, child: Text(tr('Báo cáo'))),
          ]),
        ]),
      ),
    );
  }
}
