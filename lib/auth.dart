import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'backend.dart';

/// Current authentication state. UI listens to this.
class AuthState {
  final AuthUser? user;

  /// True once the initial stored-session load has finished.
  final bool ready;

  const AuthState({this.user, this.ready = false});

  bool get signedIn => user != null;
}

final ValueNotifier<AuthState> authState = ValueNotifier(const AuthState());

/// Whether Google sign-in can work here. iOS still needs its own OAuth client
/// (GIDClientID + URL scheme in Info.plist); without it the SDK crashes the app.
bool get authConfigured => kGoogleServerClientId.isNotEmpty && defaultTargetPlatform != TargetPlatform.iOS;

const _storage = FlutterSecureStorage();
const _kToken = 'jwt';
const _kUser = 'user';
final _backend = BackendApi();

String? _token;

/// The current app session token (Bearer), or null if signed out.
String? get authToken => _token;

/// Load any stored session. Call once at startup.
Future<void> initAuth() async {
  try {
    final t = await _storage.read(key: _kToken).timeout(const Duration(seconds: 5));
    final u = await _storage.read(key: _kUser).timeout(const Duration(seconds: 5));
    if (t != null && u != null) {
      final user = AuthUser.fromJson(jsonDecode(u) as Map<String, dynamic>);
      _token = t;
      authState.value = AuthState(user: user, ready: true);
      return;
    }
  } catch (_) {
    // Unreadable session: start signed out.
  }
  authState.value = const AuthState(ready: true);
}

Future<void>? _google;

/// GoogleSignIn.initialize must run exactly once; retried only if it failed.
Future<void> _initGoogle() async {
  try {
    await (_google ??= GoogleSignIn.instance.initialize(serverClientId: kGoogleServerClientId));
  } catch (_) {
    _google = null;
    rethrow;
  }
}

enum SignInResult { ok, cancelled, unavailable, failed }

/// Interactive Google sign-in, which is also sign-up: the backend creates the
/// account the first time. Only [SignInResult.ok] once our own session exists.
Future<SignInResult> signIn() async {
  if (!authConfigured) return SignInResult.unavailable;
  try {
    await _initGoogle();
    if (!GoogleSignIn.instance.supportsAuthenticate()) return SignInResult.unavailable;
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) return SignInResult.failed;
    final res = await _backend.authGoogle(idToken).timeout(const Duration(seconds: 20));
    await _storage.write(key: _kToken, value: res.token);
    await _storage.write(key: _kUser, value: jsonEncode(res.user.toJson()));
    _token = res.token;
    authState.value = AuthState(user: res.user, ready: true);
    return SignInResult.ok;
  } on GoogleSignInException catch (e) {
    debugPrint('Google sign-in: ${e.code.name} ${e.description ?? ''}');
    return e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted
        ? SignInResult.cancelled
        : SignInResult.failed;
  } catch (e) {
    debugPrint('Sign-in failed: ${e.runtimeType}');
    return SignInResult.failed;
  }
}

Future<void> signOut() async {
  _token = null;
  authState.value = const AuthState(ready: true);
  try {
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kUser);
  } catch (_) {}
  if (!authConfigured) return;
  try {
    await _initGoogle();
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
}
