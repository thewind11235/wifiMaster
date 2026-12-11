import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'wifi.dart';

typedef RouteLeg = ({double meters, bool foot});

/// Cách di chuyển; [costing] là tên trong Valhalla. Xe máy dùng motor_scooter chứ không phải motorcycle,
/// vì ở Việt Nam xe máy không được lên cao tốc.
enum TravelMode {
  foot('pedestrian'),
  motorbike('motor_scooter'),
  car('auto');

  const TravelMode(this.costing);
  final String costing;
}

/// Một tuyến đường cụ thể để vẽ lên bản đồ.
typedef RoutePath = ({List<Position> points, double meters, double seconds, TravelMode mode});

/// Giải mã "polyline6" của Valhalla.
List<Position> decodePolyline6(String s) {
  final out = <Position>[];
  var i = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, v = 0, b = 0;
    do {
      b = s.codeUnitAt(i++) - 63;
      v |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return v.isOdd ? -(v >> 1) - 1 : v >> 1;
  }

  while (i < s.length) {
    lat += next();
    lng += next();
    out.add((lat: lat / 1e6, lng: lng / 1e6));
  }
  return out;
}

/// Quãng đường đi thật, từ dịch vụ chỉ đường của OpenStreetMap (OSRM do FOSSGIS vận hành).
/// Gửi đi toạ độ của người dùng và của các Wi-Fi; không gửi tên mạng hay mật khẩu.
/// Máy chủ miễn phí: tối đa 1 yêu cầu/giây, nên hỏi gộp nhiều điểm và chỉ hỏi lại khi đã di chuyển.
class Routes extends ChangeNotifier {
  Routes({http.Client? client, this.gap = const Duration(milliseconds: 1200)}) : client = client ?? http.Client();

  static const _host = 'routing.openstreetmap.de';

  /// Gần hơn mức này thì tính đường đi bộ: đi xe vướng đường một chiều, số ra xa vô lý.
  static const footWithin = 1500.0;
  static const _moved = 100.0, _batch = 80, _maxBatches = 3;

  final http.Client client;
  final Duration gap;
  final _legs = <String, RouteLeg?>{}; // null: đã hỏi nhưng không có đường
  Position? _origin;
  DateTime? _retryAt;
  bool _busy = false;

  static String _key(Wifi w) => '${w.lat!.toStringAsFixed(5)},${w.lng!.toStringAsFixed(5)}';
  static Position _pos(Wifi w) => (lat: w.lat!, lng: w.lng!);

  RouteLeg? of(Wifi w) => _legs[_key(w)];

  Future<void> update(Position here, List<Wifi> wifis) async {
    if (_busy || (_retryAt?.isAfter(DateTime.now()) ?? false)) return;
    // Di chuyển đủ xa thì hỏi lại tất cả; số cũ vẫn hiện cho tới khi có số mới.
    final moved = _origin == null || distanceMeters(_origin!, here) > _moved;
    final todo = <String, (Wifi, double)>{
      for (final w in wifis)
        if (w.hasLocation && (moved || !_legs.containsKey(_key(w)))) _key(w): (w, distanceMeters(here, _pos(w))),
    };
    if (todo.isEmpty) return;
    _busy = true;
    try {
      final near = todo.values.toList()..sort((a, b) => a.$2.compareTo(b.$2));
      final foot = [for (final t in near) if (t.$2 <= footWithin) t];
      final car = [for (final t in near) if (t.$2 > footWithin) t];
      var sent = 0;
      for (final (list, isFoot) in [(foot, true), (car, false)]) {
        for (var i = 0; i < list.length && sent < _maxBatches; i += _batch) {
          if (sent++ > 0) await Future<void>.delayed(gap);
          await _ask(here, list.skip(i).take(_batch).toList(), isFoot);
          notifyListeners();
        }
      }
      _origin = here;
    } catch (e) {
      // Mất mạng hoặc máy chủ bận: giao diện tạm hiện đường chim bay, một phút sau thử lại.
      _retryAt = DateTime.now().add(const Duration(minutes: 1));
      if (moved && _origin != null) _legs.clear(); // số cũ tính từ chỗ khác, không còn đúng
      notifyListeners();
    } finally {
      _busy = false;
    }
  }

