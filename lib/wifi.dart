import 'dart:math';

import 'package:flutter/services.dart';

import 'backend.dart';
import 'l10n.dart';

class Wifi {
  final String ssid, security;
  final bool hasPassword;
  final DateTime? connected, located;
  final double? lat, lng, accuracy;
  final String? address;

  /// Khác null: mạng người dùng khác chia sẻ lên bản đồ chung, không nằm trong lịch sử của máy.
  final SharedNetwork? shared;

  /// Mạng trong lịch sử của máy trùng với một bản ghi cộng đồng (cùng tên, gần đó):
  /// để vote / báo cáo và tô màu ghim theo báo cáo.
  final SharedNetwork? match;

  /// Bản ghi cộng đồng của điểm này, dù là mạng của người khác hay mạng trong lịch sử.
  SharedNetwork? get community => shared ?? match;

  /// Bản sao gắn [n] làm [match].
  Wifi linked(SharedNetwork? n) => Wifi._copy(this, n);

  Wifi._copy(Wifi o, this.match)
    : ssid = o.ssid,
      security = o.security,
      hasPassword = o.hasPassword,
      connected = o.connected,
      located = o.located,
      lat = o.lat,
      lng = o.lng,
      accuracy = o.accuracy,
      address = o.address,
      shared = o.shared;

  Wifi.from(Map m)
    : ssid = m['ssid'],
      security = m['security'] ?? '',
      hasPassword = m['hasPassword'] ?? false,
      connected = m['connected'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(m['connected']),
      located = m['located'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['located']),
      lat = (m['lat'] as num?)?.toDouble(),
      lng = (m['lng'] as num?)?.toDouble(),
      accuracy = (m['accuracy'] as num?)?.toDouble(),
      address = m['address'],
      shared = null,
      match = null;

  Wifi.community(SharedNetwork n)
    : ssid = n.ssid,
      security = n.security ?? '',
      hasPassword = n.password.isNotEmpty,
      connected = null,
      located = n.updatedAt,
      lat = n.lat,
      lng = n.lng,
      accuracy = null,
      address = null,
      shared = n,
      match = null;

  /// Vào được ngay: đã có mật khẩu, hoặc là mạng mở.
  bool get usable => hasPassword || security == 'OPEN' || security == 'OWE';

  /// Chia sẻ được bằng mã QR (mạng doanh nghiệp thì không).
  bool get shareable => usable && security != 'EAP';

  /// Lần gần nhất thấy hoặc vào được mạng này.
  DateTime? get updated {
    final (a, b) = (connected, located);
    if (a == null || b == null) return a ?? b;
    return a.isAfter(b) ? a : b;
  }

  bool get hasLocation => lat != null && lng != null;
}

class Nearby {
  final String ssid, security;
  final int level; // 0..4
  Nearby.from(Map m) : ssid = m['ssid'], security = m['security'], level = m['level'];

  bool get needsPassword => const {'WPA2', 'WPA3', 'WEP'}.contains(security);
  bool get supported => !const {'EAP', 'WEP'}.contains(security);
}

/// Xếp danh sách quanh đây: mạng đang kết nối lên đầu, rồi mạng đã có mật khẩu
/// trong app, cuối cùng là mạng còn lại; trong mỗi nhóm xếp theo tín hiệu mạnh trước.
List<Nearby> rankNearby(List<Nearby> list, {String? current, Set<String> known = const {}}) {
  int rank(Nearby n) => n.ssid == current ? 0 : (known.contains(n.ssid) ? 1 : 2);
  return [...list]..sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    final l = b.level.compareTo(a.level);
    return l != 0 ? l : a.ssid.toLowerCase().compareTo(b.ssid.toLowerCase());
  });
}

class Status {
  final bool ios, permission, wifiOn, locationOn, monitor, xiaomi, notify, autoSwitch, scanAlways;
  final String priority;
  final int? tab;
  final String? ssid;
  Status.from(Map m)
    : ios = m['platform'] == 'ios',
      permission = m['permission'],
      wifiOn = m['wifiOn'],
      locationOn = m['locationOn'],
      monitor = m['monitor'],
      xiaomi = m['xiaomi'] == true,
      notify = m['notify'] == true,
      autoSwitch = m['autoSwitch'] == true,
      scanAlways = m['scanAlways'] == true,
      priority = m['priority'] ?? 'BALANCED',
      tab = m['tab'],
      ssid = m['ssid'];
}

