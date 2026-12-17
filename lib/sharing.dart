import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'backend.dart';
import 'device_id.dart';
import 'wifi.dart';

/// Mạng mà người dùng đang chia sẻ lên bản đồ chung: tên Wi-Fi -> id trên backend.
final ValueNotifier<Map<String, int>> myShared = ValueNotifier(const {});

final _backend = BackendApi();
bool _wired = false;

/// Gọi một lần lúc khởi động: tải lại danh sách mỗi khi đăng nhập / đăng xuất.
void initSharing() {
  if (_wired) return;
  _wired = true;
  authState.addListener(() => unawaited(refreshShared()));
  unawaited(refreshShared());
}

Future<void> refreshShared() async {
  final t = authToken;
  if (t == null || !authState.value.signedIn) {
    myShared.value = const {};
    community.value = const [];
    _loaded = null;
    return;
  }
  try {
    final list = await _backend.mine(t);
    myShared.value = {for (final n in list) n.ssid: n.id};
  } on BackendException catch (e) {
    if (e.unauthorized) await signOut();
  } catch (_) {
    // Mạng lỗi: giữ danh sách cũ.
  }
}

enum ShareResult { ok, signedOut, noLocation, noPassword, unsupported, failed }

/// Mạng này có thể đưa lên bản đồ chung không (chưa xét đăng nhập).
bool canShare(Wifi w) => w.shareable && w.connected != null && w.hasLocation;

/// Chia sẻ [w] lên bản đồ chung. [password] là mật khẩu đã đọc từ máy ('' với mạng mở).
Future<ShareResult> shareWifi(Wifi w, String password) async {
  final t = authToken;
  if (t == null) return ShareResult.signedOut;
  if (!w.shareable) return ShareResult.unsupported;
  if (!w.hasLocation) return ShareResult.noLocation;
  final open = w.security == 'OPEN' || w.security == 'OWE';
  if (!open && password.isEmpty) return ShareResult.noPassword;
  try {
    final n = await _backend.share(
      t,
      ssid: w.ssid,
      password: open ? '' : password,
      security: w.security,
      lat: w.lat!,
      lng: w.lng!,
    ).timeout(const Duration(seconds: 20));
    myShared.value = {...myShared.value, w.ssid: n.id};
    return ShareResult.ok;
  } on BackendException catch (e) {
    if (e.unauthorized) {
      await signOut();
      return ShareResult.signedOut;
    }
    return ShareResult.failed;
  } catch (_) {
    return ShareResult.failed;
  }
}

/// Chia sẻ nhiều mạng, vài mạng một lúc. [read] đọc mật khẩu từ máy (null: không đọc được).
/// Dừng khi hết phiên đăng nhập hoặc [stopped]; mạng chưa tới lượt không có trong kết quả.
Future<Map<String, ShareResult>> shareMany(
  List<Wifi> list, {
  required Future<String?> Function(Wifi) read,
  Future<ShareResult> Function(Wifi, String) share = shareWifi,
  bool Function()? stopped,
  void Function(int done)? onProgress,
}) async {
  final results = <String, ShareResult>{};
  final queue = list.iterator;
  var signedOut = false;
  Future<void> worker() async {
    while (!signedOut && stopped?.call() != true && queue.moveNext()) {
      final w = queue.current;
      final open = w.security == 'OPEN' || w.security == 'OWE';
      final p = open ? '' : await read(w);
      final r = p == null ? ShareResult.noPassword : await share(w, p);
      results[w.ssid] = r;
      if (r == ShareResult.signedOut) signedOut = true;
      onProgress?.call(results.length);
    }
  }

  await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  return results;
}

/// Ngừng chia sẻ; true nếu thành công.
Future<bool> unshareWifi(String ssid) async {
  final t = authToken;
  final id = myShared.value[ssid];
  if (t == null || id == null) return false;
  try {
    await _backend.unshare(t, id).timeout(const Duration(seconds: 20));
  } on BackendException catch (e) {
    if (e.unauthorized) {
      await signOut();
      return false;
    }
    if (e.status != 404) return false; // 404: đã không còn chia sẻ
  } catch (_) {
    return false;
  }
  myShared.value = {...myShared.value}..remove(ssid);
  return true;
}

