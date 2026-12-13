import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'wifi.dart';

/// Điều khiển khung nhìn bản đồ.
abstract class MapHandle {
  Future<void> moveTo(Position p, double zoom);

  /// Đưa mọi điểm vào khung nhìn, chừa chỗ cho thanh phương tiện.
  Future<void> fit(List<Position> points);
}

/// Mọi thứ cần hiện trên bản đồ; tách khỏi MapLibre để test được.
@immutable
class MapView {
  final List<Wifi> points;
  final String? current;
  final Position? here;
  final Wifi? selected;
  final List<Position>? route;
  final ValueChanged<MapHandle> onReady;
  final ValueChanged<List<Wifi>> onSelect;
  final VoidCallback onEmptyTap;

  /// Bản đồ dừng di chuyển: vùng đang nhìn thấy.
  final ValueChanged<Area>? onArea;

  const MapView({
    required this.points,
    required this.current,
    required this.here,
    required this.selected,
    required this.route,
    required this.onReady,
    required this.onSelect,
    required this.onEmptyTap,
    this.onArea,
  });
}

/// Ghép assets/map/style.json với bảng màu trong assets/map/colors.json ("@tên" là một màu).
String buildStyle(String template, Map<String, dynamic> palette) => template.replaceAllMapped(
  RegExp(r'"@(\w+)"'),
  (m) => jsonEncode(palette[m[1]] ?? (throw StateError('missing colour ${m[1]}'))),
);

/// Màu ghim: free (xanh lá), pass (xanh dương), weak (đỏ: 3 báo mạng yếu),
/// wrong (vàng: có báo sai mật khẩu). Sai mật khẩu xếp trước vì không vào được hẳn.
enum PinKind { free, pass, weak, wrong }

PinKind pinKind(Wifi w) {
  final n = w.community;
  if (n != null && n.wrongPassword) return PinKind.wrong;
  if (n != null && n.weak) return PinKind.weak;
  final open = w.security == 'OPEN' || w.security == 'OWE' || (n != null && n.password.isEmpty);
  return open ? PinKind.free : PinKind.pass;
}

/// Có báo cáo "không tồn tại": ghim mờ, viền nét đứt.
bool pinFaded(Wifi w) => w.community?.maybeGone ?? false;

/// Tên ảnh ghim (vẽ sẵn trong [_WifiMapState._addImages]).
String pinIcon(Wifi w, {bool mine = false, bool selected = false}) =>
    '${selected ? 'sel' : 'pin'}-${pinKind(w).name}${pinFaded(w) ? '-gone' : ''}${mine ? '-mine' : ''}';

/// Dữ liệu các điểm cho nguồn "wifi" trong style; MapLibre tự gom cụm bằng mã native.
Map<String, dynamic> wifiGeoJson(List<Wifi> points, String? current) => {
  'type': 'FeatureCollection',
  'features': [
    for (final (i, w) in points.indexed)
      if ((current != null && w.ssid == current) case final mine)
        _point((lat: w.lat!, lng: w.lng!), {
          'i': i,
          'mine': mine ? 1 : 0,
          'shared': w.shared != null ? 1 : 0,
          'icon': pinIcon(w, mine: mine),
          // Thứ tự vẽ: mạng đang dùng trên cùng, ghim mờ dưới cùng.
          'z': mine ? 2 : (pinFaded(w) ? 0 : 1),
        }),
  ],
};

/// Chạm vào cụm thì phóng to hay mở danh sách? [splitZoom] là mức zoom mà cụm tách ra.
/// Các điểm sát nhau (chừng 30 m) thì phóng to cũng khó chạm trúng, nên mở danh sách luôn.
bool listInsteadOfZoom(int count, int splitZoom) => splitZoom > _maxZoom || (splitZoom >= 18 && count <= 30);

const _minZoom = 3.0, _maxZoom = 19.5;

Map<String, dynamic> _point(Position p, [Map<String, dynamic> properties = const {}]) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': 'Point', 'coordinates': [p.lng, p.lat]},
};

Map<String, dynamic> _collection(List<Map<String, dynamic>> features) =>
    {'type': 'FeatureCollection', 'features': features};

class WifiMap extends StatefulWidget {
  final MapView view;
  final double startZoom;
  const WifiMap(this.view, {super.key, this.startZoom = 15});
  @override
  State<WifiMap> createState() => _WifiMapState();
}

class _WifiMapState extends State<WifiMap> implements MapHandle {
  static Future<(String, Map<String, dynamic>)>? _files;

