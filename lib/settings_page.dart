import 'dart:async';

import 'package:flutter/material.dart';

import 'account.dart';
import 'dev_page.dart';
import 'l10n.dart';
import 'neon_theme.dart';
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

  Widget _header(String text, {Color color = NeonColors.cyan}) =>
      NeonSectionHeader(title: text, color: color, padding: const EdgeInsets.fromLTRB(16, 20, 16, 8));

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context); // vẽ lại khi đổi ngôn ngữ
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Cài đặt'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          _header(tr('Tài khoản'), color: NeonColors.cyan),
          NeonCard(
            accent: NeonColors.cyan,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            child: const AccountSection(),
          ),
          _header(tr('Ngôn ngữ'), color: NeonColors.purple),
          NeonCard(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            child: RadioGroup<String>(
              groupValue: language.value,
              onChanged: _language,
              child: Column(children: [
                RadioListTile(value: 'system', title: Text(tr('Theo hệ thống'))),
                for (final l in languages.entries) ...[
                  const Divider(indent: 16, endIndent: 16),
                  RadioListTile(value: l.key, title: Text(l.value)),
                ],
              ]),
            ),
          ),
          _header(tr('Mật khẩu'), color: NeonColors.green),
          NeonCard(
            accent: NeonColors.green,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            child: ListTile(
              leading: const NeonIconBox(icon: Icons.key_rounded, color: NeonColors.green, size: 38, iconSize: 20),
              title: Text(tr('Mật khẩu mẫu'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(tr('Mật khẩu mẫu để app thử khi quét Wi-Fi.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
              trailing: const Icon(Icons.chevron_right_rounded, color: NeonColors.green),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PasswordsPage())),
            ),
          ),
          _header(tr('Wi-Fi thông minh'), color: NeonColors.cyan),
          if (s != null && s.ios)
            NeonCard(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              child: ListTile(
                leading: const Icon(Icons.info_outline, color: NeonColors.cyan),
                title: Text(tr('iOS không cho ứng dụng quét hay tự chuyển Wi-Fi.')),
              ),
            )
          else if (s != null)
            NeonCard(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(children: [
                SwitchListTile(
                  title: Text(tr('Tự động lưu khi chạy nền')),
                  subtitle: Text(tr('Cần bật để dùng các mục bên dưới.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                  value: s.monitor,
                  onChanged: (v) async {
                    await Api.setMonitor(v);
                    await _load();
                  },
                ),
                const Divider(indent: 16, endIndent: 16),
                SwitchListTile(
                  title: Text(tr('Báo Wi-Fi khả dụng')),
                  subtitle: Text(tr('Khi bạn tắt Wi-Fi và tới nơi có mạng đã lưu.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                  value: s.notify,
                  onChanged: s.monitor ? (v) => _set('notify', v) : null,
                ),
                if (s.monitor && s.notify && !s.scanAlways) ...[
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.warning_amber_rounded, color: NeonColors.amber),
                    title: Text(tr('Cho phép quét khi Wi-Fi tắt'), style: const TextStyle(color: NeonColors.amber)),
                    subtitle: Text(tr('Cần bật để app báo được khi Wi-Fi đang tắt.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                    onTap: () => Api.invoke('enableScanAlways'),
                  ),
                ],
                const Divider(indent: 16, endIndent: 16),
                SwitchListTile(
                  title: Text(tr('Gợi ý Wi-Fi tốt hơn')),
                  subtitle: Text(tr('Báo khi gần bạn có mạng đã lưu tốt hơn mạng đang dùng.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                  value: s.autoSwitch,
                  onChanged: s.monitor ? (v) => _set('autoSwitch', v) : null,
                ),
                if (s.monitor && s.autoSwitch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('Ưu tiên'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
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
              ]),
            ),
          if (s != null && !s.ios) ...[
            _header(tr('Nhà phát triển'), color: NeonColors.purple),
            NeonCard(
              accent: NeonColors.purple,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              child: ListTile(
                leading: const NeonIconBox(icon: Icons.developer_mode_rounded, color: NeonColors.purple, size: 38, iconSize: 20),
                title: Text(tr('Dev mode'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(tr('Gỡ lỗi qua Wi-Fi, module trợ năng, nhập Wi-Fi kèm mật khẩu không cần cáp.'), style: const TextStyle(color: NeonColors.textSecondary, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: NeonColors.purple),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DevPage())),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
