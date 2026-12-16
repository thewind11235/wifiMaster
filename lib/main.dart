import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account.dart';
import 'auth.dart';
import 'history_page.dart';
import 'l10n.dart';
import 'map_page.dart';
import 'nearby_page.dart';
import 'neon_theme.dart';
import 'password_book.dart';
import 'routes.dart';
import 'saved_sync.dart';
import 'settings_page.dart';
import 'sharing.dart';
import 'wifi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    language.value = await Api.language();
  } on PlatformException {
    // Giữ ngôn ngữ hệ thống.
  }
  unawaited(pushCommonPasswords());
  unawaited(initAuth().then((_) {
    syncPasswordBook();
    syncSavedNetworks();
  }));
  initSharing();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final neon = buildNeonTheme();
    return ValueListenableBuilder(
      valueListenable: language,
      builder: (_, _, _) => MaterialApp(
        title: 'wifiMaster',
        locale: Locale(languageCode),
        supportedLocales: [for (final l in languages.keys) Locale(l)],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: neon,
        darkTheme: neon,
        themeMode: ThemeMode.dark,
        home: const Gate(),
      ),
    );
  }
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

/// Phải đăng nhập mới dùng được app. Nơi chưa có đăng nhập Google (iOS) thì cho qua,
/// nếu không sẽ không ai vào được.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  @override
  void initState() {
    super.initState();
    authState.addListener(_changed);
  }

  @override
  void dispose() {
    authState.removeListener(_changed);
    super.dispose();
  }

  /// Đăng xuất hoặc hết phiên: đóng mọi trang, hộp thoại đang mở phía trên.
  void _changed() {
    if (authConfigured && !authState.value.signedIn) Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context); // vẽ lại khi đổi ngôn ngữ
    final s = authState.value;
    if (s.signedIn || !authConfigured) return const Home();
    return Scaffold(
      body: SafeArea(
        child: s.ready ? const SignInPrompt() : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _tab = 0;
  bool _mapOpened = false;
  Wifi? _mapTarget; // mạng cần chỉ đường khi mở tab Bản đồ
  int _mapTargetSeq = 0; // tăng mỗi lần yêu cầu chỉ đường, để MapPage nhận biết yêu cầu mới
  Status? _status;
  List<Wifi>? _wifis;
  StreamSubscription? _sub;
  int _seq = 0;
  Position? _here;
  Timer? _hereTimer;
  DateTime? _hereAt;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = Api.changes.listen((_) => _load());
    _init();
    // Đang xem bản đồ thì cập nhật chấm vị trí; ra nền thì thôi cho đỡ pin.
    _hereTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      final active = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (_tab == 2 && active) _updateHere(force: true);
    });
  }

  Future<void> _init() async {
    await _load();
    if (_status?.permission == false) {
      await Api.requestPermission();
      await _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final s = await Api.status();
      final w = await Api.list();
      if (mounted && seq == _seq) setState(() { _status = s; _wifis = w; _tab = s.tab ?? _tab; if (_tab == 2) _mapOpened = true; });
      unawaited(_updateHere());
    } on PlatformException catch (e) {
      if (mounted) toast(context, e.message != null ? tr(e.message!) : tr('Có lỗi xảy ra'));
    }
  }

  /// Vị trí của người dùng, để tính khoảng cách. Tối đa 30 giây một lần trừ khi [force].
  Future<void> _updateHere({bool force = false}) async {
    if (_locating || _status?.permission != true) return;
    final at = _hereAt;
    if (!force && at != null && DateTime.now().difference(at).inSeconds < 30) return;
    _locating = true;
    _hereAt = DateTime.now();
    try {
      final p = await Api.position();
      if (mounted && p != null) {
        setState(() => _here = p);
        unawaited(routes.update(p, _wifis ?? const []));
      }
    } on PlatformException {
      // Không có vị trí thì chỉ ẩn khoảng cách.
    } finally {
      _locating = false;
    }
  }

  Future<void> _refresh() async {
    await _load();
    await _updateHere(force: true);
  }

  /// Từ Lịch sử: chuyển sang tab Bản đồ và chỉ đường tới mạng [w].
  void _showOnMap(Wifi w) {
    setState(() {
      _mapTarget = w;
      _mapTargetSeq++;
      _tab = 2;
      _mapOpened = true;
    });
    _updateHere(force: true); // cần vị trí hiện tại để vẽ tuyến
  }

  Future<void> _grant() async {
    // Đã từ chối hẳn thì hệ thống không hỏi nữa: mở trang cài đặt của app.
    if (!await Api.requestPermission()) await Api.open('AppSettings');
    await _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      unawaited(syncSavedNetworks()); // kéo về mạng tài khoản có mà máy này thiếu
    } else if (state == AppLifecycleState.paused) {
      unawaited(backupSavedNetworks()); // ra nền: sao lưu các thay đổi mới nhất
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _hereTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context); // vẽ lại khi đổi ngôn ngữ
    final s = _status;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: NeonColors.cyan.withValues(alpha: 0.55)),
              boxShadow: neonGlow(NeonColors.cyan, blur: 10, alpha: 0.3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset('assets/logo.png', width: 28, height: 28),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'wifiMaster',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              shadows: [Shadow(color: NeonColors.cyan.withValues(alpha: 0.45), blurRadius: 10)],
            ),
          ),
          if (s?.ssid != null) ...[
            const SizedBox(width: 8),
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: NeonColors.green,
                shape: BoxShape.circle,
                boxShadow: neonGlow(NeonColors.green, blur: 8, alpha: 0.85),
              ),
            ),
          ],
        ]),
        actions: [
          const AccountButton(),
          IconButton(
            tooltip: tr('Cài đặt'),
            icon: const Icon(Icons.settings_outlined, color: NeonColors.textPrimary),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: NeonColors.cyan.withValues(alpha: 0.16)),
        ),
      ),
      body: Column(children: [
        if (s != null && !s.permission)
          _Notice(tr('Cần quyền vị trí chính xác để nhận biết Wi-Fi và lưu vị trí.'), tr('Cấp quyền'), _grant)
        else if (s != null && !s.locationOn)
          _Notice(tr('Hãy bật Vị trí trên máy để quét Wi-Fi và lưu vị trí.'), tr('Bật'), () => Api.open('LocationSettings'))
        else if (s != null && !s.wifiOn)
          _Notice(tr('Wi-Fi đang tắt.'), tr('Bật'), () => Api.open('WifiSettings')),
        Expanded(
          child: s == null || _wifis == null
              ? const Center(child: CircularProgressIndicator())
              : IndexedStack(index: _tab, children: [
                  HistoryPage(wifis: _wifis!, current: s.ssid, here: _here, onRefresh: _refresh, onShowOnMap: _showOnMap),
                  NearbyPage(status: s, wifis: _wifis!, active: _tab == 1),
                  // Chỉ tải bản đồ khi mở tới, để không gọi mạng vô ích.
                  if (_mapOpened)
                    MapPage(wifis: _wifis!, current: s.ssid, here: _here, target: _mapTarget, targetSeq: _mapTargetSeq)
                  else
                    const SizedBox(),
                ]),
        ),
      ]),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.2))),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() {
              _tab = i;
              if (i == 2) _mapOpened = true;
            });
            _updateHere(force: i == 2);
          },
          destinations: [
            NavigationDestination(icon: const Icon(Icons.history), label: tr('Lịch sử')),
            NavigationDestination(icon: const Icon(Icons.wifi_find_outlined), selectedIcon: const Icon(Icons.wifi_find), label: tr('Quanh đây')),
            NavigationDestination(icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map), label: tr('Bản đồ')),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text, action;
  final VoidCallback onTap;
  const _Notice(this.text, this.action, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: NeonColors.red.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NeonColors.red.withValues(alpha: 0.55)),
      ),
      child: Row(children: [
        const Icon(Icons.warning_amber_rounded, color: NeonColors.red, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: NeonColors.textPrimary, fontSize: 13))),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: NeonColors.cyan),
          child: Text(action),
        ),
      ]),
    );
  }
}
