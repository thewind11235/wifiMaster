import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'l10n.dart';
import 'main.dart';
import 'neon_theme.dart';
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
  bool _show = false, _busy = false;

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

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final n = _n;
    return NeonCard(
      accent: NeonColors.purple,
      glow: true,
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const NeonIconBox(icon: Icons.public, color: NeonColors.purple, size: 40, iconSize: 20, glow: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.ssid, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: NeonColors.textPrimary)),
              const SizedBox(height: 2),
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
          wifiShareSlot(context, w),
          IconButton(
            tooltip: tr('Chép tên'),
            icon: const Icon(Icons.copy_rounded, size: 19, color: NeonColors.textSecondary),
            onPressed: () => _copy(w.ssid, tr('Đã chép tên Wi-Fi')),
          ),
        ]),
        const SizedBox(height: 10),
        if (w.hasPassword)
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
            decoration: BoxDecoration(
              color: NeonColors.bg.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: NeonColors.border),
            ),
            child: Row(children: [
              const Icon(Icons.key_rounded, size: 16, color: NeonColors.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _show ? _password : '••••••••',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    color: _show ? NeonColors.cyan : NeonColors.textSecondary,
                    fontWeight: _show ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              IconButton(
                tooltip: _show ? tr('Ẩn mật khẩu') : tr('Hiện mật khẩu'),
                visualDensity: VisualDensity.compact,
                icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                onPressed: () => setState(() => _show = !_show),
              ),
              IconButton(
                tooltip: tr('Chép mật khẩu'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded, size: 19, color: NeonColors.cyan),
                onPressed: () => _copy(_password, tr('Đã chép mật khẩu')),
              ),
            ]),
          )
        else
          Row(children: [
            const Icon(Icons.lock_open_rounded, size: 16, color: NeonColors.green),
            const SizedBox(width: 8),
            Text(tr('Không cần mật khẩu'), style: small),
          ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.icon(
            onPressed: _busy || !w.shareable ? null : _connect,
            icon: const Icon(Icons.wifi_rounded, size: 18),
            label: Text(_busy ? tr('Đang kết nối…') : tr('Kết nối')),
          ),
          if (!n.mine) OutlinedButton(onPressed: _confirm, child: Text(tr('Tôi đã vào được'))),
        ]),
      ]),
    );
  }
}

/// Vote 👍/👎 và báo cáo (mạng yếu / sai mật khẩu / không tồn tại) cho một bản ghi cộng đồng.
/// Hiện trên thanh nổi khi chạm một ghim trên bản đồ (chỉ trên bản đồ).
class CommunityActions extends StatefulWidget {
  final SharedNetwork network;
  final ValueChanged<SharedNetwork>? onChanged;

  /// Báo cáo "không tồn tại" thứ 3 vừa xoá mạng khỏi bản đồ.
  final VoidCallback? onDeleted;
  const CommunityActions({super.key, required this.network, this.onChanged, this.onDeleted});
  @override
  State<CommunityActions> createState() => _CommunityActionsState();
}

class _CommunityActionsState extends State<CommunityActions> {
  late SharedNetwork _n = widget.network;

  @override
  void didUpdateWidget(CommunityActions old) {
    super.didUpdateWidget(old);
    if (!identical(old.network, widget.network)) _n = widget.network;
  }

  void _set(SharedNetwork n) {
    _n = n;
    widget.onChanged?.call(n);
  }

  static String _reasonLabel(ReportReason r) => switch (r) {
    ReportReason.weak => tr('Mạng yếu'),
    ReportReason.wrongPassword => tr('Sai mật khẩu'),
    ReportReason.gone => tr('Không tồn tại'),
  };

  /// Chọn lý do báo cáo. Mỗi tài khoản và mỗi điện thoại chỉ được một báo cáo cho một mạng;
  /// báo lại thì đổi lý do. 'undo' = rút lại báo cáo.
  Future<void> _report() async {
    final mine = _n.myReport;
    final choice = await showDialog<Object>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr('Báo cáo "{0}"', [_n.ssid])),
        children: [
          for (final r in ReportReason.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, r),
              child: Row(children: [
                Expanded(child: Text(_reasonLabel(r))),
                if (mine == r.id) const Icon(Icons.check, size: 20),
              ]),
            ),
          if (mine != null)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, 'undo'), child: Text(tr('Rút lại báo cáo'))),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'undo') {
      final n = await unreportShared(_n.id);
      if (!mounted) return;
      if (n != null) setState(() => _set(n));
      toast(context, n != null ? tr('Đã rút lại báo cáo') : tr('Có lỗi xảy ra'));
      return;
    }
    final reason = choice as ReportReason;
    if (mine == reason.id) return;
    final (outcome, n) = await reportShared(_n.id, reason);
    if (!mounted) return;
    if (n != null) setState(() => _set(n));
    toast(context, switch (outcome) {
      ReportOutcome.ok => tr('Đã gửi báo cáo'),
      ReportOutcome.deleted => tr('Đã gỡ "{0}" khỏi bản đồ', [_n.ssid]),
      ReportOutcome.deviceUsed => tr('Điện thoại này đã báo cáo mạng này bằng tài khoản khác'),
      ReportOutcome.failed => tr('Có lỗi xảy ra'),
    });
    if (outcome == ReportOutcome.deleted) widget.onDeleted?.call();
  }

  /// Dòng tóm tắt báo cáo của cộng đồng (rỗng nếu không có).
  List<String> _reportNotes(SharedNetwork n) => [
    if (n.wrongPasswordReports > 0) tr('{0} báo sai mật khẩu', [n.wrongPasswordReports]),
    if (n.weakReports > 0) tr('{0} báo mạng yếu', [n.weakReports]),
    if (n.goneReports > 0) tr('{0}/{1} báo không tồn tại', [n.goneReports, kGoneToDelete]),
  ];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final n = _n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_reportNotes(n) case final notes when notes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4, right: 12),
          child: Row(children: [
            Icon(Icons.flag_outlined, size: 18, color: c.error),
            const SizedBox(width: 8),
            Expanded(child: Text(notes.join(' · '), style: small.copyWith(color: c.error))),
          ]),
        ),
      const SizedBox(height: 4),
      Row(children: [
        VoteButtons(network: n, onChanged: (x) => setState(() => _set(x))),
        const Spacer(),
        TextButton.icon(
          onPressed: _report,
          icon: Icon(n.myReport != null ? Icons.flag : Icons.flag_outlined, size: 18),
          label: Text(n.myReport != null ? tr('Đã báo cáo') : tr('Báo cáo')),
        ),
      ]),
    ]);
  }
}

/// 👍/👎 kèm số phiếu và điểm. Bấm lại phiếu đang chọn thì bỏ phiếu.
/// Một phần của [CommunityActions].
class VoteButtons extends StatefulWidget {
  final SharedNetwork network;
  final ValueChanged<SharedNetwork>? onChanged;
  const VoteButtons({super.key, required this.network, this.onChanged});
  @override
  State<VoteButtons> createState() => _VoteButtonsState();
}

class _VoteButtonsState extends State<VoteButtons> {
  bool _voting = false;
  late SharedNetwork _n = widget.network;

  @override
  void didUpdateWidget(VoteButtons old) {
    super.didUpdateWidget(old);
    if (!identical(old.network, widget.network)) _n = widget.network;
  }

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
    if (updated != null) widget.onChanged?.call(updated);
    if (updated == null) toast(context, tr('Có lỗi xảy ra'));
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final n = _n;
    return Row(mainAxisSize: MainAxisSize.min, children: [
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
    ]);
  }
}
