import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'l10n.dart';
import 'wifi.dart';

/// Địa chỉ của một điểm, từ Nominatim (OpenStreetMap). Dịch vụ tra địa chỉ của nhiều máy Android
/// chỉ biết tới cấp thành phố. Chỉ gửi đi toạ độ, và chỉ khi người dùng chạm vào một điểm.
class Places {
  Places({http.Client? client, this.gap = const Duration(milliseconds: 1200)}) : client = client ?? http.Client();

  final http.Client client;
  final Duration gap; // máy chủ cho tối đa 1 yêu cầu/giây
  final _cache = <String, String>{};
  DateTime? _nextSlot;

  static String _key(Wifi w) => '$languageCode:${w.lat!.toStringAsFixed(5)},${w.lng!.toStringAsFixed(5)}';

  /// Đã có sẵn địa chỉ tới tên đường, không cần tra.
  static bool detailed(String? address) => address != null && address.split(',').length >= 4;

  /// Địa chỉ tốt nhất đang biết.
  String? of(Wifi w) {
    if (detailed(w.address)) return w.address;
    return (w.hasLocation ? _cache[_key(w)] : null) ?? w.address;
  }

  /// Tra địa chỉ; ném lỗi nếu không gọi được máy chủ. [wanted] trả false thì bỏ lượt.
  Future<String?> find(Wifi w, {bool Function()? wanted}) async {
    final key = _key(w);
    if (_cache[key] case final a?) return a;
    final now = DateTime.now();
    final slot = _nextSlot != null && _nextSlot!.isAfter(now) ? _nextSlot! : now;
    _nextSlot = slot.add(gap);
    if (slot.isAfter(now)) await Future<void>.delayed(slot.difference(now));
    if (wanted != null && !wanted()) return null;
    final res = await client.get(
      Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': w.lat!.toStringAsFixed(5),
        'lon': w.lng!.toStringAsFixed(5),
        'format': 'jsonv2',
        'zoom': '18',
        'accept-language': languageCode,
      }),
      headers: {'User-Agent': 'WifiMapViewer/1.0'},
    ).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
    final m = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['address'];
    final road = m is Map ? m['road'] : null;
    if (m is! Map || road == null) return null;
    String? first(List<String> keys) => keys.map((k) => m[k] as String?).nonNulls.firstOrNull;
    final text = <String>{
      [?m['house_number'], road].join(' '),
      ?first(['suburb', 'quarter', 'village', 'town', 'city_district']),
      ?first(['city', 'province', 'state', 'county']),
    }.join(', ');
    if (_cache.length >= 200) _cache.remove(_cache.keys.first);
    // Số nhà là của toà nhà gần điểm đó nhất, nên chỉ nói là "gần".
    return _cache[key] = tr('Gần {0}', [text]);
  }
}

/// Thay được trong test.
Places places = Places();
