import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'backend.dart';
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
    );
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

/// Ngừng chia sẻ; true nếu thành công.
Future<bool> unshareWifi(String ssid) async {
  final t = authToken;
  final id = myShared.value[ssid];
  if (t == null || id == null) return false;
  try {
    await _backend.unshare(t, id);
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