/// Mạng cộng đồng chia sẻ trong những vùng đã xem trên bản đồ.
final ValueNotifier<List<SharedNetwork>> community = ValueNotifier(const []);

/// Vùng rộng hơn thế này (độ) thì không tải: quá nhiều điểm, ghim cũng không đọc được.
const maxAreaSpan = 1.0;
const _fresh = Duration(minutes: 2);
const _maxCached = 3000;

final Map<int, SharedNetwork> _cache = {};
({Area area, DateTime at})? _loaded;
int _areaSeq = 0;

bool _inside(Area a, Area b) => a.s >= b.s && a.n <= b.n && a.w >= b.w && a.e <= b.e;

/// Nới vùng ra mỗi bên một nửa, để kéo bản đồ một chút không phải tải lại.
Area grow(Area a) {
  final dy = (a.n - a.s) / 2, dx = (a.e - a.w) / 2;
  return (s: a.s - dy, w: a.w - dx, n: a.n + dy, e: a.e + dx);
}

/// Có cần tải vùng [view] không: chưa đăng nhập, quá rộng, hoặc vừa tải vùng bao nó thì thôi.
bool needsArea(Area view, {DateTime? now, ({Area area, DateTime at})? loaded}) {
  if (view.n - view.s > maxAreaSpan || view.e - view.w > maxAreaSpan) return false;
  final l = loaded;
  if (l == null) return true;
  return !_inside(view, l.area) || (now ?? DateTime.now()).difference(l.at) > _fresh;
}

/// Tải mạng cộng đồng cho vùng đang xem (gọi khi bản đồ dừng di chuyển).
Future<void> loadArea(Area view) async {
  final t = authToken;
  if (t == null || !needsArea(view, loaded: _loaded)) return;
  final area = grow(view);
  final seq = ++_areaSeq;
  try {
    final list = await _backend.inBox(t, area.s, area.w, area.n, area.e);
    if (seq != _areaSeq) return; // vùng mới hơn đang tải
    _loaded = (area: area, at: DateTime.now());
    if (_cache.length > _maxCached) _cache.clear();
    // Bỏ các điểm cũ trong vùng (có thể đã bị ẩn/xoá), rồi thêm kết quả mới.
    _cache.removeWhere((_, n) => n.lat != null && n.lng != null && _inside((s: n.lat!, w: n.lng!, n: n.lat!, e: n.lng!), area));
    for (final n in list) {
      _cache[n.id] = n;
    }
    community.value = List.unmodifiable(_cache.values);
  } on BackendException catch (e) {
    if (e.unauthorized) await signOut();
  } catch (_) {
    // Mất mạng: giữ điểm cũ, lần dừng bản đồ sau thử lại.
  }
}

/// Bỏ một mạng khỏi bản đồ ngay (sau khi báo cáo).
void dropCommunity(int id) {
  if (_cache.remove(id) != null) community.value = List.unmodifiable(_cache.values);
}

/// Mạng cộng đồng để hiện trên bản đồ. Chỉ bỏ điểm đã được đại diện bởi một mạng
/// trong lịch sử (cùng tên VÀ ở gần, ≤[maxMeters]) — tức điểm sẽ được vẽ bằng pin
/// local. Một mạng cộng đồng trùng tên nhưng ở nơi khác (hoặc mạng local trùng tên
/// nhưng KHÔNG có vị trí để vẽ) vẫn được giữ, để không bị mất pin như trên web.
List<Wifi> communityWifis(List<SharedNetwork> all, Iterable<Wifi> local, {double maxMeters = 500}) {
  final located = [for (final w in local) if (w.hasLocation) w];
  bool shownLocally(SharedNetwork n) {
    for (final w in located) {
      if (w.ssid == n.ssid &&
          distanceMeters((lat: w.lat!, lng: w.lng!), (lat: n.lat!, lng: n.lng!)) <= maxMeters) {
        return true;
      }
    }
    return false;
  }

  return [
    for (final n in all)
      if (n.lat != null && n.lng != null && !shownLocally(n)) Wifi.community(n),
  ];
}

