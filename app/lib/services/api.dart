// Client HTTP de l'API Coach212 (Cloudflare Worker).
import 'package:coach212/l10n/l10n.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ai_coach.dart';
import '../core/training.dart';

const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8787');

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// Marque d'un coach : nom de l'activité, logo et couleur d'accent, vus par ses clients.
class CoachBrand {
  const CoachBrand({required this.name, this.color, this.logoUrl});
  final String name;
  /// Couleur ARGB, ou null pour le rouge Coach212.
  final int? color;
  final String? logoUrl;

  static int? parseColor(Object? v) {
    final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(v is String ? v.trim() : '');
    return m == null ? null : 0xFF000000 | int.parse(m.group(1)!, radix: 16);
  }

  static String? colorHex(int? c) => c == null ? null : '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static CoachBrand? fromJson(Object? j) => j is Map
      ? CoachBrand(name: j['name'] as String? ?? '', color: parseColor(j['color']), logoUrl: j['logoUrl'] as String?)
      : null;
}

/// Abonnement Coach212 d'un coach (aucun paiement réel pour l'instant).
class CoachSubscription {
  const CoachSubscription({required this.plan, required this.status, required this.access, this.canInvite = true, this.trialEndsAt, this.paidUntil, this.daysLeft});
  final String plan;
  /// essai, actif ou suspendu (choisi par le propriétaire).
  final String status;
  /// État réel : essai, actif, essai_termine, expire ou suspendu.
  final String access;
  final bool canInvite;
  final String? trialEndsAt;
  final String? paidUntil;
  final int? daysLeft;

  static CoachSubscription? fromJson(Object? j) => j is Map
      ? CoachSubscription(
          plan: j['plan'] as String? ?? 'essai',
          status: j['status'] as String? ?? 'essai',
          access: j['access'] as String? ?? 'essai',
          canInvite: j['canInvite'] != false,
          trialEndsAt: j['trialEndsAt'] as String?,
          paidUntil: j['paidUntil'] as String?,
          daysLeft: (j['daysLeft'] as num?)?.toInt(),
        )
      : null;
}

class AppUser {
  AppUser({required this.id, required this.role, required this.name, required this.email, this.coachId, this.coachName, this.avatarUrl, this.coachAvatarUrl, this.passkeys = 0, this.brand, this.subscription, this.isAdmin = false, this.coachMode, this.coachRequest, this.reviewPrompt = false, this.notices = const [], this.hasRecoveryCode = false});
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
  /// Marque affichée : celle du coach connecté, ou celle du coach du client.
  final CoachBrand? brand;
  /// Abonnement Coach212 (coach uniquement).
  final CoachSubscription? subscription;
  /// Propriétaire de Coach212 : voit le tableau de bord de tous les coachs.
  final bool isAdmin;
  /// Client : 'humain' (coach rattaché), 'ia' (suivi par le Coach IA) ou null (pas encore choisi).
  final String? coachMode;
  /// Dernière demande envoyée à un coach de l'annuaire (en attente ou refusée récemment).
  final CoachRequest? coachRequest;
  /// Le client est invité à noter son coach (après 30 jours de suivi, une fois).
  final bool reviewPrompt;
  /// Avis à lire une fois : un client a supprimé son compte, le coach a fermé le sien…
  final List<AppNotice> notices;
  /// Un code de secours (mot de passe oublié) a été créé pour ce compte.
  final bool hasRecoveryCode;
  bool get isCoach => role == 'coach';
  bool get followedByAi => !isCoach && coachId == null && coachMode == 'ia';
  /// Le client a choisi son suivi (coach humain ou Coach IA) : son espace est ouvert.
  /// Coach212 fonctionne avec le Coach IA seul : tout client a son espace dès l'inscription.
  bool get hasClientSpace => !isCoach;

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
        brand: CoachBrand.fromJson(j['brand'] ?? (j['coach'] as Map?)?['brand']),
        subscription: CoachSubscription.fromJson(j['subscription']),
        isAdmin: j['isAdmin'] == true,
        coachMode: j['coachMode'] as String? ?? (j['coachId'] != null ? 'humain' : null),
        coachRequest: CoachRequest.fromJson(j['coachRequest']),
        reviewPrompt: j['reviewPrompt'] == true,
        notices: [for (final n in (j['notices'] as List? ?? const [])) if (n is Map) AppNotice.fromJson(n)],
        hasRecoveryCode: j['hasRecoveryCode'] == true,
      );

  AppUser copyWith({String? avatarUrl, bool clearAvatar = false, int? passkeys, CoachBrand? brand, List<AppNotice>? notices, String? name, String? email, bool? hasRecoveryCode}) => AppUser(
        id: id, role: role, name: name ?? this.name, email: email ?? this.email, coachId: coachId, coachName: coachName,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl), coachAvatarUrl: coachAvatarUrl, passkeys: passkeys ?? this.passkeys,
        brand: brand ?? this.brand, subscription: subscription, isAdmin: isAdmin,
        coachMode: coachMode, coachRequest: coachRequest, reviewPrompt: reviewPrompt, notices: notices ?? this.notices,
        hasRecoveryCode: hasRecoveryCode ?? this.hasRecoveryCode,
      );
}

