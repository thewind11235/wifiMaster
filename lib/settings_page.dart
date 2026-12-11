import 'dart:async';

import 'package:flutter/material.dart';

import 'account.dart';
import 'l10n.dart';
import 'passwords_page.dart';
import 'wifi.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  Status? _s;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final s = await Api.status();
    if (mounted) setState(() => _s = s);
  }

  Future<void> _set(String key, Object value) async {
    await Api.set(key, value);
    await _load();
  }

  Future<void> _language(String? code) async {
    if (code == null) return;
    await Api.set('language', code);
    language.value = code;
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
  );

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context); // vẽ lại khi đổi ngôn ngữ
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Cài đặt'))),
      body: ListView(children: [
        _header(tr('Tài khoản')),
        const AccountSection(),
        _header(tr('Ngôn ngữ')),
        RadioGroup<String>(
          groupValue: language.value,
          onChanged: _language,
          child: Column(children: [
            RadioListTile(value: 'system', title: Text(tr('Theo hệ thống'))),
            for (final l in languages.entries) RadioListTile(value: l.key, title: Text(l.value)),
          ]),
        ),
        _header(tr('Mật khẩu')),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: Text(tr('Sổ mật khẩu')),
          subtitle: Text(tr('Mật khẩu Wi-Fi đã lưu. Thêm, sửa hoặc xoá tại đây.')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PasswordsPage())),
        ),
        _header(tr('Wi-Fi thông minh')),
        if (s != null && s.ios)
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(tr('iOS không cho ứng dụng quét hay tự chuyển Wi-Fi.')),
          )
        else if (s != null) ...[
          SwitchListTile(
            title: Text(tr('Tự động lưu khi chạy nền')),
            subtitle: Text(tr('Cần bật để dùng các mục bên dưới.')),
            value: s.monitor,
            onChanged: (v) async {
              await Api.setMonitor(v);
              await _load();
            },
          ),
          SwitchListTile(
            title: Text(tr('Báo Wi-Fi khả dụng')),
            subtitle: Text(tr('Khi bạn tắt Wi-Fi và tới nơi có mạng đã lưu.')),
            value: s.notify,
            onChanged: s.monitor ? (v) => _set('notify', v) : null,
          ),
          if (s.monitor && s.notify && !s.scanAlways)
            ListTile(
              leading: const Icon(Icons.warning_amber),
              title: Text(tr('Cho phép quét khi Wi-Fi tắt')),
              subtitle: Text(tr('Cần bật để app báo được khi Wi-Fi đang tắt.')),
              onTap: () => Api.invoke('enableScanAlways'),
            ),
          SwitchListTile(
            title: Text(tr('Gợi ý Wi-Fi tốt hơn')),
            subtitle: Text(tr('Báo khi gần bạn có mạng đã lưu tốt hơn mạng đang dùng.')),
            value: s.autoSwitch,
            onChanged: s.monitor ? (v) => _set('autoSwitch', v) : null,
          ),
          if (s.monitor && s.autoSwitch) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Ưu tiên')),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'SPEED', label: Text(tr('Tốc độ'))),
                      ButtonSegment(value: 'BALANCED', label: Text(tr('Cân bằng'))),
                      ButtonSegment(value: 'STABLE', label: Text(tr('Ổn định'))),
                    ],
                    selected: {s.priority},
                    onSelectionChanged: (v) => _set('priority', v.first),
                  ),
                ),
              ]),
            ),
          ],
        ],
        // Giấy phép OSM yêu cầu ghi nguồn; người dùng muốn bản đồ sạch nên đặt ở đây.
        ListTile(dense: true, title: Text(tr('Dữ liệu bản đồ')), subtitle: Text('© OpenStreetMap contributors\nOpenFreeMap © OpenMapTiles\n${tr('Chỉ đường')}: OSRM, Valhalla (FOSSGIS)\n${tr('Địa chỉ')}: Nominatim')),
        const SizedBox(height: 24),
      ]),
    );
  }
}
