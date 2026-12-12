import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'history_page.dart';
import 'l10n.dart';
import 'main.dart';
import 'password_test.dart';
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
  bool _smartScanning = false;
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

  /// Quét, xếp mạng đã biết lên đầu, rồi dò luôn mật khẩu cho các mạng chưa có mật khẩu.
  Future<void> _smartScan() async {
    if (_busy || _smartScanning || !_canScan) return;
    setState(() => _smartScanning = true);
    try {
      await Future.wait([
        _scan(),
        Future<void>.delayed(const Duration(milliseconds: 900)),
      ]);
    } finally {
      if (mounted) setState(() => _smartScanning = false);
    }
    if (!mounted) return;
    final known = _known;
    final found = (_list ?? const <Nearby>[]).where((n) => known.contains(n.ssid)).length;
    toast(
      context,
      found == 0
          ? tr('Không thấy mạng nào đã biết')
          : found == 1
          ? tr('Đã biết 1 mạng, xếp lên đầu theo tín hiệu')
          : tr('Đã biết {0} mạng, xếp lên đầu theo tín hiệu', [found]),
    );
    if (!mounted) return;
    // Quét thông minh bao gồm luôn việc dò mật khẩu (tên mạng + sổ mật khẩu).
    await _testPasswords();
  }

  Future<void> _testPasswords() async {
    final results = await showPasswordTest(context);
    if (!mounted || results == null) return;
    final matched = results.where((r) => r.matched).length;
    if (matched > 0) toast(context, tr('Tìm thấy {0} mật khẩu đúng', [matched]));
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

  Widget _sectionHeader(BuildContext context, String text, {required bool accent}) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(children: [
        Icon(
          accent ? Icons.check_circle_outline : Icons.lock_outline,
          size: 16,
          color: accent ? c.primary : c.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: accent ? c.primary : c.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ]),
    );
  }

  Widget _android(BuildContext context) {
    final list = _list;
    final current = widget.status.ssid;
    final known = _known;
    final ranked = list == null ? null : rankNearby(list, current: current, known: known);
    final knownCount = ranked?.where((n) => known.contains(n.ssid)).length ?? 0;
    final accessible = ranked == null ? const <Nearby>[] : [for (final n in ranked) if (_isAccessible(n, current)) n];
    final locked = ranked == null ? const <Nearby>[] : [for (final n in ranked) if (!_isAccessible(n, current)) n];
    final small = Theme.of(context).textTheme.bodySmall;
    return RefreshIndicator(
      onRefresh: _scan,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                ranked == null
                    ? tr('Đang quét…')
                    : ranked.length == 1
                    ? tr('1 mạng quanh đây')
                    : tr('{0} mạng quanh đây', [ranked.length]),
              ),
              if (knownCount > 0)
                Text(
                  knownCount == 1 ? tr('1 mạng đã biết') : tr('{0} mạng đã biết', [knownCount]),
                  style: small,
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy || _smartScanning ? null : _smartScan,
                    icon: _smartScanning
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome, size: 20),
                    label: Text(_smartScanning ? tr('Đang quét…') : tr('Quét thông minh')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || _smartScanning ? null : _testPasswords,
                    icon: const Icon(Icons.key_rounded, size: 20),
                    label: Text(tr('Thử mật khẩu trong sổ')),
                  ),
                ],
              ),
            ]),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _smartScanning ? const _SmartScanBanner() : const SizedBox.shrink(),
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

  Widget _badge(String text, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
    child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
  );

  Widget _tile(BuildContext context, Nearby n, String? current, {required bool accessible}) {
    final c = Theme.of(context).colorScheme;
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
      return ListTile(
        leading: Icon(wifiIcon, color: c.onSurfaceVariant),
        title: Text(n.ssid, style: TextStyle(color: c.onSurface.withValues(alpha: 0.78))),
        subtitle: Text(securityLabel(n.security), style: TextStyle(color: c.onSurfaceVariant)),
        trailing: n.needsPassword ? Icon(Icons.lock_outline, size: 18, color: c.onSurfaceVariant) : null,
        onTap: onTap,
        onLongPress: () => _showNetworkMenu(n.ssid),
      );
    }

    final accent = isCurrent
        ? c.primary
        : isOpen
        ? Colors.green.shade600
        : known
        ? c.primary
        : c.secondary;
    final statusText = isCurrent
        ? tr('Đang kết nối')
        : known
        ? tr('Đã lưu mật khẩu')
        : isOpen
        ? tr('Vào ngay')
        : tr('Máy đã lưu');

    return Card(
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      color: isCurrent ? c.primaryContainer : c.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withValues(alpha: isCurrent ? 0.5 : 0.28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 14, 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isCurrent ? 0.2 : 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(wifiIcon, color: accent, size: 22),
        ),
        title: Text(
          n.ssid,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: isCurrent ? c.onPrimaryContainer : c.onSurface,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _badge(
                statusText,
                isCurrent ? c.onPrimary : accent,
                isCurrent ? c.primary : accent.withValues(alpha: 0.14),
              ),
              Text(
                securityLabel(n.security),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isCurrent ? c.onPrimaryContainer.withValues(alpha: 0.8) : c.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        trailing: canShare
            ? Icon(Icons.qr_code_rounded, size: 22, color: c.primary)
            : known
            ? Icon(Icons.key, size: 20, color: accent)
            : isOpen
            ? Icon(Icons.lock_open, size: 20, color: accent)
            : Icon(Icons.check_circle_outline, size: 20, color: accent),
        onTap: onTap,
        onLongPress: () => _showNetworkMenu(n.ssid),
      ),
    );
  }

  Widget _ios(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    Text(widget.status.ssid == null ? tr('Chưa nhận được Wi-Fi đang kết nối') : tr('Đang kết nối: {0}', [widget.status.ssid!]),
        style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 8),
    Text(tr('iOS không cho ứng dụng xem danh sách Wi-Fi xung quanh. Nhập tên mạng để kết nối:')),
    const SizedBox(height: 16),
    TextField(
      controller: _name,
      autocorrect: false,
      decoration: InputDecoration(labelText: tr('Tên Wi-Fi'), border: const OutlineInputBorder()),
    ),
    const SizedBox(height: 12),
    Row(children: [
      Expanded(
        child: FilledButton(
          onPressed: () => _name.text.isEmpty ? null : _connect(_name.text, 'WPA2', ask: true),
          child: Text(tr('Nhập mật khẩu')),
        ),
      ),
      const SizedBox(width: 12),
      OutlinedButton(
        onPressed: () => _name.text.isEmpty ? null : _connect(_name.text, 'OPEN', ask: false),
        child: Text(tr('Mạng mở')),
      ),
    ]),
    for (final w in widget.wifis.where((w) => w.hasPassword && w.ssid != widget.status.ssid))
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.wifi),
        title: Text(w.ssid),
        subtitle: Text(tr('Đã lưu mật khẩu')),
        onTap: () => _connect(w.ssid, w.security.isEmpty ? 'WPA2' : w.security, ask: true),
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

