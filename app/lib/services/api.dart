// Client HTTP de l'API Coach212 (Cloudflare Worker).
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8787');

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class AppUser {
  AppUser({required this.id, required this.role, required this.name, required this.email, this.coachId, this.coachName, this.avatarUrl, this.coachAvatarUrl, this.passkeys = 0});
  final String id;
  final String role;
  final String name;
  final String email;
  final String? coachId;
  final String? coachName;
  final String? avatarUrl;
  final String? coachAvatarUrl;
  /// Nombre de passkeys (empreinte / visage) enregistrées pour la connexion web.
  final int passkeys;
  bool get isCoach => role == 'coach';

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        role: j['role'] as String,
        name: j['name'] as String,
        email: j['email'] as String? ?? '',
        coachId: j['coachId'] as String?,
        coachName: (j['coach'] as Map?)?['name'] as String?,
        avatarUrl: j['avatarUrl'] as String?,
        coachAvatarUrl: (j['coach'] as Map?)?['avatarUrl'] as String?,
        passkeys: (j['passkeys'] as num?)?.toInt() ?? 0,
      );

  AppUser copyWith({String? avatarUrl, bool clearAvatar = false, int? passkeys}) => AppUser(
        id: id, role: role, name: name, email: email, coachId: coachId, coachName: coachName,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl), coachAvatarUrl: coachAvatarUrl, passkeys: passkeys ?? this.passkeys,
      );
}

class Api {
  Api({http.Client? client, String? baseUrl}) : _http = client ?? http.Client(), base = baseUrl ?? apiUrl;
  final http.Client _http;
  final String base;
  String? token;

  static const _tokenKey = 'coach212_token';

  Future<void> loadToken() async {
    token = (await SharedPreferences.getInstance()).getString(_tokenKey);
  }

  Future<void> _saveToken(String? t) async {
    token = t;
    final prefs = await SharedPreferences.getInstance();
    if (t == null) {
      await prefs.remove(_tokenKey);
    } else {
      await prefs.setString(_tokenKey, t);
    }
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  dynamic _decode(http.Response r) {
    final body = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 400) {
      throw ApiException(body is Map && body['error'] is String ? body['error'] as String : 'Erreur ${r.statusCode}', r.statusCode);
    }
    return body;
  }

  Future<dynamic> get(String path) async => _decode(await _http.get(Uri.parse('$base$path'), headers: _headers));
  Future<dynamic> put(String path, Object body) async =>
      _decode(await _http.put(Uri.parse('$base$path'), headers: _headers, body: jsonEncode(body)));
  Future<dynamic> post(String path, [Object? body]) async =>
      _decode(await _http.post(Uri.parse('$base$path'), headers: _headers, body: jsonEncode(body ?? {})));
  Future<dynamic> delete(String path) async => _decode(await _http.delete(Uri.parse('$base$path'), headers: _headers));

  // ----- Auth -----
  Future<AppUser> _auth(String path, Map<String, dynamic> body) async {
    final r = await post(path, body);
    await _saveToken(r['token'] as String);
    return AppUser.fromJson(r['user'] as Map<String, dynamic>);
  }

  Future<AppUser> login(String email, String password) => _auth('/auth/login', {'email': email, 'password': password});
  Future<AppUser> registerClient({required String name, required String email, required String password, String invite = ''}) =>
      _auth('/auth/register-client', {'name': name, 'email': email, 'password': password, 'invite': invite, 'healthConsent': true});

  /// Active l'espace client avec le code du coach (une seule fois).
  Future<AppUser> activate(String code) => _auth('/auth/activate', {'code': code});
  Future<AppUser> registerCoach({required String name, required String email, required String password, required String code}) =>
      _auth('/auth/register-coach', {'name': name, 'email': email, 'password': password, 'signupCode': code});
  /// Connexion par passkey : le navigateur signe le défi avec l'empreinte ou le visage.
  Future<AppUser> passkeyLogin(Future<Map<String, dynamic>> Function(Map<String, dynamic> options) sign) async {
    final o = await post('/auth/passkey/login-options') as Map<String, dynamic>;
    final credential = await sign(o['options'] as Map<String, dynamic>);
    return _auth('/auth/passkey/login', {'challengeId': o['challengeId'], 'credential': credential});
  }

  Future<void> passkeyRegister(Future<Map<String, dynamic>> Function(Map<String, dynamic> options) create, {String device = ''}) async {
    final o = await post('/passkeys/register-options') as Map<String, dynamic>;
    final credential = await create(o['options'] as Map<String, dynamic>);
    await post('/passkeys/register', {'challengeId': o['challengeId'], 'credential': credential, 'device': device});
  }

  Future<List<Map<String, dynamic>>> passkeys() async => (await get('/passkeys') as List).cast<Map<String, dynamic>>();
  Future<void> deletePasskey(String id) => delete('/passkeys/${Uri.encodeComponent(id)}');