String securityLabel(String s) => switch (s) {
  'OPEN' => tr('Mở'),
  'WPA2' => 'WPA/WPA2',
  'OWE' => tr('Mở (mã hoá)'),
  'EAP' => tr('Doanh nghiệp'),
  '' => tr('Không rõ'),
  _ => s,
};

/// So lịch sử trong app với danh sách mạng của máy. Không bao giờ bỏ mạng đang kết nối.
({Map<String, String> add, List<String> remove}) syncPlan(List<Wifi> app, Map<String, String> phone, String? current) {
  final known = {for (final w in app) w.ssid};
  return (
    add: {for (final e in phone.entries) if (!known.contains(e.key)) e.key: e.value},
    remove: [for (final w in app) if (!phone.containsKey(w.ssid) && w.ssid != current) w.ssid],
  );
}

typedef Position = ({double lat, double lng});

/// Vùng bản đồ: nam, tây, bắc, đông (độ).
typedef Area = ({double s, double w, double n, double e});

/// Khoảng cách đường chim bay (công thức haversine), tính bằng mét.
double distanceMeters(Position a, Position b) {
  double rad(double d) => d * pi / 180;
  final h = pow(sin(rad(b.lat - a.lat) / 2), 2) +
      cos(rad(a.lat)) * cos(rad(b.lat)) * pow(sin(rad(b.lng - a.lng) / 2), 2);
  return 2 * 6371000 * asin(sqrt(min(1, h.toDouble())));
}

String lengthLabel(double m) {
  if (m < 995) return '${(m / 10).round() * 10} m';
  final km = (m / 1000).toStringAsFixed(m < 99950 ? 1 : 0);
  return '${languageCode == 'vi' ? km.replaceAll('.', ',') : km} km';
}

/// [straight]: mét theo đường chim bay. [route]: quãng đường đi thật, null nếu chưa có.
String distanceLabel(double straight, ({double meters, bool foot})? route) {
  if (straight < 20) return tr('Ngay tại đây'); // dưới sai số GPS
  if (route == null) return tr('Cách bạn {0} (đường chim bay)', [lengthLabel(straight)]);
  return route.foot ? tr('Đi bộ {0}', [lengthLabel(route.meters)]) : tr('Đi xe {0}', [lengthLabel(route.meters)]);
}

/// Giờ và ngày: 09:05 10/12/2026.
String timeLabel(DateTime t) {
  String d(int n) => n.toString().padLeft(2, '0');
  return '${d(t.hour)}:${d(t.minute)} ${d(t.day)}/${d(t.month)}/${t.year}';
}

/// Thời gian viết gọn: 59p, 1h13p.
String durationShort(double seconds) {
  final m = (seconds / 60).ceil();
  return m < 60 ? tr('{0}p', [m]) : tr('{0}h{1}p', [m ~/ 60, m % 60]);
}

/// Null nếu hợp lệ.
String? passwordError(String security, String p) {
  if (security == 'WPA2' && (p.length < 8 || p.length > 63)) return tr('Mật khẩu phải từ 8 đến 63 ký tự');
  if (p.isEmpty && (security == 'WPA3' || security == 'WEP')) return tr('Hãy nhập mật khẩu');
  return null;
}

/// Kết quả thử một mật khẩu cho một mạng.
class PasswordTestResult {
  final String ssid, password;
  final String status; // 'matched' | 'wrong' | 'unsupported' | 'skipped' | 'error'
  final String? message;
  const PasswordTestResult({required this.ssid, required this.password, required this.status, this.message});

  bool get matched => status == 'matched';
  bool get unsupported => status == 'unsupported';
}

