import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'auth.dart';
import 'l10n.dart';
import 'main.dart';
import 'places.dart';
import 'routes.dart';
import 'share_page.dart';
import 'sharing.dart';
import 'wifi.dart';
import 'wifi_qr.dart';

class HistoryPage extends StatefulWidget {
  final List<Wifi> wifis;
  final String? current;
  final Position? here;
  final Future<void> Function() onRefresh;

  /// Chạm địa chỉ của một mạng: mở tab Bản đồ trong app và chỉ đường tới đó.
  final void Function(Wifi)? onShowOnMap;
  const HistoryPage({super.key, required this.wifis, required this.current, required this.here, required this.onRefresh, this.onShowOnMap});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _query = '';
  bool _syncing = false;

  // Load dần: chỉ dựng [_pageSize] thẻ đầu, cuộn gần cuối thì nạp thêm một trang nữa.
  // Giữ widget tree nhỏ để không giật khi lịch sử có hàng nghìn mạng.
  static const _pageSize = 40;
  int _visible = _pageSize;
  int _filteredCount = 0; // số mạng sau khi lọc ở lần build gần nhất
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 600 && _visible < _filteredCount) {
      setState(() => _visible += _pageSize);
    }
  }

  /// Đồng bộ Wi-Fi (kèm mật khẩu) từ máy qua Shizuku. Tự lo trạng thái Shizuku: chưa bật, chưa cấp quyền.
  Future<void> _sync() async {
    final String status;
    try {
      status = await Api.shizukuStatus();
    } on PlatformException {
      if (mounted) toast(context, tr('Đồng bộ thất bại.'));
      return;
    }
    if (!mounted) return;
    switch (status) {
      case 'ready':
        await _runSync();
      case 'needPermission':
        final ok = await Api.shizukuPermission();
        if (!mounted) return;
        if (ok) {
          await _runSync();
        } else {
          toast(context, tr('Chưa được cấp quyền Shizuku.'));
        }
      case 'notReady':
        if (await _ask(tr('Shizuku chưa sẵn sàng'),
            tr('Mở Shizuku và kích hoạt (qua Gỡ lỗi không dây hoặc máy tính), rồi thử lại. Chưa cài thì tải Shizuku trước.'),
            tr('Mở Shizuku'))) {
          await Api.openShizuku();
        }
      default:
        toast(context, tr('Bản Shizuku này quá cũ.'));
    }
  }

  Future<void> _runSync() async {
    setState(() => _syncing = true);
    try {
      final n = await Api.shizukuSync();
      await widget.onRefresh();
      if (mounted) toast(context, tr('Đã đồng bộ {0} mạng từ máy.', [n]));
    } catch (_) {
      if (mounted) toast(context, tr('Đồng bộ thất bại.'));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<bool> _ask(String title, String body, String ok) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Huỷ'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final list = [
      for (final w in widget.wifis)
        if (q.isEmpty || w.ssid.toLowerCase().contains(q) || (w.address ?? '').toLowerCase().contains(q)) w,
    ];
    // Sắp xếp: mạng đang kết nối lên đầu; rồi CÓ MẬT KHẨU trước; rồi GẦN hơn lên trên
    // (mạng chưa có vị trí coi như xa vô cùng → xuống cuối nhóm); cuối cùng theo tên cho ổn định.
    final here = widget.here;
    double distOf(Wifi w) => (here != null && w.hasLocation && w.lat != null && w.lng != null)
        ? distanceMeters(here, (lat: w.lat!, lng: w.lng!)).toDouble()
        : double.infinity;
    list.sort((a, b) {
      final ca = a.ssid == widget.current, cb = b.ssid == widget.current;
      if (ca != cb) return ca ? -1 : 1;
      if (a.hasPassword != b.hasPassword) return a.hasPassword ? -1 : 1;
      final d = distOf(a).compareTo(distOf(b));
      if (d != 0) return d;
      return a.ssid.compareTo(b.ssid);
    });

    _filteredCount = list.length;
    final shown = list.length <= _visible ? list : list.sublist(0, _visible);
    final hasMore = list.length > shown.length;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              // Đổi từ khoá thì xem lại từ đầu danh sách (nạp lại trang đầu).
              onChanged: (v) => setState(() {
                _query = v;
                _visible = _pageSize;
              }),
              decoration: InputDecoration(
                hintText: tr('Tìm trong {0} mạng', [widget.wifis.length]),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (authConfigured)
            IconButton(
              tooltip: tr('Chọn mạng để chia sẻ'),
              icon: const Icon(Icons.public),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SharePage())),
            ),
          if (Theme.of(context).platform == TargetPlatform.android)
            IconButton(
              tooltip: tr('Đồng bộ Wi-Fi từ máy'),
              icon: _syncing
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync_rounded),
              onPressed: _syncing ? null : _sync,
            ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: list.isEmpty
              ? ListView(children: [
                  Padding(
                    padding: const EdgeInsets.all(48),
                    child: Text(
                      q.isEmpty
                          ? tr('Chưa có Wi-Fi nào.\nKết nối một mạng, app sẽ lưu lại kèm vị trí.')
                          : tr('Không tìm thấy mạng nào.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ])
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  // Thêm 1 ô ở cuối làm chỉ báo "đang nạp thêm" khi còn mạng chưa hiện.
                  itemCount: shown.length + (hasMore ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i >= shown.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      );
                    }
                    return WifiCard(
                      key: ValueKey(shown[i].ssid),
                      wifi: shown[i],
                      connected: shown[i].ssid == widget.current,
                      here: widget.here,
                      onShowOnMap: widget.onShowOnMap,
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

class WifiCard extends StatefulWidget {
  final Wifi wifi;
  final bool connected;
  final Position? here;

  /// Chạm vào địa chỉ: nếu có, chuyển sang bản đồ trong app và chỉ đường;
  /// không có thì mở bản đồ ngoài (Api.openMap).
  final void Function(Wifi)? onShowOnMap;
  const WifiCard({super.key, required this.wifi, required this.connected, this.here, this.onShowOnMap});
  @override
  State<WifiCard> createState() => _WifiCardState();
}

class _WifiCardState extends State<WifiCard> {
  String? _shown;
  bool _locating = false;
  Wifi get w => widget.wifi;

  Future<void> _copyName() async {
    await Api.copy(w.ssid);
    if (mounted) toast(context, tr('Đã chép tên Wi-Fi'));
  }

  Future<String?> _read() async {
    try {
      return await Api.password(w.ssid);
    } on PlatformException {
      if (mounted) toast(context, tr('Không đọc được mật khẩu'));
      return null;
    }
  }

  Future<void> _copyPassword() async {
    final p = await _read();
    if (p == null) return;
    await Api.copy(p);
    if (mounted) toast(context, tr('Đã chép mật khẩu'));
  }

  Future<void> _toggle() async {
    if (_shown != null) return setState(() => _shown = null);
    final p = await _read();
    if (mounted) setState(() => _shown = p);
  }

  Future<void> _edit() async {
    final old = await _read() ?? '';
    if (!mounted) return;
    final p = await showDialog<String>(
      context: context,
      builder: (_) => PasswordDialog(title: w.ssid, action: tr('Lưu'), initial: old),
    );
    if (p == null) return;
    await Api.setPassword(w.ssid, p);
    if (mounted) setState(() => _shown = null);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Xoá "{0}"?', [w.ssid])),
        content: Text(tr('Xoá tên, mật khẩu và vị trí khỏi wifiMaster. Điện thoại vẫn nhớ mạng này.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Huỷ'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Xoá'))),
        ],
      ),
    );
    if (ok == true) await _remove();
  }

  /// Xoá khỏi app; thẻ đang mở trong bảng trên bản đồ thì đóng bảng lại.
  Future<void> _remove() async {
    await Api.delete(w.ssid);
    if (mounted && ModalRoute.of(context) is PopupRoute) Navigator.pop(context);
  }

  Future<bool> _ask(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Huỷ'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  /// Quên trên máy trước, được rồi mới xoá trong app, để lỡ thất bại thì không mất mật khẩu.
  Future<void> _forget() async {
    if (!await _ask(
      tr('Quên "{0}"?', [w.ssid]),
      tr('Điện thoại sẽ quên mạng này và không tự kết nối nữa. Tên, mật khẩu và vị trí trong wifiMaster cũng bị xoá.'),
      tr('Quên'),
    )) {
      return;
    }
    var result = 'failed';
    try {
      result = await Api.forget(w.ssid);
    } on PlatformException {
      // Báo lỗi bên dưới.
    }
    if (!mounted) return;
    if (result == 'failed') return toast(context, tr('Không quên được mạng này'));
    if (result == 'settings') {
      final how = tr('iOS chỉ cho app quên mạng do chính app kết nối. Bạn hãy mở Cài đặt, vào Wi-Fi, chọn "{0}" rồi bấm Quên mạng này.', [w.ssid]);
      if (!await _ask(
        tr('Cần bạn quên trong Cài đặt'),
        '$how\n\n${tr('Khi bấm mở, wifiMaster sẽ xoá mạng này khỏi lịch sử.')}',
        tr('Mở Cài đặt'),
      )) {
        return;
      }
      await Api.open('WifiSettings');
    } else {
      toast(context, tr('Đã quên "{0}"', [w.ssid]));
    }
    await _remove();
  }

  Future<void> _share() async {
    if (!authState.value.signedIn && (!await signInFrom(context) || !mounted)) return;
    if (!await _ask(
      tr('Chia sẻ "{0}"?', [w.ssid]),
      tr('Mọi người dùng wifiMaster sẽ thấy tên, mật khẩu và vị trí của mạng này trên bản đồ. Chỉ chia sẻ mạng công cộng hoặc mạng bạn được phép chia sẻ.'),
      tr('Chia sẻ'),
    )) {
      return;
    }
    final open = w.security == 'OPEN' || w.security == 'OWE';
    final p = open ? '' : await _read();
    if (p == null) return;
    final r = await shareWifi(w, p);
    if (!mounted) return;
    toast(context, switch (r) {
      ShareResult.ok => tr('Đã chia sẻ lên bản đồ'),
      ShareResult.signedOut => tr('Phiên đăng nhập đã hết hạn, hãy đăng nhập lại'),
      ShareResult.noLocation => tr('Chưa có vị trí'),
      ShareResult.noPassword => tr('Chưa có mật khẩu'),
      ShareResult.unsupported => tr('Không chia sẻ được mạng này'),
      ShareResult.failed => tr('Có lỗi xảy ra'),
    });
  }

  Future<void> _unshare() async {
    final ok = await unshareWifi(w.ssid);
    if (mounted) toast(context, ok ? tr('Đã ngừng chia sẻ') : tr('Có lỗi xảy ra'));
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final ok = await Api.locate(w.ssid);
    if (!mounted) return;
    setState(() => _locating = false);
    toast(context, ok ? tr('Đã cập nhật vị trí') : tr('Không lấy được vị trí'));
  }

  String _place() {
    final here = widget.here;
    final parts = [
      if (here != null) distanceLabel(distanceMeters(here, (lat: w.lat!, lng: w.lng!)), routes.of(w)),
      ?places.of(w),
      if (w.updated != null) tr('Cập nhật {0}', [timeLabel(w.updated!)]),
    ];
    return parts.isEmpty ? tr('Đã lưu vị trí') : parts.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    return ValueListenableBuilder(
      valueListenable: myShared,
      builder: (context, mine, _) => _card(context, c, small, mine.containsKey(w.ssid)),
    );
  }

  Widget _card(BuildContext context, ColorScheme c, TextStyle small, bool shared) {
    return Card(
      elevation: 0,
      color: widget.connected ? c.primaryContainer : c.surfaceContainer,
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(w.ssid, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                  if (shared)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: tr('Đang chia sẻ lên bản đồ'),
                        child: Icon(Icons.public, size: 16, color: c.primary),
                      ),
                    ),
                ]),
                Text(
                  [
                    securityLabel(w.security),
                    if (widget.connected) tr('Đang kết nối') else if (w.connected != null) timeLabel(w.connected!),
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
            IconButton(tooltip: tr('Chép tên'), icon: const Icon(Icons.copy, size: 20), onPressed: _copyName),
            PopupMenuButton<VoidCallback>(
              onSelected: (f) => f(),
              itemBuilder: (_) => [
                PopupMenuItem(value: _edit, child: Text(w.hasPassword ? tr('Sửa mật khẩu') : tr('Thêm mật khẩu'))),
                // Android không cho app quên mạng của máy.
                if (Theme.of(context).platform == TargetPlatform.iOS)
                  PopupMenuItem(value: _forget, child: Text(tr('Quên mạng này'))),
                if (shared)
                  PopupMenuItem(value: _unshare, child: Text(tr('Ngừng chia sẻ')))
                else if (authConfigured && canShare(w))
                  PopupMenuItem(value: _share, child: Text(tr('Chia sẻ lên bản đồ'))),
                PopupMenuItem(value: _delete, child: Text(tr('Xoá khỏi lịch sử'))),
              ],
            ),
          ]),
          if (w.hasPassword)
            Row(children: [
              Icon(Icons.key, size: 18, color: c.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(child: Text(_shown ?? '••••••••', style: const TextStyle(fontFamily: 'monospace', fontSize: 15))),
              IconButton(
                tooltip: _shown == null ? tr('Hiện mật khẩu') : tr('Ẩn mật khẩu'),
                icon: Icon(_shown == null ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
                onPressed: _toggle,
              ),
              IconButton(tooltip: tr('Chép mật khẩu'), icon: const Icon(Icons.copy, size: 20), onPressed: _copyPassword),
            ])
          else
            Row(children: [
              Icon(w.security == 'OPEN' || w.security == 'OWE' ? Icons.lock_open : Icons.key_off, size: 18, color: c.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(w.security == 'OPEN' || w.security == 'OWE' ? tr('Không cần mật khẩu') : tr('Chưa có mật khẩu'), style: small),
            ]),
          if (w.hasLocation)
            InkWell(
              onTap: () {
                final nav = widget.onShowOnMap;
                if (nav != null) {
                  nav(w);
                } else {
                  Api.openMap(w);
                }
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 12, 4),
                child: Row(children: [
                  Icon(Icons.place, size: 18, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: routes,
                      builder: (_, _) => Text(_place(), style: TextStyle(color: c.primary)),
                    ),
                  ),
                ]),
              ),
            )
          else if (widget.connected)
            TextButton.icon(
              onPressed: _locating ? null : _locate,
              icon: const Icon(Icons.my_location, size: 18),
              label: Text(_locating ? tr('Đang lấy vị trí…') : tr('Lấy vị trí hiện tại')),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Icon(Icons.location_off_outlined, size: 18, color: c.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(tr('Chưa có vị trí'), style: small),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Trả về mật khẩu, hoặc null nếu huỷ. [security] khác null thì kiểm tra hợp lệ.
class PasswordDialog extends StatefulWidget {
  final String title, action, initial;
  final String? security;
  const PasswordDialog({super.key, required this.title, required this.action, this.initial = '', this.security});
  @override
  State<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<PasswordDialog> {
  late final _ctl = TextEditingController(text: widget.initial);
  bool _hidden = true;
  String? _error;

  void _submit() {
    final s = widget.security;
    final e = s == null ? null : passwordError(s, _ctl.text);
    if (e != null) return setState(() => _error = e);
    Navigator.pop(context, _ctl.text);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _ctl,
      autofocus: true,
      obscureText: _hidden,
      autocorrect: false,
      enableSuggestions: false,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: tr('Mật khẩu'),
        errorText: _error,
        suffixIcon: IconButton(
          icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Huỷ'))),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}