/// Avis affiché en haut de l'app jusqu'à ce que l'utilisateur le ferme.
class AppNotice {
  const AppNotice({required this.id, required this.kind, required this.body});
  final int id;
  /// client_deleted (pour le coach) ou coach_deleted (pour le client).
  final String kind;
  final String body;

  factory AppNotice.fromJson(Map j) => AppNotice(id: (j['id'] as num).toInt(), kind: j['kind'] as String? ?? '', body: j['body'] as String? ?? '');
}

/// Demande envoyée à un coach depuis l'annuaire.
class CoachRequest {
  const CoachRequest({required this.id, required this.status, required this.coachId, required this.coachName});
  final String id;
  /// new (en attente) ou declined (refusée).
  final String status;
  final String coachId;
  final String coachName;
  bool get pending => status == 'new';

  static CoachRequest? fromJson(Object? j) => j is Map
      ? CoachRequest(id: j['id'] as String, status: j['status'] as String, coachId: j['coachId'] as String, coachName: j['coachName'] as String? ?? tr('Coach'))
      : null;
}

class Api {
  Api({http.Client? client, String? baseUrl}) : _http = client ?? http.Client(), base = baseUrl ?? apiUrl;
  final http.Client _http;
  final String base;
  String? token;
  /// « Se souvenir de moi » : sinon la session ne dure que jusqu'à la fermeture de l'app (téléphone partagé).
  bool staySignedIn = true;

  static const _tokenKey = 'coach212_token';

  Future<void> loadToken() async {
    token = (await SharedPreferences.getInstance()).getString(_tokenKey);
  }