  MapLibreMapController? _map;
  String? _template;
  Map<String, dynamic>? _colors;
  Brightness? _brightness;
  String _style = '';
  int _styled = 0; // tăng mỗi lần style sẵn sàng; 0 = chưa
  bool _ready = false, _centered = false;
  DateTime _lastTap = DateTime(0);

  MapView get _v => widget.view;
  Map<String, dynamic> get _palette => _colors![_brightness == Brightness.dark ? 'dark' : 'light'] as Map<String, dynamic>;

  @override
  void initState() {
    super.initState();
    _centered = _v.here != null;
    _files ??= () async {
      // Tên chung, không gửi mã app cho máy chủ bản đồ.
      await setHttpHeaders({'User-Agent': 'WifiMapViewer/1.0'}).catchError((_) {});
      return (
        await rootBundle.loadString('assets/map/style.json'),
        jsonDecode(await rootBundle.loadString('assets/map/colors.json')) as Map<String, dynamic>,
      );
    }();
    _files!.then((f) {
      if (!mounted) return;
      setState(() {
        _template = f.$1;
        _colors = f.$2;
        _applyTheme();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = Theme.of(context).brightness;
    if (b == _brightness) return;
    _brightness = b;
    _applyTheme();
  }

  /// Đổi sáng/tối: MapLibre nạp style mới rồi gọi lại [_onStyle].
  void _applyTheme() {
    if (_template == null) return;
    _ready = false;
    _style = buildStyle(_template!, _palette);
  }

  @override
  void didUpdateWidget(WifiMap old) {
    super.didUpdateWidget(old);
    final o = old.view;
    if (!_samePoints(o, _v)) _pushWifi();
    if (o.here != _v.here) _pushHere();
    if (!identical(o.selected, _v.selected)) _pushSelected();
    if (!identical(o.route, _v.route)) _pushRoute();
    // Vị trí tới muộn: đưa bản đồ về chỗ người dùng một lần, nếu họ chưa tự kéo.
    final h = _v.here;
    if (h != null && !_centered && _map != null) {
      _centered = true;
      moveTo(h, 16);
    }
  }

  static bool _samePoints(MapView a, MapView b) {
    if (a.current != b.current) return false;
    if (identical(a.points, b.points)) return true;
    if (a.points.length != b.points.length) return false;
    for (var i = 0; i < a.points.length; i++) {
      final x = a.points[i], y = b.points[i];
      if (x.lat != y.lat || x.lng != y.lng || x.ssid != y.ssid) return false;
      if (pinIcon(x) != pinIcon(y)) return false; // báo cáo đổi màu / làm mờ ghim
    }
    return true;
  }

  Future<void> _onStyle() async {
    final map = _map;
    if (map == null) return;
    final seq = ++_styled;
    try {
      await _addImages(map);
    } on PlatformException catch (e) {
      debugPrint('map images: ${e.message}');
    }
    if (!mounted || seq != _styled) return;
    _ready = true;
    _pushWifi();
    _pushHere();
    _pushSelected();
    _pushRoute();
    unawaited(_reportArea());
  }

  /// Báo vùng đang nhìn thấy cho trang bản đồ (để tải Wi-Fi cộng đồng).
  Future<void> _reportArea() async {
    final map = _map, cb = _v.onArea;
    if (map == null || cb == null || !_ready) return;
    try {
      final b = await map.getVisibleRegion();
      if (!mounted) return;
      cb((s: b.southwest.latitude, w: b.southwest.longitude, n: b.northeast.latitude, e: b.northeast.longitude));
    } on PlatformException catch (e) {
      debugPrint('map region: ${e.message}');
    }
  }

  Future<void> _push(String source, Map<String, dynamic> data) async {
    if (!_ready) return; // style nạp xong sẽ đẩy lại tất cả
    try {
      await _map!.setGeoJsonSource(source, data);
    } on PlatformException catch (e) {
      debugPrint('map source $source: ${e.message}');
    }
  }

  void _pushWifi() => _push('wifi', wifiGeoJson(_v.points, _v.current));
  void _pushHere() => _push('here', _collection([if (_v.here case final h?) _point(h)]));
  void _pushSelected() =>
      _push('selected', _collection([
        if (_v.selected case final w?) _point((lat: w.lat!, lng: w.lng!), {'icon': pinIcon(w, selected: true)}),
      ]));
  void _pushRoute() => _push('route', _collection([
    if (_v.route case final r? when r.length > 1)
      {
        'type': 'Feature',
        'properties': const <String, dynamic>{},
        'geometry': {'type': 'LineString', 'coordinates': [for (final p in r) [p.lng, p.lat]]},
      },
  ]));

  @override
  Future<void> moveTo(Position p, double zoom) => _ease(CameraUpdate.newLatLngZoom(LatLng(p.lat, p.lng), zoom));

  @override
  Future<void> fit(List<Position> points) {
    var s = points.first.lat, n = s, w = points.first.lng, e = w;
    for (final p in points) {
      s = min(s, p.lat);
      n = max(n, p.lat);
      w = min(w, p.lng);
      e = max(e, p.lng);
    }
    // Hai điểm quá gần thì nới khung ra, kẻo phóng to tối đa.
    final dy = max(0.0, 0.0024 - (n - s)) / 2, dx = max(0.0, 0.0016 - (e - w)) / 2;
    return _ease(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(s - dy, w - dx), northeast: LatLng(n + dy, e + dx)),
      left: 48,
      right: 64,
      top: 72,
      bottom: 230,
    ));
  }

  Future<void> _ease(CameraUpdate u) async {
    try {
      await _map?.animateCamera(u, duration: const Duration(milliseconds: 500));
    } on PlatformException catch (e) {
      debugPrint('map camera: ${e.message}');
    }
  }

  Future<void> _onTap(Point<double> at, LatLng where) async {
    // Mỗi lần đổi style, plugin đăng ký thêm một bộ nghe chạm trên Android: bỏ lần trùng.
    final now = DateTime.now();
    if (now.difference(_lastTap).inMilliseconds < 80) return;
    _lastTap = now;
    final map = _map;
    if (map == null || !_ready) return;
    try {
      final hits = await map.queryRenderedFeaturesInRect(
        Rect.fromCenter(center: Offset(at.x, at.y), width: 24, height: 24),
        ['wifi-cluster', 'wifi-pin', 'selected'],
        null,
      );
      if (!mounted) return;
      Position pos(dynamic f) {
        final c = f['geometry']['coordinates'] as List;
        return (lat: (c[1] as num).toDouble(), lng: (c[0] as num).toDouble());
      }

      final tap = (lat: where.latitude, lng: where.longitude);
      hits.sort((a, b) => distanceMeters(pos(a), tap).compareTo(distanceMeters(pos(b), tap)));
      for (final f in hits) {
        final p = f['properties'] as Map;
        if (p['cluster_id'] case final num id) {
          _centered = true;
          final zoom = await map.getClusterExpansionZoom('wifi', id.toInt());
          final count = (p['point_count'] as num).toInt();
          if (!listInsteadOfZoom(count, zoom)) {
            await moveTo(pos(f), min(zoom + 0.4, _maxZoom));
            return;
          }
          final points = _v.points;
          final leaves = await map.getClusterLeaves('wifi', id.toInt(), limit: count);
          if (!mounted || !identical(points, _v.points)) return; // dữ liệu vừa đổi, số thứ tự không còn đúng
          _v.onSelect([
            for (final l in leaves)
              if ((l['properties'] as Map)['i'] case final num i) points[i.toInt()],
          ]);
          return;
        }
        if (p['i'] case final num i when i < _v.points.length) {
          _centered = true;
          _v.onSelect([_v.points[i.toInt()]]);
          return;
        }
      }
      if (hits.isEmpty) _v.onEmptyTap();
    } on PlatformException catch (e) {
      debugPrint('map tap: ${e.message}');
    }
  }

  // Ảnh ghim vẽ một lần mỗi style; sau đó GPU dùng lại cho mọi điểm.
  Future<void> _addImages(MapLibreMapController map) async {
    Color color(String k) => Color(0xFF000000 | int.parse((_palette[k] as String).substring(1), radix: 16));
    final cluster = color('wifiCluster'), ring = color('wifiSelected');
    const dark = Color(0xFF1F2937);
    final images = <(String, Size, void Function(Canvas))>[
      ('bubble', const Size(34, 34), (c) => _bubble(c, cluster)),
      ('bubble-mine', const Size(34, 34), (c) => _bubble(c, cluster, ring: ring)),
    ];
    for (final k in PinKind.values) {
      final fill = color(switch (k) {
        PinKind.free => 'wifiFree',
        PinKind.pass => 'wifiPass',
        PinKind.weak => 'wifiWeak',
        PinKind.wrong => 'wifiWrong',
      });
      final icon = k == PinKind.wrong ? dark : Colors.white; // chữ trắng khó đọc trên nền vàng
      for (final gone in [false, true]) {
        final g = gone ? '-gone' : '';
        images.addAll([
          ('pin-${k.name}$g', const Size(26, 32), (c) => _pin(c, 26, 32, fill, icon, gone: gone)),
          ('pin-${k.name}$g-mine', const Size(30, 37), (c) => _pin(c, 30, 37, fill, icon, gone: gone, badge: ring)),
          ('sel-${k.name}$g', const Size(40, 50), (c) => _pin(c, 40, 50, fill, icon, gone: gone, badge: ring)),
        ]);
      }
    }
    for (final (name, size, paint) in images) {
      const scale = 3.0;
      final rec = ui.PictureRecorder();
      paint(Canvas(rec)..scale(scale));
      final pic = rec.endRecording();
      final img = await pic.toImage((size.width * scale).round(), (size.height * scale).round());
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      pic.dispose();
      img.dispose();
      await map.addImage(name, png!.buffer.asUint8List(), false, scale);
    }
  }

  /// [gone]: mờ + viền nét đứt. [badge]: chấm nhỏ góc trên (mạng đang dùng / đang chọn).
  static void _pin(Canvas canvas, double w, double h, Color fill, Color icon, {bool gone = false, Color? badge}) {
    final c = Offset(w / 2, w / 2);
    Path shape(double r, double tip) => Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      Path()
        ..moveTo(c.dx - r * .62, c.dy + r * .78)
        ..lineTo(c.dx + r * .62, c.dy + r * .78)
        ..lineTo(c.dx, tip)
        ..close(),
    );
    if (gone) {
      final outline = shape(w / 2 - 1.2, h - 1.5);
      canvas.drawPath(outline, Paint()..color = Colors.white.withValues(alpha: .55));
      canvas.drawPath(outline, Paint()..color = fill.withValues(alpha: .35));
      canvas.drawPath(
        _dashed(outline, 3, 2.2),
        Paint()
          ..color = fill
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawPath(shape(w / 2 - .5, h), Paint()..color = Colors.white);
      canvas.drawPath(shape(w / 2 - 2.2, h - 3), Paint()..color = fill);
    }
    final t = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(Icons.wifi_rounded.codePoint),
        style: TextStyle(
          fontFamily: Icons.wifi_rounded.fontFamily,
          fontSize: w * .56,
          color: gone ? fill.withValues(alpha: .8) : icon,
        ),
      ),
    )..layout();
    t.paint(canvas, c - Offset(t.width / 2, t.height / 2));
    t.dispose();
    if (badge != null) {
      final b = Offset(w - w * .17, w * .17), r = w * .14;
      canvas.drawCircle(b, r + 1.3, Paint()..color = Colors.white);
      canvas.drawCircle(b, r, Paint()..color = badge);
    }
  }

