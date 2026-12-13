import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Mã độc nhất của điện thoại, để máy chủ phân biệt báo cáo từ các máy khác nhau
/// (một máy đăng nhập nhiều tài khoản vẫn chỉ tính một lần).
///
/// Android: ANDROID_ID (giữ nguyên khi cài lại app). iOS: identifierForVendor.
/// Lưu vào kho bảo mật (Keychain trên iOS còn giữ sau khi gỡ app), nên mã không đổi
/// dù hệ điều hành cấp mã mới. Không đọc được thì tạo mã ngẫu nhiên rồi lưu lại.
/// Máy chủ chỉ lưu bản băm SHA-256 của mã này.
Future<String> deviceId() => _id ??= _load();

Future<String>? _id;
const _storage = FlutterSecureStorage();
const _key = 'device_id';
const _ch = MethodChannel('wifimaster');

Future<String> _load() async {
  try {
    final saved = await _storage.read(key: _key).timeout(const Duration(seconds: 5));
    if (saved != null && saved.length >= 8) return saved;
  } catch (_) {
    // Kho hỏng: lấy lại từ hệ điều hành.
  }
  String? id;
  try {
    id = await _ch.invokeMethod<String>('deviceId');
  } on PlatformException {
    // Bên dưới tạo mã ngẫu nhiên.
  } on MissingPluginException {
    // Như trên.
  }
  // Một số máy cũ trả về mã giả giống nhau cho mọi máy.
  if (id == null || id.length < 8 || id == '9774d56d682e549c') {
    final r = Random.secure();
    id = 'r-${List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  }
  try {
    await _storage.write(key: _key, value: id);
  } catch (_) {
    // Không lưu được: lần sau đọc lại từ hệ điều hành (Android cho cùng mã).
  }
  return id;
}
