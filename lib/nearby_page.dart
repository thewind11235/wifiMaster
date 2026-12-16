import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'history_page.dart';
import 'l10n.dart';
import 'main.dart';
import 'neon_theme.dart';
import 'scan_page.dart';
import 'wifi.dart';
import 'wifi_qr.dart';

class NearbyPage extends StatefulWidget {
  final Status status;
  final List<Wifi> wifis;
  final bool active;
  const NearbyPage({super.key, required this.status, required this.wifis, required this.active});
  @override
  State<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends State<NearbyPage> {
  List<Nearby>? _list;
  bool _busy = false;
  final _name = TextEditingController();

  bool get _canScan => !widget.status.ios && widget.status.permission;

  @override
  void didUpdateWidget(NearbyPage old) {
    super.didUpdateWidget(old);
    final opened = widget.active && !old.active;
    final granted = widget.status.permission && !old.status.permission;
    if (widget.active && (opened || granted)) _scan();
  }

  /// Mạng app đã có mật khẩu: đưa lên đầu và gắn nhãn.
  Set<String> get _known => {for (final w in widget.wifis) if (w.hasPassword) w.ssid};

  Future<void> _scan() async {
    if (_busy || !_canScan) return;
    setState(() => _busy = true);
    try {
      final l = await Api.scan();
      if (mounted) setState(() => _list = l);
    } on PlatformException catch (e) {
      if (mounted) toast(context, e.message != null ? tr(e.message!) : tr('Không quét được'));
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  /// Mở màn hình quét mật khẩu: chọn mạng (một/vài/tất cả) rồi dò, có điều khiển
  /// Tạm dừng · Mạng trước · Mạng kế. Chỉ đưa vào các mạng WPA cần mật khẩu mà app chưa có.
  Future<void> _openScan() async {
    final current = widget.status.ssid;
    final known = _known;
    final cands = (_list ?? const <Nearby>[])
        .where((n) => n.needsPassword && n.supported && !known.contains(n.ssid) && n.ssid != current)
        .toList();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanPage(networks: cands)));
    if (mounted) await _scan(); // làm mới sau khi quét: mật khẩu mới tìm được đã lưu vào Lịch sử
  }

  /// Nhấn giữ một mạng: cho quên các mật khẩu đã thử-sai của riêng mạng đó.
  void _showNetworkMenu(String ssid) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.wifi),
            title: Text(ssid, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.restore),
            title: Text(tr('Quên mật khẩu đã thử sai (quét lại từ đầu)')),
            subtitle: Text(tr('Xoá nhớ dò mật khẩu của riêng mạng này.')),
            onTap: () {
              Navigator.pop(sheet);
              _forgetCache(ssid);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _forgetCache(String ssid) async {
    final n = await Api.clearPasswordCache(ssid);
    if (!mounted) return;
    toast(
      context,
      n == 0
          ? tr('Chưa nhớ mật khẩu sai nào cho "{0}"', [ssid])
          : tr('Đã quên {0} mật khẩu từng thử sai cho "{1}". Lần sau sẽ thử lại.', [n, ssid]),
    );
  }

  Wifi? _saved(String ssid) {
    for (final w in widget.wifis) {
      if (w.ssid == ssid) return w;
    }
    return null;
  }

  Future<void> _connect(String ssid, String security, {required bool ask}) async {
    var password = '';
    try {
      if (ask) {
        final saved = _saved(ssid);
        final stored = saved?.hasPassword == true ? await Api.password(ssid) : null;
        if (!mounted) return;
        if (stored != null && stored.isNotEmpty) {
          password = stored;
        } else {
          // Kể cả mạng máy đã lưu: Android không cho app đọc mật khẩu đã lưu, nên hỏi lại
          // rồi nối thẳng — nhờ vậy app lưu được mật khẩu thay vì đẩy sang Cài đặt.
          final p = await showDialog<String>(
            context: context,
            builder: (_) => PasswordDialog(title: ssid, action: tr('Kết nối'), security: security),
          );
          if (p == null) return;
          password = p;
        }
      }
      if (!mounted) return;
      // Kết nối thẳng, không thao tác thêm. iOS luôn tự vào (NEHotspot).
      // Android trả "manual" khi không tự vào được -> dùng bảng xác nhận của hệ thống.
      final r = await Api.connect(ssid, security, password);
      if (!mounted) return;
      if (r == 'manual') {
        await _connectViaSystem(ssid, security, password);
        return;
      }
      toast(context, switch (r) {
        'joined' || 'ok' => tr('Đã chuyển sang "{0}"', [ssid]),
        'wrong' => tr('Sai mật khẩu hoặc không vào được "{0}"', [ssid]),
        'exists' => tr('Máy đã nhớ "{0}" từ trước', [ssid]),
        'cancelled' => tr('Đã huỷ'),
        _ => tr('Không kết nối được, hãy kiểm tra mật khẩu'),
      });
    } on PlatformException catch (e) {
      if (mounted) toast(context, e.message != null ? tr(e.message!) : tr('Không kết nối được'));
    }
  }

  /// Android không tự vào được (WPA3/OWE, hoặc máy chặn API cũ): nhờ bảng xác nhận của hệ thống.
  Future<void> _connectViaSystem(String ssid, String security, String password) async {
    // HyperOS/MIUI nền tối vẽ bảng xác nhận của hệ thống thành chữ trắng trên nền trắng.
    // App không đổi màu bảng đó được, nên báo trước và cho lối đi khác.
    if (widget.status.xiaomi && MediaQuery.platformBrightnessOf(context) == Brightness.dark) {
      final choice = await showDialog<String>(
        context: context,
        builder: (_) => DarkPanelDialog(ssid: ssid, hasPassword: password.isNotEmpty),
      );
      if (choice == null) return;
      if (choice == 'settings') {
        if (password.isNotEmpty) {
          await Api.remember(ssid, password);
          await Api.copy(password);
        }
        await Api.open('WifiSettings');
        return;
      }
    }
    final r = await Api.connectSystem(ssid, security, password);
    if (!mounted) return;
    toast(context, switch (r) {
      'ok' => tr('Đã gửi yêu cầu kết nối "{0}"', [ssid]),
      'exists' => tr('Máy đã nhớ "{0}" từ trước', [ssid]),
      'cancelled' => tr('Đã huỷ'),
      _ => tr('Không kết nối được, hãy kiểm tra mật khẩu'),
    });
    if (r == 'exists') await Api.open('WifiSettings');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.status.ios ? _ios(context) : _android(context);

  bool _isAccessible(Nearby n, String? current) =>
      n.ssid == current || (!n.needsPassword && n.supported) || _saved(n.ssid) != null;

  Widget _sectionHeader(BuildContext context, String text, {required bool accent}) => NeonSectionHeader(
    title: text,
    color: accent ? NeonColors.green : NeonColors.textSecondary,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
  );

  Color _signalColor(int level) => switch (level) {
    >= 3 => NeonColors.green,
    2 => NeonColors.amber,
    _ => NeonColors.textSecondary,
  };

  Widget _android(BuildContext context) {
    final list = _list;
    final current = widget.status.ssid;
    final known = _known;
    final ranked = list == null ? null : rankNearby(list, current: current, known: known);
    final knownCount = ranked?.where((n) => known.contains(n.ssid)).length ?? 0;
    final accessible = ranked == null ? const <Nearby>[] : [for (final n in ranked) if (_isAccessible(n, current)) n];
    final locked = ranked == null ? const <Nearby>[] : [for (final n in ranked) if (!_isAccessible(n, current)) n];
    return RefreshIndicator(
      color: NeonColors.cyan,
      backgroundColor: NeonColors.surfaceHigh,
      onRefresh: _scan,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          NeonCard(
            accent: NeonColors.cyan,
            glow: true,
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                NeonIconBox(
                  icon: Icons.radar_rounded,
                  color: NeonColors.cyan,
                  size: 44,
                  iconSize: 24,
                  glow: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      ranked == null
                          ? tr('Đang quét…')
                          : ranked.length == 1
                          ? tr('1 mạng quanh đây')
                          : tr('{0} mạng quanh đây', [ranked.length]),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: NeonColors.textPrimary,
                      ),
                    ),
                    if (knownCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          knownCount == 1 ? tr('1 mạng đã biết') : tr('{0} mạng đã biết', [knownCount]),
                          style: const TextStyle(fontSize: 12, color: NeonColors.green, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ]),
                ),
                IconButton(
                  tooltip: tr('Quét lại'),
                  onPressed: _busy ? null : _scan,
                  icon: _busy
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded, color: NeonColors.cyan),
                ),
              ]),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _busy ? null : neonPrimaryGradient,
                    color: _busy ? NeonColors.surfaceBright : null,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: _busy ? null : neonGlow(NeonColors.cyan, blur: 14, alpha: 0.3),
                  ),
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _openScan,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: const Color(0xFF04131A),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.auto_awesome, size: 20),
                    label: Text(tr('Quét thông minh')),
                  ),
                ),
              ),
            ]),
          ),
          if (accessible.isNotEmpty) ...[
            _sectionHeader(context, tr('Có thể truy cập ({0})', [accessible.length]), accent: true),
            for (final n in accessible) _tile(context, n, current, accessible: true),
          ],
          if (locked.isNotEmpty) ...[
            _sectionHeader(context, tr('Cần mật khẩu ({0})', [locked.length]), accent: false),
            for (final n in locked) _tile(context, n, current, accessible: false),
          ],
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, Nearby n, String? current, {required bool accessible}) {
    final saved = _saved(n.ssid);
    final known = saved?.hasPassword == true;
    final isCurrent = n.ssid == current;
    final isOpen = !n.needsPassword && n.supported;
    final currentWifi = isCurrent
        ? (saved != null && saved.security.isNotEmpty
            ? saved
            : Wifi.from({'ssid': n.ssid, 'security': n.security, 'hasPassword': known}))
        : null;
    final canShare = currentWifi?.shareable == true;
    final wifiIcon = switch (n.level) { 0 || 1 => Icons.wifi_1_bar, 2 => Icons.wifi_2_bar, _ => Icons.wifi };
    final onTap = isCurrent
        ? (canShare
            ? () => showWifiQr(context, currentWifi!)
            : n.needsPassword
            ? () => toast(context, tr('Chưa có mật khẩu'))
            : null)
        : n.supported
        ? () => _connect(n.ssid, n.security, ask: n.needsPassword)
        : () => Api.open('WifiSettings');

    if (!accessible) {
      final sigColor = _signalColor(n.level);
      return NeonCard(
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        color: NeonColors.surface.withValues(alpha: 0.72),
        radius: 14,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.fromLTRB(12, 2, 14, 2),
          leading: NeonIconBox(icon: wifiIcon, color: sigColor, size: 36, iconSize: 19),
          title: Text(
            n.ssid,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: NeonColors.textPrimary, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(securityLabel(n.security), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
          trailing: n.needsPassword ? const Icon(Icons.lock_outline_rounded, size: 18, color: NeonColors.textSecondary) : null,
          onTap: onTap,
          onLongPress: () => _showNetworkMenu(n.ssid),
        ),
      );
    }

    final accent = isCurrent
        ? NeonColors.green
        : isOpen
        ? NeonColors.green
        : known
        ? NeonColors.cyan
        : NeonColors.purple;
    final statusText = isCurrent
        ? tr('Đang kết nối')
        : known
        ? tr('Đã lưu mật khẩu')
        : isOpen
        ? tr('Vào ngay')
        : tr('Máy đã lưu');

    return NeonCard(
      accent: accent,
      glow: isCurrent,
      margin: const EdgeInsets.fromLTRB(14, 5, 14, 5),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
        leading: NeonIconBox(icon: wifiIcon, color: accent, size: 42, iconSize: 22, glow: isCurrent),
        title: Text(
          n.ssid,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, color: NeonColors.textPrimary),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NeonBadge(text: statusText, color: accent, solid: isCurrent),
              Text(
                securityLabel(n.security),
                style: const TextStyle(fontSize: 12, color: NeonColors.textSecondary),
              ),
            ],
          ),
        ),
        trailing: canShare
            ? Icon(Icons.qr_code_rounded, size: 22, color: accent)
            : known
            ? Icon(Icons.key_rounded, size: 20, color: accent)
            : isOpen
            ? Icon(Icons.lock_open_rounded, size: 20, color: accent)
            : Icon(Icons.check_circle_outline_rounded, size: 20, color: accent),
        onTap: onTap,
        onLongPress: () => _showNetworkMenu(n.ssid),
      ),
    );
  }

  Widget _ios(BuildContext context) => ListView(padding: const EdgeInsets.all(14), children: [
    NeonCard(
      accent: NeonColors.cyan,
      glow: true,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          widget.status.ssid == null
              ? tr('Chưa nhận được Wi-Fi đang kết nối')
              : tr('Đang kết nối: {0}', [widget.status.ssid!]),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: NeonColors.textPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          tr('iOS không cho ứng dụng xem danh sách Wi-Fi xung quanh. Nhập tên mạng để kết nối:'),
          style: const TextStyle(color: NeonColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _name,
          autocorrect: false,
          decoration: InputDecoration(labelText: tr('Tên Wi-Fi')),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton(
              onPressed: () => _name.text.isEmpty ? null : _connect(_name.text, 'WPA2', ask: true),
              child: Text(tr('Nhập mật khẩu')),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: () => _name.text.isEmpty ? null : _connect(_name.text, 'OPEN', ask: false),
            child: Text(tr('Mạng mở')),
          ),
        ]),
      ]),
    ),
    const SizedBox(height: 12),
    for (final w in widget.wifis.where((w) => w.hasPassword && w.ssid != widget.status.ssid))
      NeonCard(
        accent: NeonColors.cyan,
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          leading: const NeonIconBox(icon: Icons.wifi_rounded, color: NeonColors.cyan, size: 38, iconSize: 20),
          title: Text(w.ssid, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(tr('Đã lưu mật khẩu'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
          onTap: () => _connect(w.ssid, w.security.isEmpty ? 'WPA2' : w.security, ask: true),
        ),
      ),
  ]);
}