/// Tiến độ của lần thử: đã xong [done]/[total] mạng, đang thử mạng [current] với mật khẩu [password];
/// [pwDone]/[pwTotal] là số mật khẩu đã thử trên tổng số mật khẩu sẽ thử của cả lần quét.
class PasswordTestProgress {
  final int done, total, pwDone, pwTotal;
  final String current, password;
  const PasswordTestProgress({
    required this.done,
    required this.total,
    required this.current,
    this.password = '',
    this.pwDone = 0,
    this.pwTotal = 0,
  });
}

/// Một mạng vừa được dò ra mật khẩu trong lúc quét (báo ngay khi khớp).
class PasswordTestFound {
  final String ssid, password;
  const PasswordTestFound({required this.ssid, required this.password});
}

/// Một sự kiện trên luồng quét: tiến độ, một mạng vừa tìm được, hoặc kết quả cuối khi quét xong/dừng.
class PasswordTestEvent {
  final PasswordTestProgress? progress;
  final PasswordTestFound? found;
  final List<PasswordTestResult>? done; // không null khi quét kết thúc (hoặc bị dừng)
  const PasswordTestEvent({this.progress, this.found, this.done});
}

PasswordTestResult _resultFrom(Map m) => PasswordTestResult(
      ssid: m['ssid'] as String? ?? '',
      password: m['password'] as String? ?? '',
      status: m['status'] as String? ?? 'error',
      message: m['message'] as String?,
    );

/// Ảnh chụp trạng thái quét để gắn lại giao diện khi mở lại app.
class ScanState {
  final bool running, paused;
  final PasswordTestProgress? progress;
  final List<PasswordTestFound> found;
  final List<PasswordTestResult>? results;
  const ScanState({required this.running, required this.paused, this.progress, this.found = const [], this.results});

  static ScanState from(Map m) {
    final p = m['progress'] as Map?;
    final res = m['results'] as List?;
    return ScanState(
      running: m['running'] as bool? ?? false,
      paused: m['paused'] as bool? ?? false,
      progress: p == null
          ? null
          : PasswordTestProgress(
              done: (p['done'] as num?)?.toInt() ?? 0,
              total: (p['total'] as num?)?.toInt() ?? 0,
              current: p['current'] as String? ?? '',
              password: p['password'] as String? ?? '',
              pwDone: (p['pwDone'] as num?)?.toInt() ?? 0,
              pwTotal: (p['pwTotal'] as num?)?.toInt() ?? 0,
            ),
      found: [
        for (final f in (m['found'] as List? ?? const []))
          PasswordTestFound(ssid: f['ssid'] as String? ?? '', password: f['password'] as String? ?? ''),
      ],
      results: res == null ? null : [for (final r in res) _resultFrom(r as Map)],
    );
  }
}

/// Cầu nối tới code native (Kotlin / Swift).
class Api {
  static const _ch = MethodChannel('wifimaster');
  static final changes = const EventChannel('wifimaster/events').receiveBroadcastStream();
  static final _testProgress = const EventChannel('wifimaster/test').receiveBroadcastStream();