  Future<void> _saveToken(String? t) async {
    token = t;
    final prefs = await SharedPreferences.getInstance();
    if (t == null || !staySignedIn) {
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
      throw ApiException(body is Map && body['error'] is String ? body['error'] as String : tr('Erreur ${r.statusCode}'), r.statusCode);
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
  Future<AppUser> registerClient({required String name, required String email, required String password, String ref = ''}) =>
      _auth('/auth/register-client', {'name': name, 'email': email, 'password': password, if (ref.trim().isNotEmpty) 'ref': ref.trim(), 'healthConsent': true});
  /// Rappels web push (site et iPhone).
  Future<String> pushKey() async => ((await get('/me/push/key')) as Map<String, dynamic>)['publicKey'] as String;
  Future<void> pushSubscribe(Map<String, dynamic> sub) => post('/me/push/subscribe', sub);
  Future<void> pushUnsubscribe(String endpoint) => post('/me/push/unsubscribe', {'endpoint': endpoint});
  Future<int> pushReminders(List<Map<String, dynamic>> reminders) async =>
      (((await put('/me/push/reminders', {'reminders': reminders})) as Map<String, dynamic>)['count'] as num?)?.toInt() ?? 0;
  Future<void> pushTest(String title, String body) => post('/me/push/test', {'title': title, 'body': body});
  /// Abonnement Coach IA : essai, échéance, prix, moyens de paiement.
  Future<Map<String, dynamic>> aiPlan() async => (await get('/me/ai-plan')) as Map<String, dynamic>;
  /// Lien de paiement (page CMI ou Stripe Checkout).
  Future<String> aiPlanCheckout(int months) async => ((await post('/me/ai-plan/checkout', {'months': months})) as Map<String, dynamic>)['url'] as String;
  /// Parrainage : code personnel, amis inscrits et jours offerts.
  Future<Map<String, dynamic>> referral() async => (await get('/me/referral')) as Map<String, dynamic>;

  /// Active l'espace client avec le code du coach (une seule fois).
  Future<AppUser> activate(String code) => _auth('/auth/activate', {'code': code});
  /// Inscription coach : ouverte à tous, avec un essai gratuit de 14 jours.
  Future<AppUser> registerCoach({required String name, required String email, required String password, String brandName = '', String code = ''}) =>
      _auth('/auth/register-coach', {'name': name, 'email': email, 'password': password, 'brandName': brandName, if (code.isNotEmpty) 'signupCode': code});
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

  // ----- Marque du coach -----
  Future<CoachBrand> saveBrand({required String name, int? color}) async =>
      CoachBrand.fromJson(await put('/coach/brand', {'name': name, 'color': CoachBrand.colorHex(color)}))!;

  Future<String?> uploadLogo(Uint8List bytes, String filename) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/coach/brand/logo'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final res = await http.Response.fromStream(await _http.send(req));
    return (_decode(res) as Map<String, dynamic>)['logoUrl'] as String?;
  }

  Future<void> deleteLogo() => delete('/coach/brand/logo');

  // ----- Propriétaire Coach212 : tous les coachs et leurs abonnements -----
  // Tableau de bord du propriétaire : utilisateurs, usage, coût de l'IA, paiements, blocage.
  Future<Map<String, dynamic>> ownerSummary({int days = 30}) async => await get('/admin/owner/summary?days=$days') as Map<String, dynamic>;
  Future<Map<String, dynamic>> ownerUsers({String q = '', String? status, int page = 0}) async =>
      await get('/admin/owner/users?q=${Uri.encodeQueryComponent(q)}&page=$page${status == null ? '' : '&status=$status'}') as Map<String, dynamic>;
  Future<Map<String, dynamic>> ownerUser(String id) async => await get('/admin/owner/users/$id') as Map<String, dynamic>;
  Future<void> ownerBlock(String id, String reason) => post('/admin/owner/users/$id/block', {'reason': reason});
  Future<void> ownerUnblock(String id) => post('/admin/owner/users/$id/unblock');
  Future<Map<String, dynamic>> ownerPayments({int page = 0}) async => await get('/admin/owner/payments?page=$page') as Map<String, dynamic>;
  Future<void> ownerSetAiModels(Map<String, String> models) => put('/admin/owner/ai-models', models);
  Future<void> ownerSetAiBudget({required num capDh, required num usdMad}) => put('/admin/owner/ai-budget', {'capDh': capDh, 'usdMad': usdMad});

  Future<Map<String, dynamic>> adminOverview() async => await get('/admin/overview') as Map<String, dynamic>;
  /// Commission de Coach212 sur les paiements par carte (Stripe), en %.
  Future<num> adminSetFee(num percent) async => (await put('/admin/settings', {'feePercent': percent}))['feePercent'] as num;
  // Réglages de la plateforme (propriétaire) : état des paiements, prix, contrat CMI de Coach212.
  Future<Map<String, dynamic>> platformSettings() async => await get('/admin/platform') as Map<String, dynamic>;
  Future<Map<String, dynamic>> savePlatformPrices({required num solo, required num pro}) async =>
      await put('/admin/platform', {'prices': {'solo': solo, 'pro': pro}}) as Map<String, dynamic>;
  Future<Map<String, dynamic>> savePlatformCmi({required String clientId, String storeKey = '', required String mode}) async =>
      await put('/admin/platform/cmi', {'clientId': clientId, 'storeKey': storeKey, 'mode': mode}) as Map<String, dynamic>;
  Future<Map<String, dynamic>> deletePlatformCmi() async => await delete('/admin/platform/cmi') as Map<String, dynamic>;
  Future<Map<String, dynamic>> checkPlatformStripe() async => await post('/admin/platform/stripe/check') as Map<String, dynamic>;

  // Abonnement Coach212 du coach payé par carte (Stripe ou CMI de la plateforme).
  Future<Map<String, dynamic>> coachPlanPay() async => await get('/coach/plan/pay') as Map<String, dynamic>;
  Future<String> coachPlanCheckout({required String plan, required int months, String? provider}) async =>
      (await post('/coach/plan/checkout', {'plan': plan, 'months': months, 'provider': ?provider}))['url'] as String;
  Future<CoachSubscription> adminUpdateSubscription(String coachId, Map<String, dynamic> changes) async =>
      CoachSubscription.fromJson(await put('/admin/coaches/$coachId/subscription', changes))!;

  Future<void> setLang(String lang) => put('/me/lang', {'lang': lang});
  /// Dernière réponse de /me (gardée sur l'appareil pour démarrer sans réseau).
  Map<String, dynamic>? lastMe;
  Future<AppUser> me() async {
    final j = await get('/me') as Map<String, dynamic>;
    lastMe = j;
    return AppUser.fromJson(j);
  }
  Future<void> logout() => _saveToken(null);

  /// Supprime définitivement le compte connecté (mot de passe demandé).
  Future<void> deleteAccount(String password) => post('/me/account/delete', {'password': password});
  /// « Recommencer à zéro » : efface repas, séances, poids et mensurations du client connecté.
  Future<void> resetSportData() => post('/me/sport-data/reset', {'confirm': true});
  /// « Recommencer à zéro » complet : tout est effacé, profil compris (le compte reste).
  Future<void> resetAllData() => post('/me/reset', {'confirm': 'TOUT'});
  Future<void> dismissNotice(int id) => delete('/me/notices/$id');

  // ----- Identifiants -----
  Future<String> updateName(String name) async => (await put('/me/name', {'name': name}))['name'] as String;
  /// Nouvel email, confirmé par le mot de passe. [ownerKept] : le propriétaire garde ses droits.
  Future<({String email, bool ownerKept})> updateEmail(String email, String password) async {
    final r = await put('/me/email', {'email': email, 'password': password}) as Map<String, dynamic>;
    return (email: r['email'] as String, ownerKept: r['ownerKept'] == true);
  }

  /// Nouveau mot de passe : l'API renvoie un nouveau jeton (les autres appareils sont déconnectés).
  Future<void> changePassword(String current, String next) async {
    final r = await put('/me/password', {'password': current, 'newPassword': next});
    await _saveToken(r['token'] as String);
  }

  /// Code de secours personnel, montré une seule fois.
  Future<String> createRecoveryCode(String password) async => (await post('/me/recovery-code', {'password': password}))['code'] as String;

  /// « Mot de passe oublié » : prévient le coach (ou le propriétaire de Coach212).
  Future<void> forgotPassword(String email) => post('/auth/forgot', {'email': email});
  /// Nouveau mot de passe avec le code reçu (ou le code de secours) : connecte directement.
  Future<AppUser> resetPassword({required String email, required String code, required String password}) =>
      _auth('/auth/reset', {'email': email, 'code': code, 'password': password});

  /// Demandes « mot de passe oublié » à traiter (coach : ses clients ; propriétaire : coachs et clients du Coach IA).
  Future<List<Map<String, dynamic>>> passwordRequests() async => (await get('/password-requests') as List).cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> issueResetCode(String uid) async => await post('/users/$uid/reset-code') as Map<String, dynamic>;
  Future<void> dismissPasswordRequest(String uid) => delete('/password-requests/$uid');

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

  /// Système d'entraînement du client (choisi par son coach).
  Future<TrainingSplit> trainingSplit(String uid) async => TrainingSplit.parse((await get('/users/$uid/training-split'))['split']);
  Future<void> saveTrainingSplit(String uid, TrainingSplit split) => put('/users/$uid/training-split', {'split': split.name});

  // Coach IA : ajustement hebdomadaire du plan nutrition.
  Future<AiCoachState> aiCoach(String uid) async => AiCoachState.fromJson(await get('/users/$uid/ai-coach') as Map<String, dynamic>);
  Future<void> setAiCoachMode(String uid, bool auto) => put('/users/$uid/ai-coach', {'mode': auto ? 'auto' : 'off'});
  /// Le client accepte (ou refuse) que l'IA analyse ses photos de bilan.
  Future<void> setAiPhotoConsent(String uid, bool consent) => put('/users/$uid/ai-coach/photo-consent', {'consent': consent});
  Future<AiAdjustment> runAiCoach(String uid) async => AiAdjustment.fromJson(await post('/users/$uid/ai-coach/run') as Map<String, dynamic>);
  /// Vérifie la clé Anthropic du serveur : null si elle marche, sinon le problème.
  Future<String?> aiCheck() async {
    final r = await post('/coach/ai-check') as Map<String, dynamic>;
    return r['ok'] == true ? null : (r['error'] as String? ?? tr('La clé ne fonctionne pas'));
  }
  Future<AiAdjustment> revertAiAdjustment(String uid, int id) async => AiAdjustment.fromJson(await post('/users/$uid/ai-coach/$id/revert') as Map<String, dynamic>);

  Future<List<Map<String, dynamic>>> dishes() async => (await get('/dishes') as List).cast<Map<String, dynamic>>();
  Future<void> saveDish(String id, Map<String, dynamic> data) => put('/dishes/$id', data);
  Future<void> deleteDish(String id) => delete('/dishes/$id');

  /// Modèles du coach (programmes et plans repas), du plus récent au plus ancien.
  Future<List<Map<String, dynamic>>> templates() async => (await get('/templates') as List).cast<Map<String, dynamic>>();
  Future<void> saveTemplate(String id, Map<String, dynamic> data) => put('/templates/${Uri.encodeComponent(id)}', data);
  Future<void> deleteTemplate(String id) => delete('/templates/${Uri.encodeComponent(id)}');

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

  // ----- Marketplace : annuaire des coachs, choix du coach, avis -----
  Future<Map<String, dynamic>> marketplace({String? q, String? specialty, String? city, String? mode, int? maxPrice, String sort = 'score'}) async {
    final params = {'q': ?q, 'specialty': ?specialty, 'city': ?city, 'mode': ?mode, if (maxPrice != null) 'maxPrice': '$maxPrice', 'sort': sort};
    params.removeWhere((_, v) => v.isEmpty);
    return await get('/marketplace/coaches?${Uri(queryParameters: params).query}') as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> coachProfile(String id) async => await get('/marketplace/coaches/${Uri.encodeComponent(id)}') as Map<String, dynamic>;
  Future<void> requestCoach(String id, Map<String, dynamic> answers) => post('/marketplace/coaches/${Uri.encodeComponent(id)}/request', answers);
  Future<void> cancelCoachRequest() => delete('/me/coach-request');
  /// Le client choisit le Coach IA (ou quitte son coach humain) : nouveau jeton.
  /// Discussion avec le Coach IA : messages, clé branchée ou non, messages restants aujourd'hui.
  Future<Map<String, dynamic>> aiChat() async => (await get('/me/ai-chat')) as Map<String, dynamic>;
  Future<Map<String, dynamic>> sendAiChat(String text, {String? lang}) async =>
      ((await post('/me/ai-chat', {'text': text, 'lang': ?lang})) as Map<String, dynamic>)['reply'] as Map<String, dynamic>;
  Future<AppUser> chooseAiCoach() => _auth('/me/coach/ia', {});
  Future<Map<String, dynamic>> saveReview(String coachId, int rating, String comment) async =>
      await put('/marketplace/coaches/${Uri.encodeComponent(coachId)}/review', {'rating': rating, 'comment': comment}) as Map<String, dynamic>;
  Future<void> reportReview(String id, String reason) => post('/reviews/${Uri.encodeComponent(id)}/report', {'reason': reason});

  Future<Map<String, dynamic>> coachListing() async => await get('/coach/listing') as Map<String, dynamic>;
  Future<Map<String, dynamic>> saveCoachListing(Map<String, dynamic> data) async => await put('/coach/listing', data) as Map<String, dynamic>;
  Future<Map<String, dynamic>> coachReviews() async => await get('/coach/reviews') as Map<String, dynamic>;
  Future<void> replyReview(String id, String reply) => put('/coach/reviews/${Uri.encodeComponent(id)}/reply', {'reply': reply});

  Future<List<Map<String, dynamic>>> adminReviews({bool reported = false}) async =>
      (await get('/admin/reviews${reported ? '?reported=1' : ''}') as List).cast<Map<String, dynamic>>();
  Future<void> adminSetReviewHidden(String id, bool hidden) => put('/admin/reviews/${Uri.encodeComponent(id)}', {'hidden': hidden});
  Future<void> adminSetCoachHidden(String id, bool hidden) => put('/admin/coaches/${Uri.encodeComponent(id)}/listing', {'hidden': hidden});

  Future<List<Map<String, dynamic>>> messages(String other, {int after = 0}) async =>
      (await get('/messages/$other?after=$after') as List).cast<Map<String, dynamic>>();
  Future<void> sendMessage(String other, String body) => post('/messages/$other', {'body': body});
  /// Message vocal (1 Mo et 3 minutes max., gardé par l'API dans D1).
  Future<Map<String, dynamic>> sendVoice(String other, Uint8List bytes, String mimeType, Duration duration) async {
    final ext = mimeType.contains('webm') ? 'webm' : 'm4a';
    final req = http.MultipartRequest('POST', Uri.parse('$base/messages/$other/voice'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['durationMs'] = '${duration.inMilliseconds}'
      ..fields['mimeType'] = mimeType
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: 'vocal.$ext'));
    final res = await http.Response.fromStream(await _http.send(req));
    return _decode(res) as Map<String, dynamic>;
  }
  /// Le client signale son état du jour : alerte + message automatique pour le coach.
  Future<bool> reportWellbeing(String date, Map<String, dynamic> data) async =>
      (await post('/me/wellbeing', {'date': date, ...data}))['notified'] == true;
  Future<List<Map<String, dynamic>>> coachAlerts() async => (await get('/coach/alerts') as List).cast<Map<String, dynamic>>();
  Future<void> handleAlert(int id, {String? reply}) => post('/coach/alerts/$id/handled', {'reply': ?reply});
  Future<int> unread() async => ((await get('/messages-unread'))['unread'] as num).toInt();

  /// Analyse d'un produit par code-barres (API Limpide, via le Worker qui garde la clé).
  Future<Map<String, dynamic>> scanProduct(String uid, String code, {bool refresh = false}) async =>
      await get('/users/$uid/scan/$code${refresh ? '?refresh=1' : ''}') as Map<String, dynamic>;
  /// Calories d'après une photo (Claude, via le Worker qui garde la clé) : aliments, portions et macros estimés.
  Future<Map<String, dynamic>> analyzeFoodPhoto(String uid, Uint8List bytes, String filename, {String hint = ''}) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/users/$uid/food-photo'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['hint'] = hint
      ..fields['lang'] = appLang.name // noms des aliments et note dans la langue de l'app
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final res = await http.Response.fromStream(await _http.send(req));
    return _decode(res) as Map<String, dynamic>;
  }
  /// « Mes analyses » : photos (4 pages max.) ou PDF d'analyses de sang, de scan DEXA ou de test InBody.
  /// L'API renvoie les valeurs lues ; rien n'est gardé ni écrit dans le profil.
  Future<Map<String, dynamic>> readHealthDoc(String uid, List<(Uint8List, String)> files, String kind) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/users/$uid/health-doc'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields['kind'] = kind
      ..fields['lang'] = appLang.name;
    for (final (bytes, name) in files) {
      req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: name));
    }
    final res = await http.Response.fromStream(await _http.send(req));
    return _decode(res) as Map<String, dynamic>;
  }
  /// Analyse d'un panier (20 codes-barres max) : produits, alertes et résumé.
  Future<Map<String, dynamic>> scanBasket(String uid, List<String> codes) async =>
      await post('/users/$uid/scan/batch', {'barcodes': codes}) as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> searchImages(String q) async =>
      (await get('/images/search?q=${Uri.encodeQueryComponent(q)}') as List).cast<Map<String, dynamic>>();

  /// Salles de sport trouvées sur Google Maps (`week` : horaires de la fiche) ou OpenStreetMap (`openingHours` bruts).
  Future<List<Map<String, dynamic>>> searchGyms(String q, String city) async =>
      (await get('/places/gyms?q=${Uri.encodeQueryComponent(q)}&city=${Uri.encodeQueryComponent(city)}') as List).cast<Map<String, dynamic>>();
  /// Fiche Google Maps à jour d'une salle déjà choisie (id « google:… »).
  Future<Map<String, dynamic>> gymDetails(String id) async =>
      await get('/places/gyms/${Uri.encodeComponent(id.replaceFirst('google:', ''))}') as Map<String, dynamic>;
}
