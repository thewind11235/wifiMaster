// App demo bản đồ với Wi-Fi giả, cài cạnh app thật (mã app riêng, không đụng dữ liệu):
//   flutter build apk --release --target-platform android-arm64 -t tool/map_demo.dart --android-project-arg demo=true
import 'package:flutter/material.dart';
import 'package:wifi_master/l10n.dart';
import 'package:wifi_master/backend.dart';
import 'package:wifi_master/map_page.dart';
import 'package:wifi_master/sharing.dart';
import 'package:wifi_master/wifi.dart';
import 'package:wifi_master/wifi_map.dart';

import 'fake_wifi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  language.value = 'vi';
  const count = int.fromEnvironment('COUNT', defaultValue: 5000);
  final wifis = [
    ...fake(count),
    // Ba Wi-Fi sát nhau, cách chỗ đứng chừng 200 m.
    for (final (i, s) in ['Quán Cà Phê', 'Quán Cà Phê 5G', 'Cà Phê tầng 2'].indexed)
      Wifi.from({
        'ssid': s, 'security': 'WPA2', 'hasPassword': true, 'lat': 21.0282 + i * 0.00002, 'lng': 105.8300,
        'located': DateTime.now().millisecondsSinceEpoch,
      }),
  ];
  // Mạng cộng đồng giả (ghim màu tím), quanh chỗ đứng.
  community.value = [
    for (final (i, s) in ['Cafe Cong Dong', 'Thu vien', 'Tiem banh'].indexed)
      SharedNetwork(
        id: i + 1, ssid: s, password: 'demo${i}pass', security: 'WPA2',
        lat: 21.0270 - i * 0.0006, lng: 105.8290 + i * 0.0007,
        successCount: i + 1, updatedAt: DateTime.now(), mine: false,
      ),
  ];
  // Mật khẩu giả để thử mã QR.
  await Api.setPassword('Quán Cà Phê', 'demo;12345');
  ThemeData theme(Brightness b) =>
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E8C86), brightness: b));
  final mode = ValueNotifier(ThemeMode.system);
  runApp(ValueListenableBuilder(valueListenable: mode, builder: (_, m, _) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    themeMode: m,
    home: Scaffold(
      appBar: AppBar(title: const Text('Demo: $count Wi-Fi giả'), actions: [
        Builder(builder: (c) {
          final dark = Theme.of(c).brightness == Brightness.dark;
          return IconButton(
            tooltip: 'Sáng / tối',
            icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => mode.value = dark ? ThemeMode.light : ThemeMode.dark,
          );
        }),
      ]),
      body: SafeArea(
        top: false,
        child: MapPage(wifis: wifis, current: 'Fake 3', here: (lat: 21.03, lng: 105.83), map: (v) => WifiMap(v, startZoom: 11)),
      ),
    ),
  )));
}
