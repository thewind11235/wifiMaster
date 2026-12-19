import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wifi_master/account.dart';
import 'package:wifi_master/auth.dart';
import 'package:wifi_master/backend.dart';
import 'package:wifi_master/dev_page.dart';
import 'package:wifi_master/history_page.dart';
import 'package:wifi_master/l10n.dart';
import 'package:wifi_master/main.dart';
import 'package:wifi_master/map_page.dart';
import 'package:wifi_master/nearby_page.dart';
import 'package:wifi_master/password_book.dart';
import 'package:wifi_master/passwords_page.dart';
import 'package:wifi_master/places.dart';
import 'package:wifi_master/routes.dart';
import 'package:wifi_master/scan_page.dart';
import 'package:wifi_master/share_page.dart';
import 'package:wifi_master/sharing.dart';
import 'package:wifi_master/wifi.dart';
import 'package:wifi_master/wifi_map.dart';
import 'package:wifi_master/wifi_qr.dart';

/// Bản đồ giả: giữ lại những gì MapPage muốn hiện.
class FakeMap implements MapHandle {
  late MapView view;
  final fits = <int>[];
  Widget call(MapView v) {
    view = v;
    v.onReady(this);
    return const SizedBox.expand();
  }

  @override
  Future<void> moveTo(Position p, double zoom) async {}
  @override
  Future<void> fit(List<Position> points) async => fits.add(points.length);
}

