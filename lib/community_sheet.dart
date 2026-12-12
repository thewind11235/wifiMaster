import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'l10n.dart';
import 'main.dart';
import 'sharing.dart';
import 'wifi.dart';
import 'wifi_qr.dart';

/// Thẻ chi tiết một mạng do người dùng khác chia sẻ lên bản đồ chung.
class CommunityCard extends StatefulWidget {
  final Wifi wifi; // wifi.shared != null
  final Position? here; // vị trí hiện tại của người dùng (để ghi nhận khi kết nối)
  const CommunityCard({super.key, required this.wifi, this.here});
  @override
  State<CommunityCard> createState() => _CommunityCardState();
}

class _CommunityCardState extends State<CommunityCard> {
  bool _show = false, _busy = false, _voting = false;

  /// Bản ghi hiện tại (cập nhật tại chỗ khi vote / kết nối).
  late SharedNetwork _n = widget.wifi.shared!;

  Wifi get w => widget.wifi;
  String get _password => _n.password;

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
    // Vào được thật bằng mật khẩu này: cộng xác nhận + ghi nhận vị trí/thời gian.
    if (r == 'joined' || r == 'ok') {
      await confirmShared(_n.id, lat: widget.here?.lat, lng: widget.here?.lng);
      if (mounted) {
        setState(() => _n = _n.copyWith(
          lastConnectedAt: DateTime.now(),
          lat: widget.here?.lat,
          lng: widget.here?.lng,
        ));
      }
    }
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
    await confirmShared(_n.id);
    if (!mounted) return;
    setState(() => _n = _n.copyWith(lastConnectedAt: DateTime.now()));
    toast(context, tr('Cảm ơn bạn đã xác nhận'));
  }

  /// Bấm 👍/👎: bấm lại phiếu đang chọn thì bỏ phiếu (về 0).
  Future<void> _vote(int value) async {
    if (_voting) return;
    final next = _n.myVote == value ? 0 : value;
    setState(() => _voting = true);
    final updated = await voteShared(_n.id, next);
    if (!mounted) return;
    setState(() {
      _voting = false;
      if (updated != null) _n = updated;
    });
    if (updated == null) toast(context, tr('Có lỗi xảy ra'));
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
    final ok = await reportShared(_n.id, reason);
    if (!mounted) return;
    toast(context, ok ? tr('Đã gửi báo cáo') : tr('Có lỗi xảy ra'));
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final n = _n;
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
                    tr('Dùng gần nhất {0}', [timeLabel((n.lastConnectedAt ?? n.updatedAt).toLocal())]),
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
          const SizedBox(height: 4),
          Row(children: [
            IconButton(
              tooltip: tr('Hữu ích'),
              visualDensity: VisualDensity.compact,
              onPressed: _voting ? null : () => _vote(1),
              icon: Icon(n.myVote == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
                  size: 20, color: n.myVote == 1 ? c.primary : c.onSurfaceVariant),
            ),
            Text('${n.upvotes}', style: small),
            const SizedBox(width: 6),
            IconButton(
              tooltip: tr('Không dùng được'),
              visualDensity: VisualDensity.compact,
              onPressed: _voting ? null : () => _vote(-1),
              icon: Icon(n.myVote == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
                  size: 20, color: n.myVote == -1 ? c.error : c.onSurfaceVariant),
            ),
            Text('${n.downvotes}', style: small),
            if (n.upvotes + n.downvotes > 0) ...[
              const SizedBox(width: 12),
              Text(tr('Điểm {0}', [n.score > 0 ? '+${n.score}' : '${n.score}']),
                  style: small.copyWith(fontWeight: FontWeight.w600)),
            ],
          ]),
          const SizedBox(height: 4),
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
