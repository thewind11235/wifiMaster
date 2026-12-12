import 'dart:convert';

import 'package:http/http.dart' as http;

/// Base URL of the wifiMaster backend (Cloudflare Tunnel → Docker on the Mac).
/// A path, not api.wifimaster.npycorp.com: Cloudflare's free certificate only
/// covers one subdomain level (*.npycorp.com).
const String kBackendBaseUrl = 'https://wifimaster.npycorp.com/api';

/// Web OAuth client ID from Google Cloud Console, used as the Google
/// Sign-In `serverClientId` so the ID token's audience matches the backend.
/// Fill this in after creating the OAuth clients (see backend README).
const String kGoogleServerClientId = '810435840515-7t648kicc7jk0k6egtuabifre81484bs.apps.googleusercontent.com';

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

class BackendException implements Exception {
  final int status;
  const BackendException(this.status);
  bool get unauthorized => status == 401;
  @override
  String toString() => 'BackendException($status)';
}

/// A Wi-Fi network shared by app users.
class SharedNetwork {
  final int id;
  final String ssid, password;
  final String? security;
  final double? lat, lng;
  final int successCount;
  final int upvotes, downvotes;
  final DateTime updatedAt;

  /// When someone last connected successfully (null if never recorded).
  final DateTime? lastConnectedAt;

  /// The current user shares / vouches for it.
  final bool mine;

  /// This user's quality vote: 1 (up), -1 (down), 0 (none).
  final int myVote;

  const SharedNetwork({
    required this.id,
    required this.ssid,
    required this.password,
    this.security,
    this.lat,
    this.lng,
    required this.successCount,
    this.upvotes = 0,
    this.downvotes = 0,
    required this.updatedAt,
    this.lastConnectedAt,
    required this.mine,
    this.myVote = 0,
  });

  /// Net quality score shown on the map.
  int get score => upvotes - downvotes;

  SharedNetwork copyWith({
    double? lat,
    double? lng,
    int? upvotes,
    int? downvotes,
    DateTime? lastConnectedAt,
    int? myVote,
  }) => SharedNetwork(
    id: id,
    ssid: ssid,
    password: password,
    security: security,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    successCount: successCount,
    upvotes: upvotes ?? this.upvotes,
    downvotes: downvotes ?? this.downvotes,
    updatedAt: updatedAt,
    lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    mine: mine,
    myVote: myVote ?? this.myVote,
  );

  factory SharedNetwork.fromJson(Map<String, dynamic> j) => SharedNetwork(
    id: (j['id'] as num).toInt(),
    ssid: j['ssid'] as String,
    password: j['password'] as String? ?? '',
    security: j['security'] as String?,
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
    successCount: (j['successCount'] as num?)?.toInt() ?? 1,
    upvotes: (j['upvotes'] as num?)?.toInt() ?? 0,
    downvotes: (j['downvotes'] as num?)?.toInt() ?? 0,
    updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ?? DateTime.now(),
    lastConnectedAt: DateTime.tryParse(j['lastConnectedAt'] as String? ?? ''),
    mine: j['mine'] == true,
    myVote: (j['myVote'] as num?)?.toInt() ?? 0,
  );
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

  Map<String, String> _auth(String token, {bool json = false}) => {
    'authorization': 'Bearer $token',
    if (json) 'content-type': 'application/json',
  };

  /// Throws [BackendException] for any non-2xx response.
  dynamic _decode(http.Response r) {
    if (r.statusCode < 200 || r.statusCode >= 300) throw BackendException(r.statusCode);
    return r.body.isEmpty ? null : jsonDecode(r.body);
  }

  /// Share a network the user connected to (or vouch for it again).
  Future<SharedNetwork> share(
    String token, {
    required String ssid,
    required String password,
    required String security,
    required double lat,
    required double lng,
  }) async {
    final r = await _client.post(
      Uri.parse('$kBackendBaseUrl/networks'),
      headers: _auth(token, json: true),
      body: jsonEncode({'ssid': ssid, 'password': password, 'security': security, 'lat': lat, 'lng': lng}),
    );
    return SharedNetwork.fromJson(_decode(r) as Map<String, dynamic>);
  }

  /// Networks the user currently shares / vouches for.
  Future<List<SharedNetwork>> mine(String token) async {
    final r = await _client.get(Uri.parse('$kBackendBaseUrl/networks/mine'), headers: _auth(token));
    return [for (final m in _decode(r) as List) SharedNetwork.fromJson(m as Map<String, dynamic>)];
  }

  /// Shared networks inside a bounding box (for the map).
  Future<List<SharedNetwork>> inBox(String token, double minLat, double minLng, double maxLat, double maxLng) async {
    final r = await _client.get(
      Uri.parse('$kBackendBaseUrl/networks').replace(queryParameters: {
        'minLat': '$minLat',
        'minLng': '$minLng',
        'maxLat': '$maxLat',
        'maxLng': '$maxLng',
      }),
      headers: _auth(token),
    );
    return [for (final m in _decode(r) as List) SharedNetwork.fromJson(m as Map<String, dynamic>)];
  }

  /// "I connected too." [lat]/[lng], when given, record where it was last used
  /// (updates the point's position and last-connected time).
  Future<void> confirm(String token, int id, {double? lat, double? lng}) async {
    final loc = lat != null && lng != null;
    _decode(await _client.post(
      Uri.parse('$kBackendBaseUrl/networks/$id/confirm'),
      headers: _auth(token, json: loc),
      body: loc ? jsonEncode({'lat': lat, 'lng': lng}) : null,
    ));
  }

  /// Up/down vote a network's quality. [value] is 1, -1 or 0 (clear).
  Future<SharedNetwork> vote(String token, int id, int value) async {
    final r = await _client.post(
      Uri.parse('$kBackendBaseUrl/networks/$id/vote'),
      headers: _auth(token, json: true),
      body: jsonEncode({'value': value}),
    );
    return SharedNetwork.fromJson(_decode(r) as Map<String, dynamic>);
  }

  Future<void> report(String token, int id, String reason) async => _decode(await _client.post(
    Uri.parse('$kBackendBaseUrl/networks/$id/report'),
    headers: _auth(token, json: true),
    body: jsonEncode({'reason': reason}),
  ));

  /// Stop sharing (drops this user's vouch).
  Future<void> unshare(String token, int id) async =>
      _decode(await _client.delete(Uri.parse('$kBackendBaseUrl/networks/$id'), headers: _auth(token)));

  /// The user's sample passwords for the scanner (newest first, no SSID).
  Future<List<String>> samplePasswords(String token) async {
    final r = await _client.get(Uri.parse('$kBackendBaseUrl/passwords'), headers: _auth(token));
    return [for (final p in _decode(r) as List) p as String];
  }

  /// Add a sample password; returns the full list.
  Future<List<String>> addSamplePassword(String token, String password) async {
    final r = await _client.post(
      Uri.parse('$kBackendBaseUrl/passwords'),
      headers: _auth(token, json: true),
      body: jsonEncode({'password': password}),
    );
    return [for (final p in _decode(r) as List) p as String];
  }

  /// Remove a sample password; returns the full list.
  Future<List<String>> removeSamplePassword(String token, String password) async {
    final r = await _client.delete(
      Uri.parse('$kBackendBaseUrl/passwords'),
      headers: _auth(token, json: true),
      body: jsonEncode({'password': password}),
    );
    return [for (final p in _decode(r) as List) p as String];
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
