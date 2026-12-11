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
import 'password_book.dart';
import 'routes.dart';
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
  unawaited(initAuth().then((_) => syncPasswordBook()));
  initSharing();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E8C86), brightness: b),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: language, builder: (_, _, _) => MaterialApp(
    title: 'wifiMaster',
    locale: Locale(languageCode),
    supportedLocales: [for (final l in languages.keys) Locale(l)],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: const Gate(),
  ));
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
    if (state == AppLifecycleState.resumed) _load();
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
          Image.asset('assets/logo.png', width: 32, height: 32),
          const SizedBox(width: 10),
          const Text('wifiMaster', style: TextStyle(fontWeight: FontWeight.w700)),
        ]),
        actions: [
          const AccountButton(),
          IconButton(
            tooltip: tr('Cài đặt'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
          ),
        ],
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
      bottomNavigationBar: NavigationBar(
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
    );
  }
}

class _Notice extends StatelessWidget {
  final String text, action;
  final VoidCallback onTap;
  const _Notice(this.text, this.action, this.onTap);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      color: c.errorContainer,
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(children: [
        Expanded(child: Text(text, style: TextStyle(color: c.onErrorContainer))),
        TextButton(onPressed: onTap, child: Text(action)),
      ]),
    );
  }
}
