import 'dart:async';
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

/// Whether Google sign-in has been configured (serverClientId filled in).
bool get authConfigured => kGoogleServerClientId.isNotEmpty;

const _storage = FlutterSecureStorage();
const _kToken = 'jwt';
const _kUser = 'user';
final _backend = BackendApi();

String? _token;

/// The current app session token (Bearer), or null if signed out.
String? get authToken => _token;

/// Load any stored session, then wire up Google Sign-In. Call once at startup.
Future<void> initAuth() async {
  try {
    final t = await _storage.read(key: _kToken);
    final u = await _storage.read(key: _kUser);
    if (t != null && u != null) {
      _token = t;
      authState.value = AuthState(
        user: AuthUser.fromJson(jsonDecode(u) as Map<String, dynamic>),
        ready: true,
      );
    } else {
      authState.value = const AuthState(ready: true);
    }
  } catch (_) {
    authState.value = const AuthState(ready: true);
  }

  if (!authConfigured) return;

  try {
    await GoogleSignIn.instance.initialize(serverClientId: kGoogleServerClientId);
    GoogleSignIn.instance.authenticationEvents.listen(
      _onAuthEvent,
      onError: (_) {},
    );
    final attempt = GoogleSignIn.instance.attemptLightweightAuthentication();
    if (attempt != null) unawaited(attempt);
  } catch (_) {
    // Keep any stored session usable even if Google init fails.
  }
}

Future<void> _onAuthEvent(GoogleSignInAuthenticationEvent event) async {
  switch (event) {
    case GoogleSignInAuthenticationEventSignIn(:final user):
      final idToken = user.authentication.idToken;
      if (idToken == null) return;
      try {
        final res = await _backend.authGoogle(idToken);
        _token = res.token;
        await _storage.write(key: _kToken, value: res.token);
        await _storage.write(key: _kUser, value: jsonEncode(res.user.toJson()));
        authState.value = AuthState(user: res.user, ready: true);
      } catch (_) {
        // Keep previous state on backend failure.
      }
    case GoogleSignInAuthenticationEventSignOut():
      await _clear();
  }
}

/// Start interactive Google sign-in. The actual session is set by the
/// authentication event handler. Returns false if not configured/unsupported.
Future<bool> signIn() async {
  if (!authConfigured) return false;
  try {
    if (!GoogleSignIn.instance.supportsAuthenticate()) return false;
    await GoogleSignIn.instance.authenticate();
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> signOut() async {
  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
  await _clear();
}

Future<void> _clear() async {
  _token = null;
  await _storage.delete(key: _kToken);
  await _storage.delete(key: _kUser);
  authState.value = const AuthState(ready: true);
}