  /// Đường nét đứt dọc theo [p]: [on] dài nét, [off] dài khoảng hở.
  static Path _dashed(Path p, double on, double off) {
    final out = Path();
    for (final m in p.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += on + off) {
        out.addPath(m.extractPath(d, min(d + on, m.length)), Offset.zero);
      }
    }
    return out;
  }

  static void _bubble(Canvas canvas, Color fill, {Color? ring}) {
    const c = Offset(17, 17);
    canvas.drawCircle(c, 17, Paint()..color = (ring ?? fill).withValues(alpha: ring == null ? .22 : .9));
    canvas.drawCircle(c, 14, Paint()..color = Colors.white);
    canvas.drawCircle(c, 12.5, Paint()..color = fill);
  }

  @override
  Widget build(BuildContext context) {
    if (_style.isEmpty) return const SizedBox.expand();
    final start = _v.here ??
        (_v.points.isEmpty ? null : (lat: _v.points.first.lat!, lng: _v.points.first.lng!));
    return MapLibreMap(
      styleString: _style,
      initialCameraPosition: CameraPosition(
        target: start == null ? const LatLng(16, 107.8) : LatLng(start.lat, start.lng),
        zoom: start == null ? 5 : widget.startZoom,
      ),
      minMaxZoomPreference: const MinMaxZoomPreference(_minZoom, _maxZoom),
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      dragEnabled: false, // không kéo thả ghim: bớt bộ nghe chạm trên Android
      attributionEnabled: false, // ghi nguồn bằng dòng chữ nhỏ trong MapPage
      onMapCreated: (c) {
        _map = c;
        _v.onReady(this);
      },
      onStyleLoadedCallback: _onStyle,
      onCameraMoveStarted: (r) {
        if (r == CameraMoveReason.gesture) _centered = true;
      },
      onMapClick: _onTap,
      trackCameraPosition: true,
      onCameraIdle: () => unawaited(_reportArea()),
    );
  }
}