  final _paths = <String, RoutePath>{};
  DateTime? _nextSlot;

  /// Tuyến đường từ [here] tới [w]; null nếu không có đường. Ném lỗi nếu không gọi được máy chủ.
  /// Chỉ gọi khi người dùng chạm vào một điểm. [wanted] trả false thì bỏ lượt (người dùng đã chọn điểm khác).
  Future<RoutePath?> path(Position here, Wifi w, TravelMode mode, {bool Function()? wanted}) async {
    final key = '${mode.name}:${here.lat.toStringAsFixed(4)},${here.lng.toStringAsFixed(4)}>${_key(w)}';
    final cached = _paths[key];
    if (cached != null) return cached;
    // Máy chủ miễn phí: giãn cách các yêu cầu.
    final now = DateTime.now();
    final slot = _nextSlot != null && _nextSlot!.isAfter(now) ? _nextSlot! : now;
    _nextSlot = slot.add(gap);
    if (slot.isAfter(now)) await Future<void>.delayed(slot.difference(now));
    if (wanted != null && !wanted()) return null;

    final straight = distanceMeters(here, _pos(w));
    final res = await client.get(
      Uri.https('valhalla1.openstreetmap.de', '/route', {
        'json': jsonEncode({
          'locations': [for (final p in [here, _pos(w)]) {'lat': p.lat, 'lon': p.lng}],
          'costing': mode.costing,
          'units': 'kilometers',
          'directions_type': 'none',
        }),
      }),
      headers: {'User-Agent': 'WifiMapViewer/1.0'},
    ).timeout(const Duration(seconds: 15));
    if (res.statusCode == 400) return null; // Valhalla: không có đường, hoặc quá xa cho cách đi này
    if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
    final trip = jsonDecode(res.body)['trip'] as Map;
    final meters = (trip['summary']['length'] as num) * 1000.0;
    final RoutePath p = (
      points: [for (final leg in trip['legs'] as List) ...decodePolyline6(leg['shape'] as String)],
      meters: meters < straight ? straight : meters,
      seconds: (trip['summary']['time'] as num).toDouble(),
      mode: mode,
    );
    if (_paths.length >= 60) _paths.remove(_paths.keys.first);
    _paths[key] = p;
    // Để thẻ Wi-Fi trong lịch sử hiện cùng con số.
    if (mode == (straight <= footWithin ? TravelMode.foot : TravelMode.car)) {
      _legs[_key(w)] = (meters: p.meters, foot: mode == TravelMode.foot);
      notifyListeners();
    }
    return p;
  }

  Future<void> _ask(Position here, List<(Wifi, double)> to, bool foot) async {
    final points = [here, for (final t in to) _pos(t.$1)]
        .map((p) => '${p.lng.toStringAsFixed(5)},${p.lat.toStringAsFixed(5)}').join(';');
    final res = await client.get(
      Uri.parse('https://$_host/routed-${foot ? 'foot' : 'car'}/table/v1/driving/$points'
          '?sources=0&annotations=distance&generate_hints=false'),
      headers: {'User-Agent': 'WifiMapViewer/1.0'},
    ).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
    final row = (jsonDecode(res.body)['distances'] as List).first as List;
    for (final (i, (w, straight)) in to.indexed) {
      final d = (row[i + 1] as num?)?.toDouble();
      // OSRM kéo điểm về đường gần nhất nên có thể ra ngắn hơn cả đường thẳng.
      _legs[_key(w)] = d == null ? null : (meters: d < straight ? straight : d, foot: foot);
    }
  }
}

/// Thay được trong test.
Routes routes = Routes();
