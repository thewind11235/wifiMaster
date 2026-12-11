// Tự chạy qua các trạng thái của bản đồ (cụm, ghim, tuyến đường, sáng/tối) để chụp kiểm tra trên iPhone:
//   flutter build ios --release -t tool/map_check.dart
// Cùng mã app với app thật trên iOS: xong nhớ cài lại bản chính.
import 'package:flutter/material.dart';
import 'package:wifi_master/l10n.dart';
import 'package:wifi_master/map_page.dart';
import 'package:wifi_master/wifi.dart';
import 'package:wifi_master/wifi_map.dart';

import 'fake_wifi.dart';

Future<void> main() async {
  language.value = 'vi';
  final wifis = fake(5000);
  const here = (lat: 21.03, lng: 105.83);
  final mode = ValueNotifier(ThemeMode.light);
  late MapView view;
  ThemeData theme(Brightness b) =>
      ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E8C86), brightness: b));
  runApp(ValueListenableBuilder(valueListenable: mode, builder: (_, m, _) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    themeMode: m,
    home: Scaffold(
      appBar: AppBar(title: const Text('Demo: 5000 Wi-Fi giả')),
      body: SafeArea(top: false, child: MapPage(wifis: wifis, current: 'Fake 3', here: here, map: (v) {
        view = v;
        return WifiMap(v, startZoom: 12);
      })),
    ),
  )));
  await Future<void>.delayed(const Duration(seconds: 12));
  view.onSelect([wifis.firstWhere((w) => distanceMeters(here, (lat: w.lat!, lng: w.lng!)) > 3000)]); // 12s
  await Future<void>.delayed(const Duration(seconds: 13));
  mode.value = ThemeMode.dark; // 25s
}
