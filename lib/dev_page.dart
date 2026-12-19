import 'dart:async';

import 'package:flutter/material.dart';

import 'l10n.dart';
import 'main.dart' show toast;
import 'neon_theme.dart';
import 'wifi.dart';

/// Dev mode (chỉ trong Wi-Fi), module trợ năng cài/gỡ được và nhập Wi-Fi đã lưu kèm mật khẩu
/// bằng quyền shell ngay trên điện thoại (adb trong app nối tới Wireless debugging của chính máy).
/// Android. Tất cả dựa vào quyền WRITE_SECURE_SETTINGS, cấp một lần qua cáp.
class DevPage extends StatefulWidget {
  const DevPage({super.key});
  @override
  State<DevPage> createState() => _DevPageState();
}

class _DevPageState extends State<DevPage> {
  Map<String, dynamic> _s = const {};
  Timer? _timer;
  String _lastShell = '';
  String _lastPair = '';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await Api.devStatus();
    if (!mounted) return;
    // Báo kết quả một lần khi việc chạy nền vừa xong.
    final shell = s['shellState'] as String? ?? '';
    if (_lastShell == 'running' && shell == 'done') toast(context, tr('Đã nhập {0} mạng', [s['shellCount'] ?? 0]));
    final ask = _lastShell == 'running' && shell == 'review';
    _lastShell = shell;
    final pair = s['pairState'] as String? ?? '';
    if (_lastPair == 'running' && pair == 'done') toast(context, tr('Đã pair với máy tính'));
    _lastPair = pair;
    setState(() => _s = s);
    // Có mạng trùng mà mật khẩu khác: hỏi ngay khi vừa đọc xong.
    if (ask) unawaited(_review());
  }

  /// Mở màn hình chọn mạng được ghi đè mật khẩu, rồi nạp theo lựa chọn (đóng mà không chọn thì chưa nạp).
  Future<void> _review() async {
    final data = await Api.dev('shell_review') as Map? ?? const {};
    if (!mounted) return;
    final overwrite = await Navigator.push<List<String>?>(
      context,
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => ImportReviewPage(data: data)),
    );
    if (overwrite == null) return; // để đó, lần sau bấm "Chọn" lại được
    await Api.dev('shell_apply', {'overwrite': overwrite});
    await _load();
  }

  bool _b(String k) => _s[k] == true;
  String _v(String k) => _s[k] as String? ?? '';

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    try {
      await Api.dev(method, args);
    } catch (e) {
      if (mounted) toast(context, tr('Có lỗi xảy ra'));
    }
    await _load();
  }

  Future<void> _setDev(bool on) async {
    if (on) {
      await _call('dev_on');
      return;
    }
    await _call('dev_off');
    if (!mounted || !_b('module')) return;
    final remove = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Gỡ module trợ năng?')),
        content: Text(
          tr('App ngân hàng có thể chặn máy có app trợ năng cài ngoài CH Play, kể cả khi đang tắt. Gỡ module để dùng app ngân hàng; lần sau wifiMaster cài lại được.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Giữ lại'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Gỡ'))),
        ],
      ),
    );
    if (remove == true) await _call('module_uninstall');
  }

  Future<void> _install() async {
    final ok = await Api.dev('module_install');
    if (ok == false && mounted) toast(context, tr('Cho phép wifiMaster cài ứng dụng, rồi bấm Cài lại'));
    await _load();
  }

  Widget _header(String text, {Color color = NeonColors.cyan}) =>
      NeonSectionHeader(title: text, color: color, padding: const EdgeInsets.fromLTRB(16, 20, 16, 8));

  static const _sub = TextStyle(color: NeonColors.textSecondary, fontSize: 12);

  Widget _card(Widget child, {Color? accent}) =>
      NeonCard(accent: accent, margin: const EdgeInsets.symmetric(horizontal: 14), child: child);

  /// Lỗi dạng "mã:chi tiết" từ phía Android -> câu cho người đọc.
  String _error(String code) {
    final i = code.indexOf(':');
    final key = i < 0 ? code : code.substring(0, i);
    final detail = i < 0 ? '' : code.substring(i + 1);
    final text = switch (key) {
      'no_permission' => tr('Chưa cấp quyền WRITE_SECURE_SETTINGS'),
      'no_wifi' => tr('Cần bật Wi-Fi: Gỡ lỗi không dây chỉ chạy trên Wi-Fi'),
      'no_module' => tr('Cần cài module trợ năng để tự đọc mã pair'),
      'a11y_fail' => tr('Không bật được dịch vụ trợ năng của module'),
      'pair_timeout' => tr('Không đọc được mã pair trong Cài đặt'),
      'no_pair_port' => tr('Không thấy cổng pair'),
      'no_port' => tr('Gỡ lỗi không dây chưa có cổng'),
      'agent_not_found' => tr('Không thấy máy tính. adbt-agent có đang chạy cùng Wi-Fi không?'),
      'pair_failed' => tr('Pair thất bại'),
      'connect_failed' => tr('Không kết nối được adb'),
      'shell_failed' => tr('Lệnh shell thất bại'),
      'busy' => tr('Đang pair, thử lại sau'),
      _ => tr('Có lỗi xảy ra'),
    };
    return detail.isEmpty ? text : '$text: $detail';
  }

  String _agent() => switch (_v('agentStatus')) {
    'connected' => tr('Máy tính đã kết nối qua Wi-Fi'),
    'agent_not_found' => tr('Không thấy máy tính. adbt-agent có đang chạy cùng Wi-Fi không?'),
    'no_wifi' => tr('Không có Wi-Fi'),
    'no_port' => tr('Gỡ lỗi không dây chưa có cổng'),
    final s when s.startsWith('error:') => _error(s),
    _ => tr('Đang tìm máy tính trong Wi-Fi này…'),
  };

  String _shellStep() => switch (_v('shellMsg')) {
    'wireless' => tr('Đang bật Gỡ lỗi không dây…'),
    'pairing' => tr('Đang tự pair với chính máy…'),
    'connecting' => tr('Đang kết nối adb…'),
    'reading' => tr('Đang đọc Wi-Fi đã lưu…'),
    'importing' => tr('Đang nhập vào wifiMaster…'),
    _ => tr('Đang chuẩn bị…'),
  };

  Widget _onOff(String label, bool on) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Icon(
          on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: on ? NeonColors.green : NeonColors.textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final perm = _b('permission');
    final module = _b('module');
    final shell = _v('shellState');
    final pair = _v('pairState');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dev mode'))),
      body: _s.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 28),
              children: [
                _header(tr('Quyền'), color: perm ? NeonColors.green : NeonColors.amber),
                _card(
                  accent: perm ? NeonColors.green : NeonColors.amber,
                  perm
                      ? ListTile(
                          leading: const Icon(Icons.verified_user_rounded, color: NeonColors.green),
                          title: Text(tr('Đã có quyền WRITE_SECURE_SETTINGS')),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('Cắm cáp vào máy tính và chạy lệnh này một lần:'),
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: NeonColors.bg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: NeonColors.border),
                                ),
                                child: SelectableText(
                                  _v('grantCommand'),
                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  icon: const Icon(Icons.copy_rounded, size: 18),
                                  label: Text(tr('Sao chép')),
                                  onPressed: () async {
                                    await Api.copy(_v('grantCommand'));
                                    if (context.mounted) toast(context, tr('Đã sao chép'));
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                _header(tr('Module trợ năng'), color: NeonColors.purple),
                _card(
                  accent: NeonColors.purple,
                  ListTile(
                    leading: NeonIconBox(
                      icon: Icons.accessibility_new_rounded,
                      color: NeonColors.purple,
                      size: 38,
                      iconSize: 20,
                    ),
                    title: Text(
                      module ? tr('Đã cài module') : tr('Chưa cài module'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      module
                          ? (_b('moduleOn') ? tr('Dịch vụ đang bật') : tr('Dịch vụ đang tắt, chỉ bật khi cần'))
                          : tr('Tự đọc mã pair và tự bấm Cho phép trong Cài đặt. Gỡ được khi dùng app ngân hàng.'),
                      style: _sub,
                    ),
                    trailing: module
                        ? TextButton(onPressed: () => _call('module_uninstall'), child: Text(tr('Gỡ')))
                        : TextButton(onPressed: perm ? _install : null, child: Text(tr('Cài'))),
                  ),
                ),
                _header(tr('Dev mode'), color: NeonColors.cyan),
                _card(
                  accent: NeonColors.cyan,
                  Column(
                    children: [
                      SwitchListTile(
                        title: Text(tr('Dev mode'), style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          tr('Bật Developer options, USB và Gỡ lỗi không dây; máy tính cùng Wi-Fi tự adb connect.'),
                          style: _sub,
                        ),
                        value: _b('wantOn'),
                        onChanged: perm ? _setDev : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Column(
                          children: [
                            _onOff(tr('Developer options'), _b('devOn')),
                            _onOff(tr('Gỡ lỗi USB'), _b('usbOn')),
                            _onOff(tr('Gỡ lỗi không dây'), _b('wirelessOn')),
                          ],
                        ),
                      ),
                      if (_b('wantOn')) ...[
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.computer_rounded, color: NeonColors.cyan),
                          title: Text(_agent()),
                          subtitle: _v('agentHost').isEmpty ? null : Text(_v('agentHost'), style: _sub),
                          trailing: IconButton(
                            tooltip: tr('Kết nối lại máy tính'),
                            icon: const Icon(Icons.refresh_rounded),
                            onPressed: () => _call('dev_reconnect'),
                          ),
                        ),
                        ListTile(
                          leading: const Icon(Icons.link_rounded, color: NeonColors.cyan),
                          title: Text(tr('Pair với máy tính')),
                          subtitle: Text(
                            switch (pair) {
                              'running' =>
                                _v('pairCode').isEmpty
                                    ? tr('Đang mở hộp mã pair…')
                                    : tr('Đang gửi mã {0}…', [_v('pairCode')]),
                              'done' => tr('Đã pair với máy tính'),
                              'error' => _error(_v('pairMsg')),
                              _ => tr('Máy tính mới: tự đọc mã pair và gửi cho adbt-agent.'),
                            },
                            style: TextStyle(
                              color: pair == 'error' ? NeonColors.red : NeonColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: pair == 'running'
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : null,
                          onTap: pair == 'running' || !module ? null : () => _call('dev_pair_computer'),
                        ),
                      ],
                    ],
                  ),
                ),
                _header(tr('Nhập Wi-Fi đã lưu'), color: NeonColors.green),
                _card(
                  accent: NeonColors.green,
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Đọc mọi Wi-Fi điện thoại đã lưu, kèm mật khẩu, bằng quyền shell ngay trên máy: không cần cáp. Tạm bật Gỡ lỗi không dây rồi trả lại như cũ. Lần đầu wifiMaster tự pair với chính máy (cần module).',
                          ),
                          style: _sub,
                        ),
                        const SizedBox(height: 10),
                        if (shell == 'running')
                          Row(
                            children: [
                              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              const SizedBox(width: 10),
                              Expanded(child: Text(_shellStep())),
                            ],
                          )
                        else ...[
                          if (shell == 'done')
                            Text(
                              tr('Đã nhập {0} mạng', [_s['shellCount'] ?? 0]),
                              style: const TextStyle(color: NeonColors.green),
                            ),
                          if (shell == 'review') ...[
                            Text(
                              tr('Có mạng đã lưu trong app nhưng mật khẩu khác với trên máy. Chọn mạng muốn ghi đè trước khi nhập.',
                              ),
                              style: const TextStyle(color: NeonColors.amber),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _call('shell_apply', {'overwrite': null}),
                                    child: Text(tr('Huỷ')),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton(onPressed: _review, child: Text(tr('Chọn mạng'))),
                                ),
                              ],
                            ),
                          ],
                          if (shell == 'error')
                            Text(_error(_v('shellMsg')), style: const TextStyle(color: NeonColors.red)),
                          const SizedBox(height: 6),
                          if (shell != 'review')
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                icon: const Icon(Icons.download_rounded),
                                label: Text(tr('Nhập ngay')),
                                onPressed: perm ? () => _call('shell_import') : null,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                  child: Text(
                    tr('Chỉ bật Dev mode ở một app (wifiMaster hoặc DevSwitch). adb trong app: libadb-android (Apache-2.0).',
                    ),
                    style: const TextStyle(color: NeonColors.textSecondary, fontSize: 11, height: 1.4),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Chọn mạng nào lấy mật khẩu trên máy khi nhập. Mặc định giữ mật khẩu trong app (không đè gì).
/// Trả về danh sách SSID được ghi đè, hoặc null nếu đóng mà không nhập.
class ImportReviewPage extends StatefulWidget {
  final Map data;
  const ImportReviewPage({super.key, required this.data});
  @override
  State<ImportReviewPage> createState() => _ImportReviewPageState();
}

class _ImportReviewPageState extends State<ImportReviewPage> {
  final _overwrite = <String>{};

  List<Map> get _conflicts => [for (final c in widget.data['conflicts'] as List? ?? const []) c as Map];

  @override
  Widget build(BuildContext context) {
    final conflicts = _conflicts;
    final all = _overwrite.length == conflicts.length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mật khẩu khác nhau'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              tr('Đọc được {0} mạng, {1} mạng mới. {2} mạng đã có trong app nhưng mật khẩu khác: đánh dấu mạng muốn dùng mật khẩu trên máy, mạng không đánh dấu giữ mật khẩu trong app.',
                [widget.data['total'] ?? 0, widget.data['new'] ?? 0, conflicts.length],
              ),
              style: const TextStyle(color: NeonColors.textSecondary, fontSize: 13, height: 1.4),
            ),
          ),
          CheckboxListTile(
            value: all,
            title: Text(
              tr('Chọn tất cả ({0})', [conflicts.length]),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            onChanged: (v) => setState(() {
              _overwrite.clear();
              if (v == true) _overwrite.addAll([for (final c in conflicts) c['ssid'] as String]);
            }),
          ),
          const Divider(indent: 16, endIndent: 16),
          for (final c in conflicts)
            CheckboxListTile(
              value: _overwrite.contains(c['ssid']),
              title: Text(c['ssid'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Trong app: {0}', [c['current'] ?? '']), style: const TextStyle(fontSize: 12)),
                  Text(
                    tr('Trên máy: {0}', [c['phone'] ?? '']),
                    style: const TextStyle(fontSize: 12, color: NeonColors.cyan),
                  ),
                ],
              ),
              onChanged: (v) =>
                  setState(() => v == true ? _overwrite.add(c['ssid'] as String) : _overwrite.remove(c['ssid'])),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: () => Navigator.pop(context, _overwrite.toList()),
            child: Text(
              _overwrite.isEmpty
                  ? tr('Nhập, giữ mật khẩu trong app')
                  : tr('Nhập, ghi đè {0} mạng', [_overwrite.length]),
            ),
          ),
        ),
      ),
    );
  }
}
