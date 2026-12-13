import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'backend.dart';
import 'wifi.dart';

/// The sample-password book: a set of generic candidate passwords (no SSID)
/// the scanner tries. Stored locally in the "passwordBook" setting that the
/// native scanner reads, and synced per account so the app and the web share
/// one list.
///
/// Sync is union-based and best-effort: local-only items are pushed up, then
/// the server list becomes the local cache. Signed out or offline, edits stay
/// local and sync the next time the user is signed in and online.
const _kKey = 'passwordBook';
const _kCommonKey = 'commonPasswords';
final _backend = BackendApi();

/// Các mật khẩu Wi-Fi thông dụng, luôn được thử khi quét, cạnh sổ người dùng tự thêm.
/// Máy chủ giữ danh sách gốc (GET /passwords/common) để app và web chống trùng như nhau;
/// đây là bản đang dùng: bản lưu lần trước, hoặc [builtinCommonPasswords] khi chưa tải được.
List<String> commonPasswords = builtinCommonPasswords;

/// Bản dựng sẵn trong app, dùng khi chưa tải được danh sách từ máy chủ (offline lần đầu).
const builtinCommonPasswords = <String>[
  // Dãy số phổ biến
  '12345678',
  '12345689',
  '123456789',
  '1234567890',
  '987654321',
  '87654321',
  '12341234',
  '12344321',
  '11223344',
  // Số lặp / số phong thuỷ
  '88888888',
  '66666666',
  '66668888',
  '6666!8888',
  '00000000',
  '11111111',
  '99999999',
  '77777777',
  '55555555',
  '22222222',
  // Phổ biến toàn cầu
  'password',
  'password1',
  'password123',
  'qwerty123',
  'qwertyui',
  'Aa123456',
  'Pass@123',
  'Admin@123',
  'admin123',
  'welcome1',
  'iloveyou',
  // Phổ biến tại Việt Nam
  'hoilamgi',
  'hoilamchi',
  'khongbiet',
  'khongmatkhau',
  'khongcopass',
  'anhyeuem',
  'emyeuanh',
  'camonquykhach',
  'bundaungon',
  'thecoffeehouse',
  'dookkivietnam',
];

/// Lúc khởi động: dùng bản đã lưu (nếu có), rồi tải bản mới từ máy chủ.
/// Bản đang dùng luôn được ghi xuống phần native để bộ quét thử.
Future<void> pushCommonPasswords() async {
  try {
    final raw = await Api.get(_kCommonKey);
    final saved = raw == null ? null : _strings(jsonDecode(raw));
    if (saved != null && saved.isNotEmpty) commonPasswords = saved;
  } catch (_) {
    // Bản lưu hỏng: dùng bản dựng sẵn.
  }
  await Api.set(_kCommonKey, jsonEncode(commonPasswords));
  await refreshCommonPasswords();
}

/// Tải danh sách thông dụng từ máy chủ; true nếu có thay đổi.
Future<bool> refreshCommonPasswords() async {
  try {
    final list = await _backend.commonPasswords().timeout(const Duration(seconds: 15));
    if (list.isEmpty || listEquals(list, commonPasswords)) return false;
    commonPasswords = List.unmodifiable(list);
    await Api.set(_kCommonKey, jsonEncode(commonPasswords));
    return true;
  } catch (_) {
    return false; // offline: giữ bản đang dùng
  }
}

List<String>? _strings(Object? v) => v is List ? [for (final e in v) if (e is String && e.isNotEmpty) e] : null;

/// Mật khẩu đã có trong sổ mẫu (của người dùng hoặc trong danh sách thông dụng)?
bool isKnownSample(String p, List<String> book) => book.contains(p) || commonPasswords.contains(p);

/// The local sample-password list (newest first).
Future<List<String>> readLocalPasswordBook() async {
  final raw = await Api.get(_kKey);
  if (raw == null || raw.isEmpty) return [];
  try {
    return [for (final e in jsonDecode(raw) as List) if (e is String && e.isNotEmpty) e];
  } catch (_) {
    return [];
  }
}

Future<void> _writeLocal(List<String> list) => Api.set(_kKey, jsonEncode(list));

/// Push local-only samples to the account, then adopt the server list as the
/// local cache. Returns the resulting list. Keeps the local list unchanged
/// when signed out or when the server can't be reached.
Future<List<String>> syncPasswordBook() async {
  final local = await readLocalPasswordBook();
  final token = authToken;
  if (token == null) return local;
  try {
    final server = await _backend.samplePasswords(token);
    final onServer = server.toSet();
    var merged = server;
    for (final p in local) {
      if (onServer.contains(p) || commonPasswords.contains(p)) continue;
      try {
        merged = await _backend.addSamplePassword(token, p);
      } on BackendException catch (e) {
        if (e.status != 409) rethrow; // trùng (thông dụng / đã có) hoặc sổ đầy: bỏ qua mục này
      }
    }
    await _writeLocal(merged);
    return merged;
  } catch (_) {
    return local; // offline / auth problem: keep what we have
  }
}

/// Add a sample password: update the local cache now, and the account when
/// signed in. Returns the new list.
Future<List<String>> addSamplePassword(String p) async {
  final local = await readLocalPasswordBook();
  final next = [p, ...local.where((e) => e != p)];
  await _writeLocal(next);
  final token = authToken;
  if (token != null) {
    try {
      final server = await _backend.addSamplePassword(token, p);
      await _writeLocal(server);
      return server;
    } on BackendException catch (e) {
      // Trùng trên máy chủ (vd. vừa thêm từ web): lấy lại sổ của tài khoản.
      if (e.status == 409) {
        try {
          final server = await _backend.samplePasswords(token);
          await _writeLocal(server);
          return server;
        } catch (_) {}
      }
    } catch (_) {}
  }
  return next;
}

/// Remove a sample password locally and, when signed in, from the account.
Future<List<String>> removeSamplePassword(String p) async {
  final local = await readLocalPasswordBook();
  final next = [for (final e in local) if (e != p) e];
  await _writeLocal(next);
  final token = authToken;
  if (token != null) {
    try {
      final server = await _backend.removeSamplePassword(token, p);
      await _writeLocal(server);
      return server;
    } catch (_) {}
  }
  return next;
}