void main() {
  setUp(() {
    language.value = 'vi';
    authState.value = const AuthState(user: AuthUser(id: 1, displayName: 'An'), ready: true);
    routes = Routes(gap: Duration.zero, client: MockClient((_) async => http.Response('', 503)));
    places = Places(gap: Duration.zero, client: MockClient((_) async => http.Response('', 503)));
  });

  testWidgets('lịch sử: ẩn/hiện, chép tên và mật khẩu riêng', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    String? clip;
    m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'status' => {'platform': 'android', 'ssid': 'Nha', 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
      'list' => [
        {'ssid': 'Quan', 'security': 'OPEN', 'hasPassword': false},
        {'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true, 'lat': 10.5, 'lng': 106.5},
      ],
      'position' => {'lat': 10.51, 'lng': 106.5},
      'password' => 'matkhau123',
      _ => null,
    });
    m.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    m.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') clip = (c.arguments as Map)['text'];
      return null;
    });
    await t.pumpWidget(const App());
    await t.pumpAndSettle();
    expect(find.text('Cách bạn 1,1 km (đường chim bay)'), findsOneWidget);
    expect(find.text('matkhau123'), findsNothing);
    await t.tap(find.byTooltip('Hiện mật khẩu'));
    await t.pumpAndSettle();
    expect(find.text('matkhau123'), findsOneWidget);
    await t.tap(find.byTooltip('Chép tên').first); // mạng đang kết nối lên đầu
    await t.pump();
    expect(clip, 'Nha');
    await t.tap(find.byTooltip('Chép mật khẩu'));
    await t.pump();
    expect(clip, 'matkhau123');
    await t.pumpAndSettle(const Duration(seconds: 3));
    await t.enterText(find.byType(TextField), 'quan');
    await t.pump();
    expect(find.text('Nha'), findsNothing);
  });

  test('đồng bộ: thêm, bỏ, giữ mạng đang kết nối', () {
    final app = [for (final s in ['A', 'B', 'C']) Wifi.from({'ssid': s})];
    final p = syncPlan(app, {'A': 'WPA2', 'D': 'OPEN'}, 'C');
    expect(p.add, {'D': 'OPEN'});
    expect(p.remove, ['B']);
  });

  testWidgets('lịch sử: không còn nút đồng bộ Wi-Fi từ máy (mạng nạp vào không có vị trí)', (t) async {
    await t.pumpWidget(MaterialApp(theme: ThemeData(platform: TargetPlatform.android), home: Scaffold(body:
        HistoryPage(wifis: const [], current: null, here: null, onRefresh: () async {}))));
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
  });

  for (final answer in ['ok', 'failed', 'settings']) {
    testWidgets('quên mạng: $answer', (t) async {
      final calls = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
        calls.add(c.method);
        return c.method == 'forget' ? answer : null;
      });
      final w = Wifi.from({'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true});
      Widget app(TargetPlatform p) => MaterialApp(key: ValueKey(p), theme: ThemeData(platform: p), home: Scaffold(body: WifiCard(wifi: w, connected: false)));
      await t.pumpWidget(app(TargetPlatform.android));
      await t.tap(find.byType(PopupMenuButton<VoidCallback>));
      await t.pumpAndSettle();
      expect(find.text('Quên mạng này'), findsNothing); // Android không cho app quên mạng
      expect(find.text('Xoá khỏi lịch sử'), findsOneWidget);
      await t.tapAt(const Offset(5, 500));
      await t.pumpAndSettle();
      await t.pumpWidget(app(TargetPlatform.iOS));
      await t.tap(find.byType(PopupMenuButton<VoidCallback>));
      await t.pumpAndSettle();
      await t.tap(find.text('Quên mạng này'));
      await t.pumpAndSettle();
      expect(calls, isEmpty); // còn chờ xác nhận
      await t.tap(find.text('Quên'));
      await t.pumpAndSettle();
      if (answer == 'settings') {
        expect(calls, ['forget']);
        await t.tap(find.text('Mở Cài đặt'));
        await t.pumpAndSettle();
      }
      expect(calls, ['forget', if (answer == 'settings') 'openWifiSettings', if (answer != 'failed') 'delete']);
      await t.pumpAndSettle(const Duration(seconds: 3));
    });
  }

  for (final (dark, xiaomi) in [(true, true), (false, true), (true, false)]) {
    testWidgets('bảng lỗi màu: dark=$dark xiaomi=$xiaomi', (t) async {
      final m = t.binding.defaultBinaryMessenger;
      final calls = <String>[];
      t.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
      m.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
      m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
        calls.add(c.method);
        return switch (c.method) {
          'status' => {'platform': 'android', 'ssid': null, 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true, 'xiaomi': xiaomi},
          'list' => [],
          'scan' => [{'ssid': 'Quan', 'security': 'OPEN', 'level': 4}],
          'connect' => 'manual', // không tự vào được -> rơi sang bảng xác nhận của hệ thống
          'connectSystem' => 'cancelled',
          _ => null,
        };
      });
      await t.pumpWidget(const App());
      await t.pumpAndSettle();
      await t.tap(find.text('Quanh đây'));
      await t.pumpAndSettle();
      await t.tap(find.text('Quan'));
      await t.pumpAndSettle();
      final warned = dark && xiaomi;
      // Kết nối thẳng không có bảng hệ thống; bảng cảnh báo chỉ hiện khi phải nhờ hệ thống.
      expect(find.byType(DarkPanelDialog), warned ? findsOneWidget : findsNothing);
      expect(calls.contains('connect'), true);
      expect(calls.contains('connectSystem'), !warned);
      if (warned) {
        await t.tap(find.text('Mở Cài đặt Wi-Fi'));
        await t.pumpAndSettle();
        expect(calls, contains('openWifiSettings'));
        expect(calls, isNot(contains('connectSystem')));
      }
    });
  }

  test('chia sẻ: chỉ mạng đã kết nối, có vị trí, không phải doanh nghiệp', () {
    Wifi w(Map m) => Wifi.from({'ssid': 'A', 'hasPassword': true, 'connected': 1, 'lat': 21.0, 'lng': 105.8, ...m});
    expect(canShare(w({'security': 'WPA2'})), true);
    expect(canShare(w({'security': 'OPEN', 'hasPassword': false})), true);
    expect(canShare(w({'security': 'EAP'})), false);
    expect(canShare(w({'security': 'WPA2', 'lat': null})), false);
    expect(canShare(w({'security': 'WPA2', 'connected': null})), false);
    expect(canShare(w({'security': 'WPA2', 'hasPassword': false})), false);
  });

  test('backend: gửi mạng chia sẻ kèm token, đọc kết quả, báo 401', () async {
    late http.Request sent;
    final api = BackendApi(MockClient((r) async {
      sent = r;
      if (r.headers['authorization'] != 'Bearer good') return http.Response('{"error":"unauthorized"}', 401);
      return http.Response(
        jsonEncode({
          'id': 7, 'ssid': 'Cafe', 'password': 'pass1234', 'security': 'WPA2',
          'lat': 21.0, 'lng': 105.8, 'successCount': 2, 'updatedAt': '2026-12-11T00:00:00.000Z', 'mine': true,
        }),
        201,
      );
    }));
    final n = await api.share('good', ssid: 'Cafe', password: 'pass1234', security: 'WPA2', lat: 21.0, lng: 105.8);
    expect(sent.url.path, '/api/networks');
    expect(jsonDecode(sent.body), {'ssid': 'Cafe', 'password': 'pass1234', 'security': 'WPA2', 'lat': 21.0, 'lng': 105.8});
    expect((n.id, n.successCount, n.mine), (7, 2, true));
    expect(
      () => api.share('bad', ssid: 'Cafe', password: 'pass1234', security: 'WPA2', lat: 21.0, lng: 105.8),
      throwsA(isA<BackendException>().having((e) => e.unauthorized, 'unauthorized', true)),
    );
  });

  test('khoảng cách', () {
    // Hà Nội - TP.HCM theo đường chim bay khoảng 1.140 km.
    final m = distanceMeters((lat: 21.0285, lng: 105.8542), (lat: 10.7769, lng: 106.7009));
    expect(m, closeTo(1143000, 8000));
    expect(distanceLabel(5, (meters: 900, foot: true)), 'Ngay tại đây');
    expect(distanceLabel(347, null), 'Cách bạn 350 m (đường chim bay)');
    expect(distanceLabel(347, (meters: 512, foot: true)), 'Đi bộ 510 m');
    expect(distanceLabel(5000, (meters: 7230, foot: false)), 'Đi xe 7,2 km');
    expect(distanceLabel(1143000, (meters: 1650400, foot: false)), 'Đi xe 1650 km');
  });

  test('quãng đường OSM: gộp yêu cầu, gần đi bộ xa đi xe, chỉ hỏi lại khi di chuyển', () async {
    final urls = <Uri>[];
    var fail = false;
    final rt = Routes(gap: Duration.zero, client: MockClient((q) async {
      urls.add(q.url);
      if (fail) return http.Response('busy', 429);
      final n = q.url.pathSegments.last.split(';').length;
      return http.Response(jsonEncode({'distances': [[0, for (var i = 1; i < n; i++) i == 2 ? null : 4000]]}), 200);
    }));
    Wifi w(String s, double lat) => Wifi.from({'ssid': s, 'lat': lat, 'lng': 105.8, 'hasPassword': true});
    const here = (lat: 21.0, lng: 105.8);
    final gan = w('Gan', 21.005), xa = w('Xa', 21.03), khongDuong = w('Dao', 21.05);
    final all = [gan, xa, khongDuong, Wifi.from({'ssid': 'Chua co vi tri'})];
    await rt.update(here, all);
    expect(urls.length, 2);
    expect(urls[0].path, contains('/routed-foot/table/v1/driving/105.80000,21.00000;105.80000,21.00500'));
    expect(urls[1].path, contains('/routed-car/'));
    expect(urls.join(), isNot(contains('Gan'))); // không lộ tên mạng
    expect(rt.of(gan), (meters: 4000.0, foot: true));
    expect(rt.of(xa), (meters: 4000.0, foot: false));
    expect(rt.of(khongDuong), isNull);
    await rt.update((lat: 21.0003, lng: 105.8), all); // mới đi ~33 m
    expect(urls.length, 2);
    await rt.update(here, [...all, w('Moi', 21.04)]); // chỉ hỏi điểm mới
    expect(urls.length, 3);
    expect(urls.last.pathSegments.last.split(';').length, 2);
    fail = true;
    await rt.update((lat: 21.01, lng: 105.8), all); // lỗi: bỏ số cũ, quay về đường chim bay
    expect(rt.of(gan), isNull);
    final n = urls.length;
    await rt.update((lat: 21.02, lng: 105.8), all); // đang chờ, không hỏi dồn
    expect(urls.length, n);
  });

  test('quãng đường OSM: không ngắn hơn đường chim bay', () async {
    final rt = Routes(gap: Duration.zero, client: MockClient((_) async => http.Response('{"distances":[[0,12]]}', 200)));
    final w = Wifi.from({'ssid': 'A', 'lat': 21.005, 'lng': 105.8});
    await rt.update((lat: 21.0, lng: 105.8), [w]);
    expect(rt.of(w)!.meters, closeTo(556, 2));
  });

  test('style bản đồ: hợp lệ ở cả sáng và tối, đúng bảng màu', () {
    final template = File('assets/map/style.json').readAsStringSync();
    final colors = jsonDecode(File('assets/map/colors.json').readAsStringSync()) as Map<String, dynamic>;
    expect((colors['light'] as Map).keys, (colors['dark'] as Map).keys);
    for (final name in ['light', 'dark']) {
      final s = buildStyle(template, colors[name]);
      expect(s.contains('"@'), isFalse);
      final style = jsonDecode(s) as Map;
      final sources = (style['sources'] as Map).keys;
      final ids = [for (final l in style['layers'] as List) l['id']];
      expect(ids.toSet().length, ids.length);
      for (final l in style['layers'] as List) {
        if (l['type'] != 'background') expect(sources, contains(l['source']), reason: l['id']);
      }
      // Tuyến đường phải nằm trên ghim thường, dưới ghim đang chọn.
      expect(ids.indexOf('route'), greaterThan(ids.indexOf('wifi-cluster')));
      expect(ids.indexOf('selected'), greaterThan(ids.indexOf('route')));
      expect(style['sources']['wifi']['cluster'], isTrue);
    }
    final light = colors['light'] as Map;
    expect([for (final k in ['land', 'road', 'main', 'water', 'park', 'label', 'route', 'wifi']) light[k]],
        ['#F5F6F8', '#FFFFFF', '#F2DDA5', '#B8DDF5', '#DDEEDB', '#687280', '#4285F4', '#008577']);
  });

  test('dữ liệu điểm cho bản đồ', () {
    Wifi w(String s, double lat) => Wifi.from({'ssid': s, 'lat': lat, 'lng': 105.8, 'hasPassword': true});
    final pts = [w('A', 21), w('B', 21.00001), w('C', 21.01)];
    final g = wifiGeoJson(pts, 'B');
    expect([for (final f in g['features'] as List) f['properties']['mine']], [0, 1, 0]);
    expect((g['features'] as List).first['geometry']['coordinates'], [105.8, 21.0]); // kinh độ trước
    expect(jsonEncode(g).contains('"A"'), isFalse); // không đưa tên mạng lên bản đồ
  });

  test('màu ghim: free xanh lá, có pass xanh dương, báo cáo đổi màu', () {
    final now = DateTime(2026, 12, 12);
    Wifi local(String sec) => Wifi.from({'ssid': 'L', 'lat': 21.0, 'lng': 105.8, 'security': sec});
    Wifi shared({String pw = 'pass1234', int weak = 0, int wrong = 0, int gone = 0}) => Wifi.community(SharedNetwork(
        id: 1, ssid: 'S', password: pw, security: pw.isEmpty ? 'OPEN' : 'WPA2', lat: 21, lng: 105.8,
        successCount: 1, updatedAt: now, mine: false,
        weakReports: weak, wrongPasswordReports: wrong, goneReports: gone));
    expect(pinKind(local('OPEN')), PinKind.free);
    expect(pinKind(local('OWE')), PinKind.free);
    expect(pinKind(local('WPA2')), PinKind.pass);
    expect(pinKind(shared(pw: '')), PinKind.free);
    expect(pinKind(shared()), PinKind.pass);
    expect(pinKind(shared(weak: 2)), PinKind.pass); // chưa đủ 3
    expect(pinKind(shared(weak: 3)), PinKind.weak);
    expect(pinKind(shared(wrong: 1)), PinKind.wrong);
    expect(pinKind(shared(weak: 3, wrong: 1)), PinKind.wrong);
    expect(pinFaded(shared()), isFalse);
    expect(pinFaded(shared(gone: 1)), isTrue);
    expect(pinIcon(shared(gone: 1)), 'pin-pass-gone');
    expect(pinIcon(local('OPEN'), mine: true), 'pin-free-mine');
    expect(pinIcon(shared(weak: 3), selected: true), 'sel-weak');
    final g = wifiGeoJson([local('WPA2'), shared(gone: 1)], 'L')['features'] as List;
    expect([for (final f in g) f['properties']['icon']], ['pin-pass-mine', 'pin-pass-gone']);
    expect([for (final f in g) f['properties']['z']], [2, 0]);
  });

  test('mạng trong lịch sử gắn bản ghi cộng đồng cùng tên, gần nhất', () {
    final now = DateTime(2026, 12, 12);
    SharedNetwork n(int id, String ssid, double lat, {int wrong = 0}) => SharedNetwork(
        id: id, ssid: ssid, password: 'pass1234', security: 'WPA2', lat: lat, lng: 105.8,
        successCount: 1, updatedAt: now, mine: false, wrongPasswordReports: wrong);
    final w = Wifi.from({'ssid': 'Nha', 'lat': 21.0, 'lng': 105.8, 'security': 'WPA2', 'hasPassword': true});
    final all = [n(1, 'Nha', 21.003), n(2, 'Nha', 21.0005, wrong: 1), n(3, 'Khac', 21.0), n(4, 'Nha', 21.1)];
    expect(communityMatch(w, all)!.id, 2); // gần nhất
    expect(communityMatch(w, all, mine: {'Nha': 1})!.id, 1); // mạng mình đang chia sẻ
    expect(communityMatch(w, [n(4, 'Nha', 21.1)]), isNull); // quá xa
    expect(communityMatch(Wifi.from({'ssid': 'Nha'}), all), isNull); // chưa có vị trí
    final linked = w.linked(all[1]);
    expect([linked.shared, linked.community!.id, linked.ssid, linked.hasPassword], [null, 2, 'Nha', true]);
    expect(pinIcon(linked), 'pin-wrong'); // ghim mạng trong lịch sử cũng đổi màu theo báo cáo
  });

  test('đọc báo cáo từ máy chủ', () {
    final n = SharedNetwork.fromJson({
      'id': 1, 'ssid': 'S', 'password': 'p', 'updatedAt': '2026-12-12T00:00:00Z',
      'reports': {'weak': 3, 'wrongPassword': 1, 'gone': 2}, 'myReport': 'gone',
    });
    expect([n.weakReports, n.wrongPasswordReports, n.goneReports, n.myReport], [3, 1, 2, 'gone']);
    expect([n.weak, n.wrongPassword, n.maybeGone], [true, true, true]);
    expect(n.copyWith(upvotes: 1).goneReports, 2);
    expect(SharedNetwork.fromJson({'id': 1, 'ssid': 'S', 'updatedAt': ''}).weakReports, 0);
  });

  test('chạm cụm: sát nhau thì mở danh sách, còn lại phóng to', () {
    expect(listInsteadOfZoom(3, 19), isTrue);
    expect(listInsteadOfZoom(3, 14), isFalse);
    expect(listInsteadOfZoom(200, 18), isFalse); // còn tách được thì phóng to tiếp
    expect(listInsteadOfZoom(200, 21), isTrue); // trùng chỗ hẳn
  });

  test('thời gian viết gọn', () {
    expect(durationShort(59 * 60), '59p');
    expect(durationShort(73 * 60), '1h13p');
    expect(durationShort(331 * 60), '5h31p');
  });

  testWidgets('bản đồ: không ghi tên mạng, chạm mới thấy', (t) async {
    final map = FakeMap();
    Wifi w(String s, double? lat, {bool pw = true}) => Wifi.from(
        {'ssid': s, 'lat': lat, 'lng': lat == null ? null : 105.8, 'hasPassword': pw, 'security': 'WPA2', 'located': DateTime(2026, 12, 10, 9, 5).millisecondsSinceEpoch});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MapPage(
      wifis: [w('Nha', 21), w('Nha 5G', 21.00001, pw: false), w('Chua co vi tri', null)],
      current: null, here: (lat: 21, lng: 105.8), map: map.call,
    ))));
    await t.pumpAndSettle();
    expect(find.text('Nha'), findsNothing);
    expect(map.view.points.length, 2); // mạng chưa có vị trí không hiện, mạng có vị trí hiện cả khi chưa lưu mật khẩu
    map.view.onSelect(map.view.points); // hai mạng sát nhau: hỏi chọn cái nào
    await t.pumpAndSettle();
    expect(find.text('2 Wi-Fi ở gần nhau, chọn một'), findsOneWidget);
    expect(map.view.selected, isNull); // chưa chọn thì chưa tìm đường
    await t.tap(find.text('Nha 5G'));
    await t.pumpAndSettle();
    expect(map.view.selected!.ssid, 'Nha 5G');
    expect(find.text('Không tìm được đường'), findsOneWidget); // máy chủ giả trả lỗi
    await t.tap(find.byTooltip('Chi tiết'));
    await t.pumpAndSettle();
    expect(find.text('Nha'), findsNothing);
    expect(find.text('Nha 5G'), findsWidgets);
    expect(find.textContaining('Cập nhật 09:05 10/12/2026'), findsNWidgets(2)); // thanh và thẻ chi tiết
  });

  testWidgets('lịch sử: chạm địa chỉ gọi mở bản đồ trong app', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (_) async => null);
    Wifi? navTo;
    final w = Wifi.from({
      'ssid': 'Nha', 'lat': 21.0, 'lng': 105.8, 'hasPassword': true, 'security': 'WPA2',
      'located': DateTime(2026, 12, 10).millisecondsSinceEpoch,
    });
    await t.pumpWidget(MaterialApp(home: Scaffold(body: HistoryPage(
      wifis: [w], current: null, here: null, onRefresh: () async {}, onShowOnMap: (x) => navTo = x,
    ))));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.place)); // chạm địa chỉ
    await t.pumpAndSettle();
    expect(navTo?.ssid, 'Nha'); // gọi điều hướng trong app, không mở bản đồ ngoài
  });

  test('cộng đồng: chỉ tải vùng mới, không tải vùng quá rộng, bỏ mạng đã có', () {
    const view = (s: 21.0, w: 105.8, n: 21.02, e: 105.82);
    expect(needsArea(view), true);
    expect(needsArea((s: 20.0, w: 105.0, n: 21.5, e: 105.5)), false); // rộng hơn 1 độ
    final g = grow(view);
    expect(g.s, closeTo(20.99, 1e-9));
    expect(g.n, closeTo(21.03, 1e-9));
    final now = DateTime(2026, 12, 11, 10);
    final loaded = (area: g, at: now);
    expect(needsArea(view, now: now.add(const Duration(seconds: 30)), loaded: loaded), false); // vừa tải
    expect(needsArea(view, now: now.add(const Duration(minutes: 3)), loaded: loaded), true); // đã cũ
    expect(needsArea((s: 21.05, w: 105.8, n: 21.07, e: 105.82), now: now, loaded: loaded), true); // ra ngoài vùng

    SharedNetwork n(int id, String ssid, [double lat = 21.01, double lng = 105.81]) => SharedNetwork(
        id: id, ssid: ssid, password: 'pass1234', security: 'WPA2', lat: lat, lng: lng,
        successCount: 1, updatedAt: now, mine: false);
    // Local 'Nha' ngay cạnh điểm cộng đồng 'Nha' (id 1) -> coi là một, ẩn pin cộng đồng.
    // 'Nha' id 3 ở xa -> mạng khác cùng tên, vẫn hiện. 'Cafe' (id 2) không có local -> hiện.
    final local = [Wifi.from({'ssid': 'Nha', 'lat': 21.01, 'lng': 105.81})];
    final list = communityWifis([n(1, 'Nha'), n(2, 'Cafe'), n(3, 'Nha', 21.5, 106.0)], local);
    expect([for (final w in list) w.shared!.id], [2, 3]);
    final geo = wifiGeoJson([...local, ...list], null)['features'] as List;
    expect([for (final f in geo) f['properties']['shared']], [0, 1, 1]);
  });

  testWidgets('bản đồ: hiện mạng cộng đồng, chi tiết có mật khẩu và nút báo cáo', (t) async {
    final map = FakeMap();
    community.value = [
      SharedNetwork(id: 9, ssid: 'Cafe', password: 'pass1234', security: 'WPA2', lat: 21.01, lng: 105.81,
          successCount: 3, updatedAt: DateTime(2026, 12, 11), mine: false),
    ];
    addTearDown(() => community.value = const []);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MapPage(
      wifis: [Wifi.from({'ssid': 'Nha', 'lat': 21.0, 'lng': 105.8, 'hasPassword': true, 'security': 'WPA2'})],
      current: null, here: (lat: 21, lng: 105.8), map: map.call,
    ))));
    await t.pumpAndSettle();
    expect([for (final w in map.view.points) w.ssid], ['Nha', 'Cafe']);
    expect(map.view.onArea, isNotNull);
    map.view.onSelect([map.view.points[1]]);
    await t.pumpAndSettle();
    // Vote và báo cáo nằm ngay trên thanh nổi, không phải mở chi tiết.
    expect(find.text('Báo cáo'), findsOneWidget);
    expect(find.byTooltip('Hữu ích'), findsOneWidget);
    expect(find.byTooltip('Không dùng được'), findsOneWidget);
    await t.tap(find.byTooltip('Chi tiết'));
    await t.pumpAndSettle();
    expect(find.textContaining('3 người đã vào được'), findsOneWidget);
    expect(find.text('pass1234'), findsNothing); // ẩn mật khẩu đến khi bấm hiện
    await t.tap(find.byTooltip('Hiện mật khẩu'));
    await t.pump();
    expect(find.text('pass1234'), findsOneWidget);
    expect(find.text('Báo cáo'), findsOneWidget); // chỉ trên thanh, thẻ chi tiết không lặp lại
    Navigator.of(t.element(find.text('pass1234'))).pop();
    await t.pumpAndSettle();
    // Mạng trong lịch sử trùng bản ghi cộng đồng: thanh cũng có vote / báo cáo.
    community.value = [
      ...community.value,
      SharedNetwork(id: 10, ssid: 'Nha', password: 'x12345678', security: 'WPA2', lat: 21.0001, lng: 105.8,
          successCount: 1, updatedAt: DateTime(2026, 12, 11), mine: true),
    ];
    await t.pumpAndSettle();
    map.view.onSelect([map.view.points[0]]);
    await t.pumpAndSettle();
    expect(map.view.points[0].match?.id, 10);
    expect(find.byTooltip('Hữu ích'), findsOneWidget);
    map.view.onSelect([map.view.points.firstWhere((w) => w.ssid == 'Cafe')]);
    await t.pumpAndSettle();
    // Mạng bị ẩn sau báo cáo: biến khỏi bản đồ và bỏ chọn.
    community.value = const [];
    await t.pumpAndSettle();
    expect(map.view.points.length, 1);
    expect(map.view.selected, isNull);
  });

  group('chọn mạng để chia sẻ', () {
    Map net(String ssid, {String security = 'WPA2', bool located = true}) => {
      'ssid': ssid, 'security': security, 'hasPassword': security != 'OPEN', 'connected': 1796976936183,
      if (located) ...{'lat': 21.0, 'lng': 105.8},
    };

    Future<void> open(WidgetTester t, Future<ShareResult> Function(Wifi, String) share) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
        'list' => [net('Cafe A'), net('Cafe B'), net('Quan mo', security: 'OPEN'), net('Khong vi tri', located: false), net('Da chia se')],
        'password' => 'pass-${(c.arguments as Map)['ssid']}',
        _ => null,
      });
      authState.value = const AuthState(user: AuthUser(id: 1, displayName: 'A'), ready: true);
      myShared.value = {'Da chia se': 7};
      addTearDown(() {
        authState.value = const AuthState(ready: true);
        myShared.value = const {};
      });
      await t.pumpWidget(MaterialApp(home: SharePage(share: share)));
      await t.pumpAndSettle();
    }

    Checkbox all(WidgetTester t) => t.widget(find.byType(Checkbox).first);

    testWidgets('chọn tất cả: đủ, một phần, không; chỉ theo kết quả tìm', (t) async {
      await open(t, (_, _) async => ShareResult.ok);
      expect(find.text('Chọn tất cả (3)'), findsOneWidget); // bỏ mạng thiếu vị trí và mạng đã chia sẻ
      expect(find.text('Khong vi tri'), findsNothing);
      expect(find.text('Đang chia sẻ (1)'), findsOneWidget);
      expect(all(t).value, false); // không chọn sẵn mạng nào
      await t.tap(find.text('Chọn tất cả (3)'));
      await t.pump();
      expect(all(t).value, true);
      expect(find.text('Chia sẻ 3 mạng'), findsOneWidget);
      await t.tap(find.text('Cafe A'));
      await t.pump();
      expect(all(t).value, isNull);
      await t.tap(find.text('Chọn tất cả (3)'));
      await t.pump();
      expect(all(t).value, true);
      await t.tap(find.text('Chọn tất cả (3)'));
      await t.pump();
      expect(all(t).value, false);
      await t.enterText(find.byType(TextField), 'cafe');
      await t.pump();
      await t.tap(find.text('Chọn tất cả (2)'));
      await t.pump();
      expect(find.text('Chia sẻ 2 mạng'), findsOneWidget);
    });

    testWidgets('hỏi lại rồi mới gửi; mạng hỏng vẫn được chọn để thử lại', (t) async {
      final sent = <String, String>{};
      await open(t, (w, p) async {
        sent[w.ssid] = p;
        return w.ssid == 'Cafe B' ? ShareResult.failed : ShareResult.ok;
      });
      await t.tap(find.text('Chọn tất cả (3)'));
      await t.pump();
      await t.tap(find.text('Chia sẻ 3 mạng'));
      await t.pumpAndSettle();
      await t.tap(find.text('Huỷ'));
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      await t.tap(find.text('Chia sẻ 3 mạng'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Chia sẻ'));
      await t.pumpAndSettle();
      expect(sent, {'Cafe A': 'pass-Cafe A', 'Cafe B': 'pass-Cafe B', 'Quan mo': ''});
      expect(find.text('Đã chia sẻ 2 mạng, 1 mạng chưa được'), findsOneWidget);
      expect(find.text('Chia sẻ 1 mạng'), findsOneWidget);
    });

    testWidgets('chưa đăng nhập thì mời đăng nhập Google', (t) async {
      await open(t, (_, _) async => ShareResult.ok);
      authState.value = const AuthState(ready: true);
      await t.pumpAndSettle();
      expect(find.text('Tiếp tục với Google'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
    });

    test('hết phiên giữa chừng thì dừng', () async {
      final list = [for (var i = 0; i < 20; i++) Wifi.from(net('N$i'))];
      var n = 0;
      final r = await shareMany(list, read: (_) async => 'pass1234', share: (_, _) async {
        n++;
        return ShareResult.signedOut;
      });
      expect(n, lessThanOrEqualTo(4));
      expect(r.length, n);
    });
  });

  testWidgets('phải đăng nhập mới vào được app; đăng xuất thì đóng mọi trang', (t) async {
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c.method);
      return switch (c.method) {
        'status' => {'platform': 'android', 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
        'list' => [{'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true}],
        _ => null,
      };
    });
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    authState.value = const AuthState(); // đang đọc phiên đã lưu: chưa hỏi đăng nhập
    await t.pumpWidget(const App());
    await t.pump();
    expect(find.text('Tiếp tục với Google'), findsNothing);
    authState.value = const AuthState(ready: true);
    await t.pumpAndSettle();
    expect(find.text('Tiếp tục với Google'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(calls, isEmpty); // chưa đọc Wi-Fi, chưa xin quyền
    authState.value = const AuthState(user: AuthUser(id: 1, displayName: 'An'), ready: true);
    await t.pumpAndSettle();
    expect(find.text('Nha'), findsOneWidget);
    await t.tap(find.byTooltip('Tài khoản'));
    await t.pumpAndSettle();
    expect(find.byType(AccountPage), findsOneWidget);
    authState.value = const AuthState(ready: true);
    await t.pumpAndSettle();
    expect(find.byType(AccountPage), findsNothing);
    expect(find.text('Nha'), findsNothing);
    expect(find.text('Tiếp tục với Google'), findsOneWidget);
  });

  testWidgets('tài khoản: mời đăng ký, đăng nhập xong hiện hồ sơ', (t) async {
    authState.value = const AuthState(ready: true);
    addTearDown(() => authState.value = const AuthState(ready: true));
    await t.pumpWidget(const MaterialApp(home: AccountPage()));
    expect(find.text('Đăng ký hoặc đăng nhập'), findsOneWidget);
    expect(find.text('Tiếp tục với Google'), findsOneWidget);
    authState.value = const AuthState(user: AuthUser(id: 1, displayName: 'An', email: 'an@example.test'), ready: true);
    await t.pumpAndSettle();
    expect(find.text('An'), findsOneWidget);
    expect(find.text('Chọn mạng để chia sẻ'), findsOneWidget);
    expect(find.text('Đăng xuất'), findsOneWidget);
  });

  testWidgets('bản đồ: mở kèm điểm cần đến thì tự chỉ đường', (t) async {
    final map = FakeMap();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      if (c.method == 'address') return '1 Tràng Tiền, Hà Nội';
      return null;
    });
    routes = Routes(gap: Duration.zero, client: MockClient((q) async {
      jsonDecode(q.url.queryParameters['json']!)['costing'] as String;
      return http.Response(jsonEncode({'trip': {'summary': {'length': 0.9, 'time': 150}, 'legs': [{'shape': '_p~iF~ps|U_ulLnnqC'}]}}), 200);
    }));
    final w = Wifi.from({'ssid': 'Nha', 'lat': 21.003, 'lng': 105.8, 'hasPassword': true});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MapPage(
      wifis: [w], current: null, here: (lat: 21.0, lng: 105.8), target: w, targetSeq: 1, map: map.call,
    ))));
    await t.pumpAndSettle();
    expect(map.view.selected!.ssid, 'Nha'); // tự chọn điểm từ Lịch sử
    expect(map.view.route!.length, 2); // và đã vẽ tuyến chỉ đường
  });

  testWidgets('bản đồ: chạm vào điểm mới vẽ đường, chọn được cách đi', (t) async {
    final map = FakeMap();
    final modes = <String>[];
    final saved = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      if (c.method == 'set') saved.add(c.arguments);
      if (c.method == 'address') return '1 Tràng Tiền, Hà Nội';
      if (c.method == 'password') return 'mat;khau';
      return null;
    });
    routes = Routes(gap: Duration.zero, client: MockClient((q) async {
      final mode = jsonDecode(q.url.queryParameters['json']!)['costing'] as String;
      modes.add(mode);
      if (mode == 'auto') return http.Response('{"error_code":442}', 400); // ô tô không vào được
      final (km, sec) = mode == 'pedestrian' ? (0.64, 470) : (0.9, 150);
      return http.Response(jsonEncode({'trip': {'summary': {'length': km, 'time': sec}, 'legs': [{'shape': '_p~iF~ps|U_ulLnnqC'}]}}), 200);
    }));
    final w = Wifi.from({'ssid': 'Nha', 'lat': 21.003, 'lng': 105.8, 'hasPassword': true});
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MapPage(wifis: [w], current: null, here: (lat: 21.0, lng: 105.8), map: map.call))));
    await t.pumpAndSettle();
    expect(modes, isEmpty);
    expect(map.view.route, isNull);
    map.view.onSelect([w]);
    await t.pumpAndSettle();
    expect(modes, ['motor_scooter', 'pedestrian', 'auto']); // mặc định xe máy
    expect(map.view.route!.length, 2);
    expect(map.view.selected!.ssid, 'Nha');
    expect(map.fits, isNotEmpty);
    expect(find.text('3p · 900 m'), findsOneWidget);
    expect(find.text('8p'), findsOneWidget);
    expect(find.text('Nha'), findsOneWidget);
    expect(find.text('1 Tràng Tiền, Hà Nội'), findsOneWidget); // lịch sử chưa có địa chỉ thì tra
    await t.tap(find.byTooltip('Mã QR chia sẻ'));
    await t.pumpAndSettle();
    expect(find.byType(QrView), findsOneWidget);
    expect(t.widget<QrView>(find.byType(QrView)).data, r'WIFI:T:WPA;S:Nha;P:mat\;khau;;');
    expect(find.text('Mật khẩu: mat;khau'), findsOneWidget); // mật khẩu hiện trên mã QR
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Thu gọn'));
    await t.pumpAndSettle();
    expect(find.text('Nha'), findsNothing); // thu gọn thì chỉ một hàng
    await t.tap(find.byTooltip('Mở rộng'));
    await t.pumpAndSettle();
    expect(find.text('Nha'), findsOneWidget);
    expect(find.text('—'), findsOneWidget); // ô tô không có đường
    await t.tap(find.byTooltip('Đi bộ'));
    await t.pumpAndSettle();
    expect(find.text('8p · 640 m'), findsOneWidget);
    expect(saved, [{'key': 'travelMode', 'value': 'foot'}]);
    expect(modes.length, 3); // đổi qua lại không hỏi lại máy chủ
    await t.tap(find.byTooltip('Ô tô'));
    await t.pumpAndSettle();
    expect(find.text('Không tìm được đường'), findsOneWidget);
    expect(map.view.route, isNull);
    await t.tap(find.byTooltip('Đóng'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Xe máy'), findsNothing);
    await t.pump(const Duration(seconds: 6)); // ghi nguồn tự ẩn
    await t.pumpAndSettle();
    expect(t.widget<AnimatedOpacity>(find.ancestor(of: find.textContaining('OpenStreetMap'), matching: find.byType(AnimatedOpacity))).opacity, 0);
  });

  test('giải mã polyline6', () {
    // Ví dụ chuẩn của Google (độ chính xác 5), đọc theo độ chính xác 6 nên nhỏ đi 10 lần.
    final p = decodePolyline6('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(p, [(lat: 3.85, lng: -12.02), (lat: 4.07, lng: -12.095), (lat: 4.3252, lng: -12.6453)]);
  });

  test('địa chỉ: tra khi địa chỉ đã lưu quá chung', () async {
    var asked = 0;
    final p = Places(gap: Duration.zero, client: MockClient((_) async {
      asked++;
      return http.Response.bytes(utf8.encode(jsonEncode({'address': {'amenity': 'Chùa', 'house_number': '22', 'road': 'Phố Cát Linh', 'suburb': 'Ô Chợ Dừa', 'city': 'Hà Nội'}})), 200);
    }));
    Wifi w(String? a) => Wifi.from({'ssid': 'A', 'lat': 21.0, 'lng': 105.8, 'address': a});
    expect(p.of(w('12 Phố X, P. Y, Q. Z, Hà Nội')), '12 Phố X, P. Y, Q. Z, Hà Nội');
    expect(p.of(w('Ha Noi, Viet Nam')), 'Ha Noi, Viet Nam');
    await p.find(w(null));
    await p.find(w(null));
    expect(asked, 1);
    expect(p.of(w('Ha Noi, Viet Nam')), 'Gần 22 Phố Cát Linh, Ô Chợ Dừa, Hà Nội');
  });

  test('mã QR Wi-Fi', () {
    expect(wifiQr('Quán: A', 'WPA3', r'a"b\c'), r'WIFI:T:WPA;S:Quán\: A;P:a\"b\\c;;');
    expect(wifiQr('Mở', 'OPEN', null), 'WIFI:T:nopass;S:Mở;;');
    Wifi w(String sec, bool pw) => Wifi.from({'ssid': 'A', 'security': sec, 'hasPassword': pw});
    expect([w('WPA2', true).shareable, w('', true).shareable, w('OPEN', false).shareable], everyElement(isTrue));
    expect([w('WPA2', false).shareable, w('EAP', true).shareable], everyElement(isFalse));
  });

  test('kiểm tra mật khẩu', () {
    expect(passwordError('WPA2', '1234567'), isNotNull);
    expect(passwordError('WPA2', '12345678'), isNull);
    expect(passwordError('OPEN', ''), isNull);
  });

  test('mọi câu đều có bản dịch', () {
    final used = <String>{};
    for (final f in Directory('lib').listSync().whereType<File>()) {
      if (f.path.endsWith('l10n.dart')) continue;
      for (final m in RegExp(r"tr\(\s*'([^']+)'").allMatches(f.readAsStringSync())) {
        used.add(m[1]!.replaceAll(r'\n', '\n'));
      }
    }
    expect(used.length, greaterThan(60));
    expect(used.where((s) => !translations.containsKey(s)), isEmpty);
    for (final e in translations.entries) {
      for (final t in [e.value.$1, e.value.$2]) {
        expect('{0}'.allMatches(t).length, '{0}'.allMatches(e.key).length, reason: e.key);
      }
    }
    // Không sót chuỗi tiếng Việt chưa bọc tr().
    final vi = RegExp(r"(?<!tr\()'[^'\n]*[ăâđêôơưạảấầẩẫậắằẳẵặẹẻẽếềểễệỉịọỏốồổỗộớờởỡợụủứừửữựỳỵỷỹ][^'\n]*'");
    for (final f in Directory('lib').listSync().whereType<File>()) {
      if (f.path.endsWith('l10n.dart')) continue;
      for (final line in f.readAsLinesSync().where((l) => !l.trim().startsWith('//'))) {
        expect(vi.hasMatch(line), isFalse, reason: '${f.path}: $line');
      }
    }
  });

  testWidgets('dev mode: chưa có quyền thì hiện lệnh cấp quyền, các nút bị khoá', (t) async {
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c.method);
      return c.method == 'dev_status' ? {'permission': false, 'grantCommand': 'adb shell pm grant x', 'module': false} : null;
    });
    t.view.physicalSize = const Size(800, 2400); // cả trang trên một màn hình
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: DevPage()));
    await t.pump();
    expect(find.widgetWithText(SelectableText, 'adb shell pm grant x'), findsOneWidget);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged, isNull);
    await t.tap(find.text(tr('Nhập ngay')));
    expect(calls, isNot(contains('shell_import')));
    await t.pumpWidget(const SizedBox()); // dừng Timer làm mới trạng thái
  });

  testWidgets('dev mode: có quyền thì nhập Wi-Fi và báo số mạng', (t) async {
    final calls = <String>[];
    var state = '';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c.method);
      if (c.method == 'shell_import') state = 'running';
      return c.method == 'dev_status'
          ? {'permission': true, 'module': true, 'shellState': state, 'shellMsg': 'reading', 'shellCount': 7}
          : null;
    });
    t.view.physicalSize = const Size(800, 2400); // cả trang trên một màn hình
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: DevPage()));
    await t.pump();
    await t.tap(find.text(tr('Nhập ngay')));
    await t.pump();
    expect(calls, contains('shell_import'));
    expect(find.text(tr('Đang đọc Wi-Fi đã lưu…')), findsOneWidget);
    state = 'done';
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.text(tr('Đã nhập {0} mạng', [7])), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('dev mode: mạng trùng mật khẩu khác thì hỏi, chỉ ghi đè mạng được chọn', (t) async {
    final calls = <MethodCall>[];
    var state = 'running';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c);
      return switch (c.method) {
        'dev_status' => {'permission': true, 'module': true, 'shellState': state, 'shellMsg': 'reading', 'shellCount': 3},
        'shell_review' => {
            'total': 3,
            'new': 1,
            'conflicts': [
              {'ssid': 'Nha', 'current': 'cu12345678', 'phone': 'moi12345678'},
              {'ssid': 'Quan', 'current': 'a1234567', 'phone': 'b1234567'},
            ],
          },
        _ => null,
      };
    });
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: DevPage()));
    await t.pump();
    state = 'review';
    await t.pump(const Duration(seconds: 1)); // lần làm mới thấy "review" -> mở màn hình chọn
    await t.pumpAndSettle();
    expect(find.byType(ImportReviewPage), findsOneWidget);
    expect(find.text(tr('Trên máy: {0}', ['moi12345678'])), findsOneWidget);
    await t.tap(find.text('Nha'));
    await t.pump();
    await t.tap(find.text(tr('Nhập, ghi đè {0} mạng', [1])));
    state = 'done';
    await t.pumpAndSettle();
    final apply = calls.lastWhere((c) => c.method == 'shell_apply');
    expect(apply.arguments, {'overwrite': ['Nha']});
    await t.pumpWidget(const SizedBox());
  });

  test('quét thông minh: đang kết nối, đã biết, rồi theo tín hiệu', () {
    Nearby n(String s, int l) => Nearby.from({'ssid': s, 'security': 'WPA2', 'level': l});
    final out = rankNearby(
      [n('Xa', 4), n('Biet', 1), n('Gan', 2), n('DangDung', 0)],
      current: 'DangDung',
      known: {'Biet'},
    );
    expect([for (final x in out) x.ssid], ['DangDung', 'Biet', 'Xa', 'Gan']);
  });

  // Mô phỏng native phát một sự kiện trên EventChannel wifimaster/test (progress/found/done).
  Future<void> emitTest(WidgetTester t, Map<String, Object?> event) => t.binding.defaultBinaryMessenger
      .handlePlatformMessage('wifimaster/test', const StandardMethodCodec().encodeSuccessEnvelope(event), (_) {});

  testWidgets('quanh đây: mạng đã biết lên đầu, nút quét thông minh', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    m.setMockMethodCallHandler(const MethodChannel('wifimaster/test'), (_) async => null);
    m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'status' => {'platform': 'android', 'ssid': 'Nha', 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
      'list' => [
        {'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true},
        {'ssid': 'Biet', 'security': 'WPA2', 'hasPassword': true},
        {'ssid': 'La', 'security': 'WPA2', 'hasPassword': false},
      ],
      'scan' => [
        {'ssid': 'Quan', 'security': 'OPEN', 'level': 4},
        {'ssid': 'La', 'security': 'WPA2', 'level': 3},
        {'ssid': 'Nha', 'security': 'WPA2', 'level': 1},
        {'ssid': 'Biet', 'security': 'WPA2', 'level': 2},
      ],
      'scanReadiness' => 'ok',
      'scanState' => <String, Object?>{'running': false, 'paused': false},
      'testPasswords' => null,
      _ => null,
    });
    await t.pumpWidget(const App());
    await t.pumpAndSettle();
    await t.tap(find.text('Quanh đây'));
    await t.pumpAndSettle();
    expect(find.text('2 mạng đã biết'), findsOneWidget);
    double y(String s) => t.getTopLeft(find.text(s)).dy;
    expect(y('Nha'), lessThan(y('Biet'))); // đang kết nối lên đầu
    expect(y('Biet'), lessThan(y('Quan'))); // đã biết trước mạng lạ
    expect(y('Quan'), lessThan(y('La'))); // tín hiệu mạnh trước
    await t.tap(find.text('Quét thông minh'));
    await t.pumpAndSettle();
    // Nút mở màn hình quét: màn chọn mạng chỉ đưa vào mạng thử được (La), không có Nha/Biet/Quan.
    expect(find.text('Quét mật khẩu'), findsOneWidget);
    expect(find.text('La'), findsOneWidget);
    await t.tap(find.text('Quét 1 mạng'));
    await t.pump();
    await t.pump();
    await emitTest(t, {
      'type': 'done',
      'results': [
        {'ssid': 'La', 'password': 'matkhau123', 'status': 'matched'},
      ],
    });
    await t.pumpAndSettle();
    expect(find.text('Mật khẩu đúng'), findsOneWidget);
    expect(find.text('matkhau123'), findsOneWidget);
  });

  testWidgets('quanh đây: không hiện nút lưu mật khẩu nhanh', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'status' => {'platform': 'android', 'ssid': null, 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
      'list' => [],
      'scan' => [{'ssid': 'Nha', 'security': 'WPA2', 'level': 3}],
      _ => null,
    });
    await t.pumpWidget(const App());
    await t.pumpAndSettle();
    await t.tap(find.text('Quanh đây'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Lưu mật khẩu'), findsNothing);
  });

  testWidgets('quanh đây: chạm mạng đang kết nối hiện mã QR chia sẻ', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'status' => {'platform': 'android', 'ssid': 'Nha', 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
      'list' => [{'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true}],
      'scan' => [{'ssid': 'Nha', 'security': 'WPA2', 'level': 4}],
      'password' => 'matkhau123',
      _ => null,
    });
    await t.pumpWidget(const App());
    await t.pumpAndSettle();
    await t.tap(find.text('Quanh đây'));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.qr_code_rounded), findsOneWidget);
    await t.tap(find.text('Nha'));
    await t.pumpAndSettle();
    expect(find.byType(QrView), findsOneWidget);
    expect(t.widget<QrView>(find.byType(QrView)).data, 'WIFI:T:WPA;S:Nha;P:matkhau123;;');
  });

  testWidgets('quanh đây: có mật khẩu dùng ngay; máy đã lưu thì hỏi mật khẩu rồi nối thẳng', (t) async {
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c);
      return switch (c.method) {
        'status' => {'platform': 'android', 'ssid': null, 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true},
        'list' => [
          {'ssid': 'CoPass', 'security': 'WPA2', 'hasPassword': true},
          {'ssid': 'MayLuu', 'security': 'WPA2', 'hasPassword': false},
        ],
        'scan' => [
          {'ssid': 'CoPass', 'security': 'WPA2', 'level': 4},
          {'ssid': 'MayLuu', 'security': 'WPA2', 'level': 3},
        ],
        'password' => 'matkhau123',
        'connect' => 'ok',
        _ => null,
      };
    });
    await t.pumpWidget(const App());
    await t.pumpAndSettle();
    await t.tap(find.text('Quanh đây'));
    await t.pumpAndSettle();
    await t.tap(find.text('CoPass'));
    await t.pumpAndSettle();
    expect(find.byType(PasswordDialog), findsNothing);
    final conn = calls.lastWhere((c) => c.method == 'connect');
    expect(conn.arguments, {'ssid': 'CoPass', 'security': 'WPA2', 'password': 'matkhau123'});
    await t.pumpAndSettle(const Duration(seconds: 3));
    await t.tap(find.text('MayLuu'));
    await t.pumpAndSettle();
    // Máy đã lưu nhưng app chưa có mật khẩu: giờ hỏi mật khẩu rồi nối thẳng, không đẩy sang Cài đặt.
    expect(find.byType(PasswordDialog), findsOneWidget);
    expect(calls.map((c) => c.method), isNot(contains('openWifiSettings')));
    await t.enterText(find.byType(TextField).last, 'matkhauMayLuu');
    await t.tap(find.widgetWithText(FilledButton, 'Kết nối'));
    await t.pumpAndSettle();
    final conn2 = calls.lastWhere((c) => c.method == 'connect');
    expect(conn2.arguments, {'ssid': 'MayLuu', 'security': 'WPA2', 'password': 'matkhauMayLuu'});
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('sổ mật khẩu: chỉ là mật khẩu mẫu, không hiện mạng Wi-Fi', (t) async {
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c);
      return switch (c.method) {
        'list' => [
          {'ssid': 'Nha', 'security': 'WPA2', 'hasPassword': true},
          {'ssid': 'Quan', 'security': 'OPEN', 'hasPassword': false},
        ],
        'password' => 'matkhau123',
        _ => null,
      };
    });
    await t.pumpWidget(const MaterialApp(home: PasswordsPage()));
    await t.pumpAndSettle();
    // Mạng Wi-Fi không còn trong sổ mẫu (chúng được lưu ở Lịch sử).
    expect(find.text('Nha'), findsNothing);
    expect(find.text('Quan'), findsNothing);
    await t.tap(find.text('Thêm mật khẩu'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget); // chỉ nhập mật khẩu, không hỏi SSID
    await t.enterText(find.byType(TextField), 'matkhau456');
    await t.tap(find.text('Lưu'));
    await t.pumpAndSettle();
    final save = calls.lastWhere((c) => c.method == 'set');
    expect(save.arguments, {'key': 'passwordBook', 'value': '["matkhau456"]'});
    expect(find.text('matkhau456'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('sổ mật khẩu: thêm mật khẩu trùng thì báo, không ghi', (t) async {
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      calls.add(c);
      // Sổ đã có sẵn 'matkhau456'.
      return switch (c.method) {
        'list' => [],
        'get' => (c.arguments as Map)['key'] == 'passwordBook' ? '["matkhau456"]' : null,
        _ => null,
      };
    });
    await t.pumpWidget(const MaterialApp(home: PasswordsPage()));
    await t.pumpAndSettle();

    // Trùng với mục đã có trong sổ.
    await t.tap(find.text('Thêm mật khẩu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'matkhau456');
    await t.tap(find.text('Lưu'));
    await t.pumpAndSettle();
    expect(find.text('Mật khẩu này đã có trong sổ'), findsOneWidget);

    // Trùng với mật khẩu thông dụng.
    await t.tap(find.text('Thêm mật khẩu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), commonPasswords.first);
    await t.tap(find.text('Lưu'));
    await t.pumpAndSettle();
    expect(find.text('Mật khẩu này đã có trong sổ'), findsOneWidget);

    // Không có lần ghi nào xuống sổ.
    expect(calls.where((c) => c.method == 'set'), isEmpty);
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('sổ mật khẩu: danh sách mật khẩu thông dụng và chép nhanh', (t) async {
    for (final p in commonPasswords) {
      expect(passwordError('WPA2', p), isNull, reason: p);
    }
    expect(commonPasswords, contains('12344321'));
    String? clip;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
      return c.method == 'list' ? [] : null;
    });
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') clip = (c.arguments as Map)['text'];
      return null;
    });
    await t.pumpWidget(const MaterialApp(home: PasswordsPage()));
    await t.pumpAndSettle();
    expect(find.text('Mật khẩu thông dụng (${commonPasswords.length})'), findsOneWidget);
    expect(find.text(commonPasswords.first), findsOneWidget);
    expect(find.byTooltip('Lưu cho mạng'), findsNothing);
    await t.tap(find.text(commonPasswords.first));
    await t.pump();
    expect(clip, commonPasswords.first);
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  Nearby wpa(String s) => Nearby.from({'ssid': s, 'security': 'WPA2', 'level': 3});

  testWidgets('thử mật khẩu: hiện kết quả đúng và sai', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('wifimaster/test'), (_) async => null);
    m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'scanReadiness' => 'ok', // Wi-Fi bật + có 4G nên được phép quét
      'scanState' => <String, Object?>{'running': false, 'paused': false},
      'testPasswords' => null, // bắt đầu quét (chạy nền); kết quả đến qua sự kiện 'done'
      _ => null,
    });
    await t.pumpWidget(MaterialApp(home: ScanPage(networks: [wpa('Nha'), wpa('Quan')])));
    await t.pumpAndSettle();
    await t.tap(find.text('Quét 2 mạng'));
    await t.pump();
    await t.pump();
    await emitTest(t, {
      'type': 'done',
      'results': [
        {'ssid': 'Nha', 'password': 'matkhau123', 'status': 'matched'},
        {'ssid': 'Quan', 'password': 'saibet', 'status': 'wrong'},
      ],
    });
    await t.pumpAndSettle();
    expect(find.text('Mật khẩu đúng'), findsOneWidget);
    expect(find.text('Nha'), findsOneWidget);
    expect(find.text('matkhau123'), findsOneWidget);
    expect(find.text('1 mạng thử nhưng sai mật khẩu'), findsOneWidget);
  });

  testWidgets('thử mật khẩu: dừng giữa chừng vẫn giữ kết quả đã có', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    var cancelled = false;
    m.setMockMethodCallHandler(const MethodChannel('wifimaster/test'), (_) async => null);
    m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async => switch (c.method) {
      'scanReadiness' => 'ok',
      'scanState' => <String, Object?>{'running': false, 'paused': false},
      'testPasswords' => null,
      'cancelTest' => () { cancelled = true; return null; }(),
      _ => null,
    });
    await t.pumpWidget(MaterialApp(home: ScanPage(networks: [wpa('Nha')])));
    await t.pumpAndSettle();
    await t.tap(find.text('Quét 1 mạng'));
    await t.pump();
    await t.pump();
    // Đang chạy: có nút Dừng, chưa có kết quả.
    expect(find.text('Dừng'), findsOneWidget);
    expect(find.text('Mật khẩu đúng'), findsNothing);
    await t.tap(find.byIcon(Icons.stop)); // nút điều khiển là icon, nhãn chỉ để mô tả
    await t.pump();
    expect(cancelled, isTrue);
    // Native (mô phỏng): sau khi dừng, phát sự kiện done kèm mạng đã thử xong.
    await emitTest(t, {
      'type': 'done',
      'results': [
        {'ssid': 'Nha', 'password': 'matkhau123', 'status': 'matched'},
      ],
    });
    await t.pumpAndSettle();
    // Sau khi dừng: hiện mạng đã thử thành công, có ghi chú và nút Đóng.
    expect(find.text('Đã dừng. Các mật khẩu tìm được dưới đây đã lưu và dùng được.'), findsOneWidget);
    expect(find.text('matkhau123'), findsOneWidget);
    expect(find.text('Đóng'), findsOneWidget);
  });

  for (final (code, title, history) in [('en', 'Settings', 'History'), ('ko', '설정', '기록')]) {
    testWidgets('đổi ngôn ngữ sang $code', (t) async {
      final m = t.binding.defaultBinaryMessenger;
      final sets = <Object?>[];
      m.setMockMethodCallHandler(const MethodChannel('wifimaster/events'), (_) async => null);
      m.setMockMethodCallHandler(const MethodChannel('wifimaster'), (c) async {
        if (c.method == 'set') sets.add(c.arguments);
        return switch (c.method) {
          'status' => {'platform': 'android', 'permission': true, 'wifiOn': true, 'locationOn': true, 'monitor': true, 'notify': true, 'autoSwitch': true, 'scanAlways': false},
          'list' => [],
          _ => null,
        };
      });
      await t.pumpWidget(const App());
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Cài đặt'));
      await t.pumpAndSettle();
      await t.tap(find.text(languages[code]!));
      await t.pumpAndSettle();
      expect(sets.single, {'key': 'language', 'value': code});
      expect(find.text(title), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text(history), findsOneWidget);
    });
  }
}