  Future<String?> uploadAvatar(String uid, Uint8List bytes, String filename) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/users/$uid/avatar'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final res = await http.Response.fromStream(await _http.send(req));
    return (_decode(res) as Map<String, dynamic>)['avatarUrl'] as String?;
  }

  Future<void> deleteAvatar(String uid) => delete('/users/$uid/avatar');

  Future<AppUser> me() async => AppUser.fromJson(await get('/me') as Map<String, dynamic>);
  Future<void> logout() => _saveToken(null);

  /// Reprend un jeton gardé (connexion par empreinte), puis le renouvelle.
  Future<void> useToken(String t) => _saveToken(t);
  Future<void> refreshToken() async {
    final r = await post('/auth/refresh');
    await _saveToken(r['token'] as String);
  }

  // ----- Données -----
  Future<Map<String, dynamic>?> profile(String uid) async => (await get('/users/$uid/profile'))['data'] as Map<String, dynamic>?;
  Future<void> saveProfile(String uid, Map<String, dynamic> data) => put('/users/$uid/profile', data);

  Future<List<Map<String, dynamic>>> records(String uid, String kind, {String? from, String? to}) async {
    final q = [if (from != null) 'from=$from', if (to != null) 'to=$to'].join('&');
    final list = await get('/users/$uid/records/$kind${q.isEmpty ? '' : '?$q'}') as List;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> saveRecord(String uid, String kind, String id, String date, Map<String, dynamic> data) =>
      put('/users/$uid/records/$kind/${Uri.encodeComponent(id)}', {'date': date, 'data': data});
  Future<void> deleteRecord(String uid, String kind, String id) => delete('/users/$uid/records/$kind/${Uri.encodeComponent(id)}');

  Future<Map<String, dynamic>> uploadPhoto(String uid, Uint8List bytes, String filename, String date, String pose) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/users/$uid/photos'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['date'] = date
      ..fields['pose'] = pose
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final res = await http.Response.fromStream(await _http.send(req));
    return _decode(res) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> plan(String uid, String kind) async => (await get('/users/$uid/plans/$kind'))['data'] as Map<String, dynamic>?;
  Future<void> savePlan(String uid, String kind, Map<String, dynamic> data) => put('/users/$uid/plans/$kind', data);

  Future<List<Map<String, dynamic>>> dishes() async => (await get('/dishes') as List).cast<Map<String, dynamic>>();
  Future<void> saveDish(String id, Map<String, dynamic> data) => put('/dishes/$id', data);
  Future<void> deleteDish(String id) => delete('/dishes/$id');

  Future<List<Map<String, dynamic>>> clients() async => (await get('/coach/clients') as List).cast<Map<String, dynamic>>();
  Future<List<Map<String, dynamic>>> coachRisk() async => (await get('/coach/risk') as List).cast<Map<String, dynamic>>();
  Future<String> newInvite({String? name, String? phone}) async => (await post('/coach/invites', {'name': name, 'phone': phone}))['code'] as String;

  // ----- Page de vente du coach et demandes reçues -----
  Future<Map<String, dynamic>> coachPage() async => await get('/coach/page') as Map<String, dynamic>;
  Future<Map<String, dynamic>> saveCoachPage({required String slug, required bool published, required Map<String, dynamic> data}) async =>
      await put('/coach/page', {'slug': slug, 'published': published, 'data': data}) as Map<String, dynamic>;
  Future<List<Map<String, dynamic>>> leads() async => (await get('/coach/leads') as List).cast<Map<String, dynamic>>();
  /// Accepte une demande : renvoie le code d'activation à envoyer sur WhatsApp.
  Future<Map<String, dynamic>> acceptLead(String id) async => await post('/coach/leads/${Uri.encodeComponent(id)}/accept') as Map<String, dynamic>;
  Future<void> declineLead(String id) => post('/coach/leads/${Uri.encodeComponent(id)}/decline');

  Future<List<Map<String, dynamic>>> messages(String other, {int after = 0}) async =>
      (await get('/messages/$other?after=$after') as List).cast<Map<String, dynamic>>();
  Future<void> sendMessage(String other, String body) => post('/messages/$other', {'body': body});
  /// Le client signale son état du jour : alerte + message automatique pour le coach.
  Future<bool> reportWellbeing(String date, Map<String, dynamic> data) async =>
      (await post('/me/wellbeing', {'date': date, ...data}))['notified'] == true;
  Future<List<Map<String, dynamic>>> coachAlerts() async => (await get('/coach/alerts') as List).cast<Map<String, dynamic>>();
  Future<void> handleAlert(int id, {String? reply}) => post('/coach/alerts/$id/handled', {'reply': ?reply});
  Future<int> unread() async => ((await get('/messages-unread'))['unread'] as num).toInt();

  /// Analyse d'un produit par code-barres (API Limpide, via le Worker qui garde la clé).
  Future<Map<String, dynamic>> scanProduct(String uid, String code, {bool refresh = false}) async =>
      await get('/users/$uid/scan/$code${refresh ? '?refresh=1' : ''}') as Map<String, dynamic>;
  /// Analyse d'un panier (20 codes-barres max) : produits, alertes et résumé.
  Future<Map<String, dynamic>> scanBasket(String uid, List<String> codes) async =>
      await post('/users/$uid/scan/batch', {'barcodes': codes}) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> searchImages(String q) async =>
      (await get('/images/search?q=${Uri.encodeQueryComponent(q)}') as List).cast<Map<String, dynamic>>();
}
