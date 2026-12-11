import 'dart:convert';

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
final _backend = BackendApi();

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
      if (!onServer.contains(p)) merged = await _backend.addSamplePassword(token, p);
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