class _SmartScanBanner extends StatefulWidget {
  const _SmartScanBanner();
  @override
  State<_SmartScanBanner> createState() => _SmartScanBannerState();
}

class _SmartScanBannerState extends State<_SmartScanBanner> with SingleTickerProviderStateMixin {
  late final _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          color: c.primaryContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.primary.withValues(alpha: 0.25)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              SizedBox.square(
                dimension: 40,
                child: AnimatedBuilder(
                  animation: _ctl,
                  builder: (_, child) => Stack(alignment: Alignment.center, children: [
                    for (final offset in const [0.0, 0.5])
                      Builder(builder: (_) {
                        final v = (_ctl.value + offset) % 1.0;
                        return Transform.scale(
                          scale: 0.55 + v * 0.65,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: c.primary.withValues(alpha: (1 - v) * 0.7), width: 2),
                            ),
                          ),
                        );
                      }),
                    child!,
                  ]),
                  child: Icon(Icons.radar, size: 22, color: c.primary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Đang quét thông minh…'), style: t.titleSmall?.copyWith(color: c.onPrimaryContainer, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(tr('Đang phân tích tín hiệu và mạng đã lưu'), style: t.bodySmall?.copyWith(color: c.onPrimaryContainer.withValues(alpha: 0.8))),
                ]),
              ),
            ]),
          ),
          LinearProgressIndicator(minHeight: 3, backgroundColor: c.primary.withValues(alpha: 0.12)),
        ]),
      ),
    );
  }
}
