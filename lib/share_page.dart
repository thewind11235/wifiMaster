import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'auth.dart';
import 'l10n.dart';
import 'main.dart';
import 'neon_theme.dart';
import 'sharing.dart';
import 'wifi.dart';

/// Chọn nhiều mạng trong lịch sử để đưa lên bản đồ chung.
class SharePage extends StatefulWidget {
  /// Chia sẻ một mạng; test thay bằng hàm giả.
  final Future<ShareResult> Function(Wifi w, String password) share;
  const SharePage({super.key, this.share = shareWifi});
  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  List<Wifi>? _wifis;
  String _query = '';
  final Set<String> _picked = {};
  ({int done, int total})? _progress;
  final Set<String> _stopping = {};

  bool get _busy => _progress != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Wifi> list = const [];
    try {
      list = await Api.list();
    } on PlatformException {
      if (mounted) toast(context, tr('Có lỗi xảy ra'));
    }
    if (mounted) setState(() => _wifis = list);
  }

  Future<String?> _password(Wifi w) async {
    try {
      return await Api.password(w.ssid);
    } on PlatformException {
      return null;
    }
  }

  Future<void> _share(List<Wifi> list) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Chia sẻ {0} mạng?', [list.length])),
        content: Text(tr('Mọi người dùng wifiMaster sẽ thấy tên, mật khẩu và vị trí của các mạng này trên bản đồ. Chỉ chia sẻ mạng công cộng hoặc mạng bạn được phép chia sẻ.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Huỷ'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Chia sẻ'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _progress = (done: 0, total: list.length));
    final results = await shareMany(
      list,
      read: _password,
      share: widget.share,
      stopped: () => !mounted, // rời trang thì thôi
      onProgress: (n) {
        if (mounted) setState(() => _progress = (done: n, total: list.length));
      },
    );
    if (!mounted) return;
    final done = [for (final e in results.entries) if (e.value == ShareResult.ok) e.key];
    setState(() {
      _progress = null;
      _picked.removeAll(done); // mạng chưa được thì vẫn chọn sẵn để thử lại
    });
    final failed = list.length - done.length;
    toast(
      context,
      results.containsValue(ShareResult.signedOut)
          ? tr('Phiên đăng nhập đã hết hạn, hãy đăng nhập lại')
          : failed == 0
          ? tr('Đã chia sẻ {0} mạng', [done.length])
          : tr('Đã chia sẻ {0} mạng, {1} mạng chưa được', [done.length, failed]),
    );
  }

  Future<void> _unshare(String ssid) async {
    setState(() => _stopping.add(ssid));
    final ok = await unshareWifi(ssid);
    if (!mounted) return;
    setState(() => _stopping.remove(ssid));
    toast(context, ok ? tr('Đã ngừng chia sẻ') : tr('Có lỗi xảy ra'));
  }

  bool _match(String text) => text.toLowerCase().contains(_query.trim().toLowerCase());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([authState, myShared]),
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final title = AppBar(title: Text(tr('Chọn mạng để chia sẻ')));
    if (!authState.value.signedIn) return Scaffold(appBar: title, body: const SignInPrompt());
    final all = _wifis;
    if (all == null) return Scaffold(appBar: title, body: const Center(child: CircularProgressIndicator()));

    final mine = myShared.value;
    final can = [for (final w in all) if (!mine.containsKey(w.ssid) && canShare(w)) w];
    final cannot = all.where((w) => !mine.containsKey(w.ssid) && !canShare(w)).length;
    final shown = [for (final w in can) if (_match('${w.ssid}\n${w.address ?? ''}')) w];
    final shared = [for (final s in mine.keys) if (_match(s)) s]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final picked = [for (final w in can) if (_picked.contains(w.ssid)) w];
    final shownPicked = shown.where((w) => _picked.contains(w.ssid)).length;
    final progress = _progress;
    final c = Theme.of(context).colorScheme;

    Widget item(Wifi w) {
      final selected = _picked.contains(w.ssid);
      return NeonCard(
        accent: selected ? NeonColors.cyan : null,
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        radius: 14,
        child: CheckboxListTile(
          key: ValueKey(w.ssid),
          controlAffinity: ListTileControlAffinity.leading,
          value: selected,
          title: Text(w.ssid, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            [securityLabel(w.security), ?w.address].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12),
          ),
          onChanged: _busy ? null : (v) => setState(() => v == true ? _picked.add(w.ssid) : _picked.remove(w.ssid)),
        ),
      );
    }

    final tail = <Widget>[
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            can.isEmpty ? tr('Không có mạng nào để chia sẻ.') : tr('Không tìm thấy mạng nào.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: NeonColors.textSecondary),
          ),
        ),
      if (cannot > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            tr('{0} mạng không hiện ở đây vì chưa từng kết nối, chưa có vị trí hoặc mật khẩu.', [cannot]),
            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant),
          ),
        ),
      if (shared.isNotEmpty)
        NeonSectionHeader(
          title: tr('Đang chia sẻ ({0})', [shared.length]),
          color: NeonColors.purple,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        ),
      for (final s in shared)
        NeonCard(
          accent: NeonColors.purple,
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          radius: 14,
          child: ListTile(
            leading: const NeonIconBox(icon: Icons.public, color: NeonColors.purple, size: 36, iconSize: 18),
            title: Text(s, style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: TextButton(
              onPressed: _busy || _stopping.contains(s) ? null : () => _unshare(s),
              child: Text(tr('Ngừng chia sẻ')),
            ),
          ),
        ),
      const SizedBox(height: 16),
    ];

    return Scaffold(
      appBar: title,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: tr('Tìm trong {0} mạng', [can.length]),
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (shown.isNotEmpty) ...[
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            tristate: true, // gạch ngang khi mới chọn một phần
            value: shownPicked == 0 ? false : (shownPicked == shown.length ? true : null),
            title: Text(tr('Chọn tất cả ({0})', [shown.length]), style: const TextStyle(fontWeight: FontWeight.w600)),
            // Chỉ tác động các mạng đang hiện (đang tìm thì chỉ kết quả tìm).
            onChanged: _busy
                ? null
                : (_) => setState(() {
                    final ssids = shown.map((w) => w.ssid);
                    shownPicked == shown.length ? _picked.removeAll(ssids) : _picked.addAll(ssids);
                  }),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: ListView.builder(
            itemCount: shown.length + tail.length,
            itemBuilder: (_, i) => i < shown.length ? item(shown[i]) : tail[i - shown.length],
          ),
        ),
        if (progress != null) LinearProgressIndicator(value: progress.done / progress.total),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy || picked.isEmpty ? null : () => _share(picked),
                child: Text(
                  progress != null
                      ? tr('Đang chia sẻ {0}/{1}…', [progress.done, progress.total])
                      : picked.isEmpty
                      ? tr('Chọn mạng để chia sẻ')
                      : tr('Chia sẻ {0} mạng', [picked.length]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