/// Trả về 'settings', 'panel', hoặc null nếu huỷ.
class DarkPanelDialog extends StatelessWidget {
  final String ssid;
  final bool hasPassword;
  const DarkPanelDialog({super.key, required this.ssid, required this.hasPassword});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Kết nối "{0}"', [ssid])),
    content: Text([
      tr('Máy Xiaomi ở nền tối hiển thị lỗi bảng lưu mạng của hệ thống (chữ trắng trên nền trắng).'),
      '• ${hasPassword ? tr('Mở Cài đặt Wi-Fi: chọn mạng này trong danh sách, rồi dán mật khẩu (app đã chép sẵn).') : tr('Mở Cài đặt Wi-Fi: chọn mạng này trong danh sách.')}',
      '• ${tr('Vẫn dùng bảng đó: bấm vào góc dưới bên PHẢI để lưu, bên trái để huỷ.')}',
    ].join('\n\n')),
    actionsOverflowButtonSpacing: 4,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Huỷ'))),
      TextButton(onPressed: () => Navigator.pop(context, 'panel'), child: Text(tr('Vẫn dùng bảng'))),
      FilledButton(onPressed: () => Navigator.pop(context, 'settings'), child: Text(tr('Mở Cài đặt Wi-Fi'))),
    ],
  );
}