  static Future<Status> status() async => Status.from(await _ch.invokeMethod('status'));
  static Future<void> invoke(String method) => _ch.invokeMethod(method);
  static Future<String> language() async => await _ch.invokeMethod('language') ?? 'system';
  static Future<String?> get(String key) => _ch.invokeMethod('get', {'key': key});
  static Future<void> set(String key, Object value) => _ch.invokeMethod('set', {'key': key, 'value': value});
  static Future<bool> requestPermission() async => await _ch.invokeMethod('requestPermission') ?? false;
  static Future<List<Wifi>> list() async =>
      [for (final m in await _ch.invokeMethod<List>('list') ?? []) Wifi.from(m)];
  /// Chỉ có trên Android: các mạng máy đã lưu (tên -> loại bảo mật). Rỗng nếu không đọc được.
  static Future<Map<String, String>> saved() async =>
      await _ch.invokeMapMethod<String, String>('saved') ?? const {};
  static Future<void> sync(Map<String, String> add, List<String> remove) =>
      _ch.invokeMethod('sync', {'add': add, 'remove': remove});
  static Future<String?> password(String ssid) => _ch.invokeMethod('password', {'ssid': ssid});
  /// Số mạng đã lưu dùng mỗi mật khẩu (mật khẩu -> số lần). Dùng để thống kê
  /// mật khẩu mẫu nào mở được nhiều mạng nhất và ưu tiên quét chúng trước.
  static Future<Map<String, int>> passwordCounts() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('passwordCounts');
    return {for (final e in (m ?? const {}).entries) e.key: (e.value as num).toInt()};
  }
  static Future<void> setPassword(String ssid, String p) =>
      _ch.invokeMethod('setPassword', {'ssid': ssid, 'password': p});
  /// Thêm/cập nhật một mục trong sổ mật khẩu (giữ nguyên vị trí nếu đã có).
  static Future<void> saveNetwork(String ssid, String security, String p) =>
      _ch.invokeMethod('saveNetwork', {'ssid': ssid, 'security': security, 'password': p});
  static Future<void> delete(String ssid) => _ch.invokeMethod('delete', {'ssid': ssid});
  /// Mọi bản ghi mạng đã lưu kèm mật khẩu (đã giải mã), để sao lưu lên tài khoản. Chỉ Android.
  static Future<List<Map<String, dynamic>>> exportNetworks() async => [
        for (final m in await _ch.invokeListMethod<Map>('exportNetworks') ?? const [])
          Map<String, dynamic>.from(m),
      ];
  /// Khôi phục/hợp nhất các bản ghi mạng từ sao lưu tài khoản vào máy. Chỉ Android.
  static Future<void> importNetworks(List<Map<String, dynamic>> networks) =>
      _ch.invokeMethod('importNetworks', {'networks': networks});
  /// Chỉ có trên iOS. Làm điện thoại quên mạng: 'ok', 'failed', hoặc 'settings' nếu người dùng phải tự làm trong Cài đặt.
  static Future<String> forget(String ssid) async => await _ch.invokeMethod('forget', {'ssid': ssid}) ?? 'failed';
  static Future<bool> locate(String ssid) async => await _ch.invokeMethod('locate', {'ssid': ssid}) ?? false;
  static Future<Position?> position() async {
    final m = await _ch.invokeMethod<Map>('position');
    return m == null ? null : (lat: (m['lat'] as num).toDouble(), lng: (m['lng'] as num).toDouble());
  }

  /// Tra địa chỉ của [w] bằng dịch vụ của hệ điều hành và lưu lại; null nếu không tra được.
  static Future<String?> address(Wifi w) =>
      _ch.invokeMethod('address', {'ssid': w.ssid, 'lat': w.lat, 'lng': w.lng});

  static Future<List<Nearby>> scan() async =>
      [for (final m in await _ch.invokeMethod<List>('scan') ?? []) Nearby.from(m)];
  static Future<String> connect(String ssid, String security, String p) async =>
      await _ch.invokeMethod('connect', {'ssid': ssid, 'security': security, 'password': p});
  static Future<String> connectSystem(String ssid, String security, String p) async =>
      await _ch.invokeMethod('connectSystem', {'ssid': ssid, 'security': security, 'password': p});
  static Future<void> remember(String ssid, String p) =>
      _ch.invokeMethod('remember', {'ssid': ssid, 'password': p});

  /// Bắt đầu quét mật khẩu cho [targets] (null = mọi mạng WPA chưa có mật khẩu). Quét chạy trong
  /// foreground service nên vẫn tiếp tục khi tắt màn hình / rời app; tiến độ, mạng tìm được và kết
  /// quả cuối đến qua [passwordTestEvents] (sự kiện 'done' mang kết quả). Trả về ngay.
  static Future<void> testPasswords({List<String>? targets}) =>
      _ch.invokeMethod('testPasswords', {'targets': targets});

  /// Trạng thái quét hiện tại, để gắn lại giao diện khi mở lại app (null nếu chưa từng quét).
  static Future<ScanState> scanState() async {
    final m = await _ch.invokeMapMethod<String, dynamic>('scanState');
    return ScanState.from(m ?? const {});
  }

  static Future<void> cancelPasswordTest() => _ch.invokeMethod('cancelTest');
  static Future<void> pausePasswordTest() => _ch.invokeMethod('pauseTest');
  static Future<void> resumePasswordTest() => _ch.invokeMethod('resumeTest');
  static Future<void> nextPasswordNetwork() => _ch.invokeMethod('nextTest'); // Mạng kế
  static Future<void> prevPasswordNetwork() => _ch.invokeMethod('prevTest'); // Mạng trước
  /// Mức sẵn sàng để quét (Android): 'ok' | 'wifi_off' | 'no_cellular'.
  /// wifi_off: phải bật Wi-Fi mới quét được. no_cellular: nên bật 4G kẻo mất Internet khi quét.
  static Future<String> scanReadiness() async => await _ch.invokeMethod('scanReadiness') ?? 'ok';

  /// App có đang được miễn tối ưu pin không. Nếu không, quét nền hay bị MIUI/Doze dừng.
  static Future<bool> batteryUnrestricted() async =>
      await _ch.invokeMethod('batteryUnrestricted') ?? true;

  /// Mở hộp thoại hệ thống xin miễn tối ưu pin cho app.
  static Future<void> requestBatteryUnrestricted() => _ch.invokeMethod('requestBatteryUnrestricted');

  /// Quên các mật khẩu đã thử-sai cho MỘT mạng, để lần quét sau thử lại từ đầu.
  /// Trả về số mật khẩu đã quên.
  static Future<int> clearPasswordCache(String ssid) async =>
      await _ch.invokeMethod<int>('clearPwCache', {'ssid': ssid}) ?? 0;

  /// Quên toàn bộ mật khẩu đã thử-sai của mọi mạng.
  static Future<void> clearAllPasswordCache() => _ch.invokeMethod('clearAllPwCache');

  /// Shizuku (chỉ Android): notInstalled | notRunning | needPermission | ready | unsupported.
  static Future<String> shizukuStatus() async => await _ch.invokeMethod('shizukuStatus') ?? 'notInstalled';
  /// Mở app Shizuku, hoặc trang tải nếu chưa cài.
  static Future<void> openShizuku() => _ch.invokeMethod('openShizuku');
  /// Xin quyền Shizuku; true nếu được cấp.
  static Future<bool> shizukuPermission() async => await _ch.invokeMethod('shizukuPermission') ?? false;
  /// Đọc Wi-Fi đã lưu (kèm mật khẩu) qua Shizuku và nạp vào app; trả số mạng đã nạp.
  static Future<int> shizukuSync() async => await _ch.invokeMethod('shizukuSync') ?? 0;

  /// Tiến độ lần thử mật khẩu, phát từ phía native.
  /// Luồng sự kiện quét: mỗi phần tử là tiến độ (đang thử mật khẩu nào) hoặc một mạng vừa tìm được.
  static Stream<PasswordTestEvent> get passwordTestEvents => _testProgress.map((e) {
        final m = e as Map;
        if (m['type'] == 'found') {
          return PasswordTestEvent(
            found: PasswordTestFound(
              ssid: m['ssid'] as String? ?? '',
              password: m['password'] as String? ?? '',
            ),
          );
        }
        if (m['type'] == 'done') {
          return PasswordTestEvent(
            done: [for (final r in (m['results'] as List? ?? const [])) _resultFrom(r as Map)],
          );
        }
        return PasswordTestEvent(
          progress: PasswordTestProgress(
            done: m['done'] as int? ?? 0,
            total: m['total'] as int? ?? 0,
            current: m['current'] as String? ?? '',
            password: m['password'] as String? ?? '',
            pwDone: m['pwDone'] as int? ?? 0,
            pwTotal: m['pwTotal'] as int? ?? 0,
          ),
        );
      });
  static Future<void> setMonitor(bool on) => _ch.invokeMethod('setMonitor', {'on': on});
  static Future<void> openMap(Wifi w) =>
      _ch.invokeMethod('openMap', {'lat': w.lat, 'lng': w.lng, 'label': w.ssid});
  static Future<void> open(String what) => _ch.invokeMethod('open$what');

  static Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
}