/// Bản ghi cộng đồng ứng với mạng [w] trong lịch sử: cùng tên, gần nhất trong [maxMeters].
/// Ưu tiên bản ghi người dùng đang chia sẻ ([mine]: tên -> id).
SharedNetwork? communityMatch(Wifi w, Iterable<SharedNetwork> all, {Map<String, int> mine = const {}, double maxMeters = 500}) {
  if (!w.hasLocation) return null;
  SharedNetwork? best;
  var bestD = maxMeters;
  for (final n in all) {
    if (n.ssid != w.ssid || n.lat == null || n.lng == null) continue;
    if (mine[w.ssid] == n.id) return n;
    final d = distanceMeters((lat: w.lat!, lng: w.lng!), (lat: n.lat!, lng: n.lng!));
    if (d <= bestD) {
      best = n;
      bestD = d;
    }
  }
  return best;
}

/// Thay một điểm trong bộ nhớ đệm bản đồ rồi báo cho các listener (ghim, thẻ).
void _updateCache(SharedNetwork n) {
  if (!_cache.containsKey(n.id)) return;
  _cache[n.id] = n;
  community.value = List.unmodifiable(_cache.values);
}

/// Người dùng vào được bằng mật khẩu chia sẻ: tăng độ tin cậy.
/// [lat]/[lng] (vị trí hiện tại) ghi lại nơi và lúc mạng được dùng gần nhất.
Future<void> confirmShared(int id, {double? lat, double? lng}) async {
  final t = authToken;
  if (t == null) return;
  try {
    await _backend.confirm(t, id, lat: lat, lng: lng);
    final n = _cache[id];
    if (n != null) _updateCache(n.copyWith(lastConnectedAt: DateTime.now(), lat: lat, lng: lng));
  } catch (_) {
    // Không quan trọng: lần sau người khác xác nhận.
  }
}

/// Bình chọn chất lượng một mạng: [value] là 1 (lên), -1 (xuống), 0 (bỏ).
/// Trả về bản ghi mới (đã cập nhật điểm) hoặc null nếu lỗi.
Future<SharedNetwork?> voteShared(int id, int value) async {
  final t = authToken;
  if (t == null) return null;
  try {
    final n = await _backend.vote(t, id, value);
    _updateCache(n);
    return n;
  } catch (_) {
    return null;
  }
}

enum ReportOutcome { ok, deleted, deviceUsed, failed }

/// Báo cáo một mạng (mạng yếu / sai mật khẩu / không tồn tại).
/// Trả về kết quả và bản ghi mới (để đổi màu ghim ngay).
Future<(ReportOutcome, SharedNetwork?)> reportShared(int id, ReportReason reason) async {
  final t = authToken;
  if (t == null) return (ReportOutcome.failed, null);
  try {
    final r = await _backend.report(t, id, reason, await deviceId()).timeout(const Duration(seconds: 20));
    if (r.deleted) {
      dropCommunity(id);
      return (ReportOutcome.deleted, null);
    }
    _updateCache(r.network!);
    return (ReportOutcome.ok, r.network);
  } on BackendException catch (e) {
    if (e.status == 409) return (ReportOutcome.deviceUsed, null);
    if (e.status == 404) dropCommunity(id); // đã bị xoá
    if (e.unauthorized) await signOut();
    return (ReportOutcome.failed, null);
  } catch (_) {
    return (ReportOutcome.failed, null);
  }
}

/// Rút lại báo cáo của mình; trả về bản ghi mới hoặc null nếu lỗi.
Future<SharedNetwork?> unreportShared(int id) async {
  final t = authToken;
  if (t == null) return null;
  try {
    final n = await _backend.unreport(t, id).timeout(const Duration(seconds: 20));
    _updateCache(n);
    return n;
  } catch (_) {
    return null;
  }
}
