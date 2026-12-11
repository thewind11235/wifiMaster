import 'dart:convert';

import 'package:http/http.dart' as http;

/// Base URL of the wifiMaster backend (Cloudflare Tunnel → Docker on the Mac).
const String kBackendBaseUrl = 'https://api.wifimaster.npycorp.com';

/// Web OAuth client ID from Google Cloud Console, used as the Google
/// Sign-In `serverClientId` so the ID token's audience matches the backend.
/// Fill this in after creating the OAuth clients (see backend README).
const String kGoogleServerClientId = '';

/// A signed-in user as returned by the backend.
class AuthUser {
  final int id;
  final String? email;
  final String? displayName;
  final String? photoUrl;

  const AuthUser({
    required this.id,
    this.email,
    this.displayName,
    this.photoUrl,
  });

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
    id: (j['id'] as num).toInt(),
    email: j['email'] as String?,
    displayName: j['displayName'] as String?,
    photoUrl: j['photoUrl'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'photoUrl': photoUrl,
  };
}

class BackendAuthResult {
  final String token;
  final AuthUser user;
  const BackendAuthResult(this.token, this.user);
}

/// Thin HTTP client for the backend API.
class BackendApi {
  final http.Client _client;
  BackendApi([http.Client? client]) : _client = client ?? http.Client();

  /// Exchange a Google ID token for the app's own session JWT.
  Future<BackendAuthResult> authGoogle(String idToken) async {
    final r = await _client.post(
      Uri.parse('$kBackendBaseUrl/auth/google'),
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({'idToken': idToken}),
    );
    if (r.statusCode != 200) {
      throw Exception('auth/google failed: ${r.statusCode}');
    }
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    return BackendAuthResult(
      m['token'] as String,
      AuthUser.fromJson(m['user'] as Map<String, dynamic>),
    );
  }

  /// Validate a stored session token and return the current user.
  Future<AuthUser?> me(String token) async {
    final r = await _client.get(
      Uri.parse('$kBackendBaseUrl/auth/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    if (r.statusCode == 200) {
      return AuthUser.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
    }
    return null;
  }
}
