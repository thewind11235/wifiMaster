import 'dart:math';

import 'package:wifi_master/wifi.dart';

/// Wi-Fi giả quanh Hà Nội, chỉ nằm trong bộ nhớ.
List<Wifi> fake(int n) {
  final r = Random(7);
  double g() => sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
  // 60 khu đông rải quanh Hà Nội, cộng 20% rải rác: giống thực tế hơn rải đều.
  final hubs = [for (var i = 0; i < 60; i++) (21.03 + g() * 0.05, 105.83 + g() * 0.06)];
  return [
    for (var i = 0; i < n; i++)
      () {
        final h = hubs[r.nextInt(hubs.length)];
        final s = r.nextDouble() < 0.2 ? 0.08 : 0.003;
        return Wifi.from({
          'ssid': 'Fake $i', 'security': 'WPA2', 'hasPassword': true, 'lat': h.$1 + g() * s, 'lng': h.$2 + g() * s,
          'located': DateTime.now().millisecondsSinceEpoch,
        });
      }(),
  ];
}
