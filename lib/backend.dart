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

  /// Report tallies, each from distinct accounts and devices. Wrong-password and
  /// gone reports older than the last successful connect are not counted.
  final int weakReports, wrongPasswordReports, goneReports;

  /// This user's report reason ([ReportReason.id]), or null.
  final String? myReport;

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
    this.weakReports = 0,
    this.wrongPasswordReports = 0,
    this.goneReports = 0,
    this.myReport,
  });

  /// Net quality score shown on the map.
  int get score => upvotes - downvotes;

  /// Map colour: 3 "weak" reports turn the pin red.
  bool get weak => weakReports >= kWeakToFlag;

  /// Map colour: any "wrong password" report turns the pin yellow.
  bool get wrongPassword => wrongPasswordReports > 0;

  /// Map style: any "gone" report fades the pin (3 delete it on the server).
  bool get maybeGone => goneReports > 0;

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
    weakReports: weakReports,
    wrongPasswordReports: wrongPasswordReports,
    goneReports: goneReports,
    myReport: myReport,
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
    weakReports: ((j['reports'] as Map?)?['weak'] as num?)?.toInt() ?? 0,
    wrongPasswordReports: ((j['reports'] as Map?)?['wrongPassword'] as num?)?.toInt() ?? 0,
    goneReports: ((j['reports'] as Map?)?['gone'] as num?)?.toInt() ?? 0,
    myReport: j['myReport'] as String?,
  );
}

/// "Weak" reports (distinct accounts + devices) that turn a pin red.
const kWeakToFlag = 3;

/// "Gone" reports that delete a network (enforced by the server).
const kGoneToDelete = 3;

/// Report reasons the server accepts.
enum ReportReason {
  weak('weak'),
  wrongPassword('wrong_password'),
  gone('gone');

  final String id;
  const ReportReason(this.id);
}

/// Outcome of a report: [network] is the updated record, null when [deleted].
class ReportResult {
  final bool deleted;
  final SharedNetwork? network;
  const ReportResult(this.deleted, this.network);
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

  /// Report a network. One report per account and per device: 409 when this
  /// phone already reported it from another account.
  Future<ReportResult> report(String token, int id, ReportReason reason, String deviceId) async {
    final m = _decode(await _client.post(
      Uri.parse('$kBackendBaseUrl/networks/$id/report'),
      headers: _auth(token, json: true),
      body: jsonEncode({'reason': reason.id, 'deviceId': deviceId}),
    )) as Map<String, dynamic>;
    final n = m['network'];
    return ReportResult(m['deleted'] == true, n == null ? null : SharedNetwork.fromJson(n as Map<String, dynamic>));
  }

  /// Take back this user's report; returns the updated record.
  Future<SharedNetwork> unreport(String token, int id) async => SharedNetwork.fromJson(
    _decode(await _client.delete(Uri.parse('$kBackendBaseUrl/networks/$id/report'), headers: _auth(token)))
        as Map<String, dynamic>,
  );

  /// Stop sharing (drops this user's vouch).
  Future<void> unshare(String token, int id) async =>
      _decode(await _client.delete(Uri.parse('$kBackendBaseUrl/networks/$id'), headers: _auth(token)));

  /// The built-in common passwords (public; the server owns this list).
  Future<List<String>> commonPasswords() async {
    final r = await _client.get(Uri.parse('$kBackendBaseUrl/passwords/common'));
    return [for (final p in _decode(r) as List) p as String];
  }

  /// The user's sample passwords for the scanner (newest first, no SSID).
  Future<List<String>> samplePasswords(String token) async {
    final r = await _client.get(Uri.parse('$kBackendBaseUrl/passwords'), headers: _auth(token));
    return [for (final p in _decode(r) as List) p as String];
  }

  /// Add a sample password; returns the full list. A duplicate (already in the
  /// book, or one of [commonPasswords]) throws [BackendException] 409.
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

  /// The user's own saved-network backup (full records: ssid, password,
  /// security, location, stats). Private to the owner.
  Future<List<Map<String, dynamic>>> savedNetworks(String token) async {
    final r = await _client.get(Uri.parse('$kBackendBaseUrl/backup/networks'), headers: _auth(token));
    return [for (final m in _decode(r) as List) Map<String, dynamic>.from(m as Map)];
  }

  /// Merge the given records into the account backup (never destructive);
  /// returns the full merged list.
  Future<List<Map<String, dynamic>>> pushSavedNetworks(String token, List<Map<String, dynamic>> networks) async {
    final r = await _client.put(
      Uri.parse('$kBackendBaseUrl/backup/networks'),
      headers: _auth(token, json: true),
      body: jsonEncode({'networks': networks}),
    );
    return [for (final m in _decode(r) as List) Map<String, dynamic>.from(m as Map)];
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
