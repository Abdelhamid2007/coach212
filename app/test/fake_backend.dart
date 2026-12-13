// Faux backend en mémoire pour les tests d'interface (mêmes routes que l'API Worker).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeBackend {
  final users = <String, Map<String, dynamic>>{};
  final profiles = <String, Map<String, dynamic>>{};
  var sportResets = 0;
  var fullResets = 0;
  final records = <String, Map<String, Map<String, dynamic>>>{}; // "uid/kind" -> id -> {date,data}
  final plans = <String, Map<String, dynamic>>{};
  final splits = <String, String>{}; // système d'entraînement par client
  final templates = <String, Map<String, dynamic>>{};
  final messages = <Map<String, dynamic>>[];
  /// Coach IA : état par client (mode, historique renvoyé par GET /users/:uid/ai-coach).
  final aiCoach = <String, Map<String, dynamic>>{};
  int aiRuns = 0;
  /// Calories d'après photo : réponse renvoyée et précisions reçues.
  Map<String, dynamic>? foodPhoto;
  /// Réponse de /health-doc (« Mes analyses ») ; null = lecture pas activée.
  Map<String, dynamic>? healthDoc;
  final healthDocKinds = <String>[];
  final foodPhotoHints = <String>[];
  String? currentUser;
  /// Dernière version de l'APK (GET /app/android/latest) et nombre de vérifications.
  Map<String, dynamic> appRelease = {'enabled': false};
  int appReleaseChecks = 0;
  /// Discussion avec le Coach IA : messages échangés et réponse renvoyée.
  final aiChat = <Map<String, dynamic>>[];
  /// Abonnement Coach IA : actif par défaut (essai en cours, 5 jours restants).
  Map<String, dynamic> aiPlan = {'active': true, 'paid': false, 'daysLeft': 5, 'trialUntil': '2099-01-01', 'accessUntil': '2099-01-01', 'prices': {'month': 79, 'year': 699}, 'cmi': true, 'stripe': false};
  int? aiCheckoutMonths;
  String aiChatReply = 'Bonne question ! Vise 1 morceau de pain et des grillades.';
  /// Suppression de compte : comptes supprimés et avis en attente par utilisateur.
  final deleted = <String>{};
  final notices = <String, List<Map<String, dynamic>>>{};
  Map<String, dynamic>? lastInvite;
  /// Identifiants : mot de passe de chaque compte (motdepasse1 par défaut), demandes « mot de passe oublié », code envoyé.
  final passwords = <String, String>{};
  final forgotRequests = <String>[];
  String? resetCode;
  Map<String, dynamic>? lastWellbeing;
  Map<String, dynamic>? alert; // alerte santé ouverte du client
  List<Map<String, dynamic>> risk = []; // signaux de décrochage (/coach/risk)
  Map<String, dynamic>? handled;
  // Abonnements : état renvoyé au client, formules et paiements saisis par le coach.
  Map<String, dynamic>? subscription;
  bool suspended = false;
  final billingPlans = <Map<String, dynamic>>[];
  final payments = <Map<String, dynamic>>[];
  Map<String, dynamic>? declared;
  /// Paiement par carte : état du compte Stripe du coach (null = Stripe pas activé sur Coach212).
  String? stripeStatus;
  bool onlinePayment = false;
  int checkouts = 0;
  Map<String, dynamic>? coachPage; // page de vente enregistrée
  final leads = <Map<String, dynamic>>[];
  /// Multi-coachs : marque, abonnement et super-admins.
  final brands = <String, Map<String, dynamic>>{};
  final subscriptions = <String, Map<String, dynamic>>{};
  final admins = <String>{};
  /// Réglages de la plateforme et paiement de l'abonnement Coach212 par carte.
  Map<String, dynamic> platform = {
    'feePercent': 0, 'prices': {'solo': 299, 'pro': 599}, 'currency': 'MAD',
    'stripe': {'configured': true, 'mode': 'live', 'webhookConfigured': true, 'webhookSecrets': 2, 'webhookUrl': 'http://api/stripe/webhook', 'coachesReady': 1, 'coachesLinked': 1},
    'cmi': {'configured': true, 'status': 'none', 'clientId': null, 'callbackUrl': 'http://api/cmi/plateforme/callback', 'coachesLive': 0, 'coachesTest': 0},
    'payments': {'monthCents': 29900, 'totalCents': 29900, 'commissionMonthCents': 0, 'commissionTotalCents': 0, 'recent': [
      {'id': 'cs_1', 'coachName': 'Fit by Sara', 'provider': 'stripe', 'plan': 'solo', 'months': 1, 'amount': 299, 'currency': 'MAD', 'paidAt': '2026-11-30 10:00:00', 'paidUntil': '2026-12-30', 'test': false},
    ]},
  };
  Map<String, dynamic> planPay = {'cmi': true, 'stripe': true, 'testOnly': false, 'plans': [{'id': 'solo', 'price': 299}, {'id': 'pro', 'price': 599}], 'months': [1, 12], 'currency': 'MAD', 'history': []};
  Map<String, dynamic>? lastPlanCheckout;
  /// Marketplace : coachs de l'annuaire, demande envoyée, avis et profil annuaire du coach.
  final directory = <Map<String, dynamic>>[];
  Map<String, dynamic>? lastRequest;
  Map<String, dynamic>? lastReview;
  Map<String, dynamic> listing = {
    'listed': false, 'visible': false, 'missing': ['Publie ta page de vente'], 'specialties': <String>[], 'languages': <String>[], 'modes': <String>[],
    'rating': null, 'reviews': 0, 'options': {'specialties': ['Perte de poids', 'Ramadan'], 'languages': ['Darija', 'Français']},
  };

  /// Produits connus du faux Limpide (code -> fiche), avec l'alerte calculée par le Worker.
  final products = <String, Map<String, dynamic>>{
    '6111242100206': {
      'code': '6111242100206', 'found': true, 'kind': 'food', 'name': 'Yaourt nature', 'brand': 'Jaouda', 'quantity': '110 g',
      'score': 72, 'rating': 'bon', 'rating_label': 'Bon', 'nutriscore': 'A', 'nova': 1,
      'nutrition_100g': {'energy_kcal': 60, 'proteins': 4, 'carbohydrates': 5, 'sugars': 5, 'fat': 3, 'fiber': 0, 'salt': 0.1},
      'allergens': {'contains': ['milk'], 'traces': [], 'matching_user': {'contains': ['milk'], 'traces': []}},
      'halal': {'status': 'no_issue', 'label': 'aucun problème détecté', 'reasons': []},
      'verdict': {'level': 'eviter', 'title': 'À éviter pour toi', 'reasons': ['Contient du lait']},
      'additives': [],
    },
    '6111021013222': {
      'code': '6111021013222', 'found': true, 'kind': 'food', 'name': 'Confiture de fraises', 'brand': 'Aïcha', 'quantity': '430 g',
      'score': 30, 'rating': 'mediocre', 'nutriscore': 'D', 'nova': 4,
      'nutrition_100g': {'energy_kcal': 250, 'proteins': 0.4, 'carbohydrates': 60, 'sugars': 58, 'fat': 0.1, 'fiber': 1, 'salt': 0},
      'allergens': {'contains': [], 'traces': [], 'matching_user': {'contains': [], 'traces': []}},
      'halal': {'status': 'no_issue', 'label': 'aucun problème détecté', 'reasons': []},
      'verdict': {'level': 'moderation', 'title': 'Avec modération', 'reasons': ['Très sucré']},
    },
  };

  static Map<String, dynamic> alertOf(Map<String, dynamic>? p) => switch ((p?['verdict'] as Map?)?['level']) {
        'eviter' => {'level': 'rouge', 'reasons': ['Contient un allergène à éviter : milk.', 'À éviter pour toi']},
        'moderation' => {'level': 'orange', 'reasons': ['Avec modération', 'Très sucré']},
        _ => {'level': null, 'reasons': []},
      };

  Map<String, dynamic> addUser(String id, String role, {String? coachId}) =>
      users[id] = {'id': id, 'role': role, 'name': role == 'coach' ? 'Coach Test' : 'Client Test', 'email': '$id@test.ma', 'coachId': coachId};

  /// Résultats de la recherche de salle de sport (« Ma salle ») et recherches reçues (« nom|ville »).
  List<Map<String, dynamic>> gyms = [];
  final List<String> gymQueries = [];

  /// Pas de réseau : chaque requête échoue comme sans connexion.
  bool offline = false;

  http.Client get client => MockClient((req) async {
        if (offline) throw http.ClientException('Pas de réseau');
        final path = req.url.path;
        final seg = path.split('/').where((s) => s.isNotEmpty).toList();
        http.Response json(Object? o, [int code = 200]) =>
            http.Response.bytes(utf8.encode(jsonEncode(o)), code, headers: {'content-type': 'application/json'});
        final isJson = !(req.headers['content-type'] ?? '').startsWith('multipart/');
        final body = !isJson || req.body.isEmpty ? null : jsonDecode(req.body);

        if (path == '/app/android/latest') {
          appReleaseChecks++;
          return json(appRelease);
        }

        // ----- Identifiants -----
        String pass(String uid) => passwords[uid] ?? 'motdepasse1';
        if (path == '/auth/login') {
          final u = users.values.where((u) => u['email'] == body['email']).firstOrNull;
          if (u == null || pass(u['id'] as String) != body['password']) return json({'error': 'Email ou mot de passe incorrect'}, 401);
          currentUser = u['id'] as String;
          return json({'token': 'jeton-${u['id']}', 'user': u});
        }
        if (path == '/me/name') return json({'name': (users[currentUser]!['name'] = body['name'])});
        if (path == '/me/email') {
          if (body['password'] != pass(currentUser!)) return json({'error': 'Mot de passe incorrect'}, 401);
          users[currentUser]!['email'] = body['email'];
          return json({'email': body['email'], 'ownerKept': admins.contains(currentUser)});
        }
        if (path == '/me/password') {
          if (body['password'] != pass(currentUser!)) return json({'error': 'Mot de passe actuel incorrect'}, 401);
          passwords[currentUser!] = body['newPassword'] as String;
          return json({'token': 'jeton-nouveau', 'user': users[currentUser]});
        }
        if (path == '/me/recovery-code') {
          if (body['password'] != pass(currentUser!)) return json({'error': 'Mot de passe incorrect'}, 401);
          users[currentUser]!['hasRecoveryCode'] = true;
          return json({'code': 'ABCD-EFGH-JKLM-NPQR'});
        }
        if (path == '/auth/forgot') {
          final u = users.values.where((u) => u['email'] == body['email']).firstOrNull;
          if (u != null) forgotRequests.add(u['id'] as String);
          return json({'ok': true});
        }
        if (path == '/auth/reset') {
          final u = users.values.where((u) => u['email'] == body['email']).firstOrNull;
          final code = (body['code'] as String).toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
          if (u == null || resetCode == null || code != resetCode) return json({'error': 'Code incorrect ou expiré'}, 401);
          passwords[u['id'] as String] = body['password'] as String;
          resetCode = null;
          currentUser = u['id'] as String;
          return json({'token': 'jeton-${u['id']}', 'user': u, 'usedRecovery': false});
        }
        if (path == '/password-requests') {
          return json([
            for (final id in forgotRequests)
              {'userId': id, 'name': users[id]!['name'], 'email': users[id]!['email'], 'role': users[id]!['role'], 'requestedAt': '2026-11-30 10:00:00', 'phone': '0612345678'},
          ]);
        }
        if (seg.length == 3 && seg[0] == 'users' && seg[2] == 'reset-code') {
          forgotRequests.remove(seg[1]);
          resetCode = 'K7M2P9QX';
          return json({'code': resetCode, 'expiresAt': 0, 'name': users[seg[1]]!['name'], 'email': users[seg[1]]!['email'], 'phone': '0612345678'});
        }
        if (path == '/me/reset') {
          if (body?['confirm'] != 'TOUT') return json({'error': 'Confirmation manquante'}, 400);
          records.removeWhere((k, _) => k.startsWith('$currentUser/'));
          profiles.remove(currentUser);
          fullResets++;
          return json({'ok': true});
        }
        if (path == '/me/sport-data/reset') {
          if (body?['confirm'] != true) return json({'error': 'Confirmation manquante'}, 400);
          for (final k in ['food', 'session', 'measurement']) {
            records.remove('$currentUser/$k');
          }
          for (final r in (records['$currentUser/daylog'] ?? {}).values) {
            for (final f in ['mealsEaten', 'workoutDone', 'workout', 'swaps']) {
              (r['data'] as Map).remove(f);
            }
          }
          sportResets++;
          return json({'ok': true});
        }
        if (path == '/me/account/delete') {
          if (body?['password'] != 'motdepasse1') return json({'error': 'Mot de passe incorrect'}, 401);
          deleted.add(currentUser!);
          return json({'ok': true});
        }
        if (seg.length == 3 && seg[0] == 'me' && seg[1] == 'notices' && req.method == 'DELETE') {
          notices[currentUser]?.removeWhere((n) => '${n['id']}' == seg[2]);
          return json({'ok': true});
        }
        if (path == '/me/lang' && req.method == 'PUT') {
          users[currentUser]!['lang'] = body?['lang'];
          return json({'ok': true});
        }
        if (path == '/places/gyms') {
          gymQueries.add('${req.url.queryParameters['q']}|${req.url.queryParameters['city']}');
          return json(gyms);
        }
        if (path.startsWith('/places/gyms/')) return json(gyms.firstWhere((g) => g['id'] == 'google:${seg.last}', orElse: () => {}));
        if (path == '/me/ai-plan') return json(aiPlan);
        if (path == '/me/ai-plan/checkout') {
          aiCheckoutMonths = (body as Map)['months'] as int;
          return json({'provider': 'cmi', 'url': 'https://pay.test/cmi'});
        }
        if (path == '/me/referral') return json({'code': 'AMI777', 'invited': 2, 'bonusDays': 14, 'daysPerFriend': 7});
        if (path == '/me/ai-chat') {
          if (req.method == 'POST') {
            aiChat.add({'id': aiChat.length + 1, 'role': 'user', 'text': (body as Map)['text'], 'createdAt': DateTime.now().toIso8601String()});
            final r = {'id': aiChat.length + 1, 'role': 'assistant', 'text': aiChatReply, 'createdAt': DateTime.now().toIso8601String()};
            aiChat.add(r);
            return json({'reply': r});
          }
          return json({'messages': aiChat, 'configured': true, 'left': 40});
        }
        if (path == '/me') {
          if (deleted.contains(currentUser)) return json({'error': 'Ce compte a été supprimé'}, 401);
          final u = users[currentUser]!;
          final coachId = u['coachId'] as String?;
          return json({
            ...u,
            'notices': notices[currentUser] ?? const [],
            'coach': coachId == null ? null : {'id': coachId, 'name': users[coachId]?['name'], 'brand': brands[coachId]},
            if (u['role'] != 'coach') ...{
              'coachMode': coachId != null ? 'humain' : u['coachMode'],
              'coachRequest': lastRequest == null ? null : {'id': 'r1', 'status': 'new', 'coachId': lastRequest!['coachId'], 'coachName': 'Coach Yassine'},
            },
            if (u['role'] == 'coach') ...{'brand': brands[u['id']], 'subscription': subscriptions[u['id']], 'isAdmin': admins.contains(u['id'])},
          });
        }
        if (path == '/coach/brand' && req.method == 'PUT') {
          final b = {'name': body['name'], 'color': body['color'], 'logoUrl': null};
          brands[currentUser!] = b;
          return json(b);
        }
        if (path == '/coach/plan/pay') return json(planPay);
        if (path == '/coach/plan/checkout') {
          lastPlanCheckout = body as Map<String, dynamic>;
          return json({'provider': body['provider'], 'url': 'https://paiement.test/${body['plan']}', 'amount': 0});
        }
        if (path.startsWith('/admin/platform')) {
          if (!admins.contains(currentUser)) return json({'error': 'Réservé au propriétaire de Coach212'}, 403);
          if (path == '/admin/platform' && req.method == 'PUT') platform['prices'] = (body as Map)['prices'];
          if (path == '/admin/platform/cmi' && req.method == 'PUT') {
            platform['cmi'] = {...platform['cmi'] as Map<String, dynamic>, 'status': body['mode'], 'clientId': body['clientId']};
          }
          return json(platform);
        }
        if (path == '/admin/overview') {
          if (!admins.contains(currentUser)) return json({'error': 'Réservé au propriétaire de Coach212'}, 403);
          final coaches = [
            for (final u in users.values.where((u) => u['role'] == 'coach'))
              {
                'id': u['id'], 'name': u['name'], 'email': u['email'], 'createdAt': '2026-11-01 10:00:00', 'isAdmin': admins.contains(u['id']),
                'brand': brands[u['id']] ?? {'name': u['name'], 'color': null, 'logoUrl': null},
                'subscription': subscriptions[u['id']] ?? {'plan': 'fondateur', 'status': 'actif', 'access': 'actif', 'canInvite': true},
                'clients': users.values.where((c) => c['coachId'] == u['id']).length, 'activeClients': 0, 'pendingInvites': 0, 'messagesWeek': 0,
              },
          ];
          return json({
            'totals': {'coaches': coaches.length, 'actifs': 1, 'essais': 1, 'essaisTermines': 0, 'expires': 0, 'suspendus': 0, 'clients': 1, 'activeClients': 0, 'monthlyRevenue': 0, 'currency': 'MAD'},
            'coaches': coaches,
          });
        }
        if (seg.length == 4 && seg[0] == 'admin' && seg[3] == 'subscription') {
          final sub = {...?subscriptions[seg[2]], ...body as Map<String, dynamic>};
          sub['access'] = sub['status'];
          sub['canInvite'] = sub['status'] != 'suspendu';
          subscriptions[seg[2]] = sub;
          return json(sub);
        }
        if (path == '/marketplace/coaches') {
          final sp = req.url.queryParameters['specialty'];
          return json({
            'coaches': directory.where((c) => sp == null || ((c['listing'] as Map)['specialties'] as List).contains(sp)).toList(),
            'specialties': ['Perte de poids', 'Ramadan'], 'languages': ['Darija'], 'cities': ['Casablanca'],
          });
        }
        if (seg.length == 4 && seg[0] == 'marketplace' && seg[3] == 'request') {
          lastRequest = {'coachId': seg[2], ...body as Map<String, dynamic>};
          users[currentUser]!['coachMode'] ??= 'ia';
          return json({'id': 'r1', 'status': 'new'});
        }
        if (seg.length == 4 && seg[0] == 'marketplace' && seg[3] == 'review') {
          lastReview = {'coachId': seg[2], ...body as Map<String, dynamic>};
          return json({'id': 'rv1', ...lastReview!});
        }
        if (seg.length == 3 && seg[0] == 'marketplace') {
          final c = directory.firstWhere((c) => c['id'] == seg[2]);
          final mine = users[currentUser]?['coachId'] == seg[2];
          return json({
            ...c, 'listed': true,
            'page': {'headline': c['headline'], 'bio': 'Coach diplômé', 'offers': [{'name': 'Premium', 'price': 900, 'period': 'mois', 'features': ['Suivi WhatsApp']}], 'testimonials': [], 'questions': ['Ton plus grand frein ?']},
            'reviewList': [{'id': 'rv0', 'rating': 5, 'comment': 'Super coach', 'author': 'Nadia B.', 'followed': 'suivi 3 mois', 'reply': null, 'updatedAt': '2026-11-01 10:00:00'}],
            'request': lastRequest?['coachId'] == seg[2] ? {'status': 'new'} : null,
            'myReview': lastReview, 'canReview': {'ok': mine, 'days': mine ? 40 : 0},
          });
        }
        if (path == '/me/coach/ia') {
          final u = users[currentUser]!
            ..['coachId'] = null
            ..['coachMode'] = 'ia';
          return json({'token': 'jeton-ia', 'user': u});
        }
        if (path == '/me/coach-request') {
          lastRequest = null;
          return json({'ok': true});
        }
        if (path == '/coach/listing') {
          if (req.method == 'PUT') listing = {...listing, ...body as Map<String, dynamic>, 'visible': body['listed'] == true, 'missing': <String>[]};
          return json(listing);
        }
        if (path == '/coach/reviews') return json({'rating': 4.8, 'count': 1, 'reviews': []});
        if (path == '/dishes') return json([]);
        if (seg.first == 'templates') {
          if (req.method == 'PUT') {
            templates[seg[1]] = body as Map<String, dynamic>;
            return json({'ok': true});
          }
          if (req.method == 'DELETE') {
            templates.remove(seg[1]);
            return json({'ok': true});
          }
          return json([for (final e in templates.entries) {...e.value, 'id': e.key}]);
        }
        if (path == '/messages-unread') return json({'unread': 0});
        if (path == '/coach/clients') {
          return json([
            for (final u in users.values.where((u) => u['coachId'] == currentUser))
              {'id': u['id'], 'name': u['name'], 'email': u['email'], 'profile': profiles[u['id']], 'lastLog': null, 'lastCheckin': null, 'lastMeasurement': null, 'unread': 1, 'alert': alert},
          ]);
        }
        if (path == '/me/wellbeing') {
          lastWellbeing = body as Map<String, dynamic>;
          return json({'ok': true, 'notified': (body['symptoms'] as List).isNotEmpty});
        }
        if (path == '/coach/risk') return json(risk);
        if (path == '/coach/alerts') return json(alert == null ? [] : [alert]);
        if (path.startsWith('/coach/alerts/')) {
          handled = {'id': seg[2], ...?body as Map<String, dynamic>?};
          alert = null;
          return json({'ok': true});
        }
        if (path == '/coach/page') {
          if (req.method == 'PUT') {
            coachPage = body as Map<String, dynamic>;
            return json({'ok': true, 'slug': body['slug'], 'url': 'http://api/p/${body['slug']}', 'previewUrl': 'http://api/p/${body['slug']}?apercu=x'});
          }
          final slug = coachPage?['slug'] ?? 'coach-test';
          return json({
            'saved': coachPage != null, 'slug': slug, 'published': coachPage?['published'] ?? false, 'data': coachPage?['data'] ?? {},
            'url': 'http://api/p/$slug', 'previewUrl': 'http://api/p/$slug?apercu=x',
          });
        }
        if (path == '/coach/leads') return json(leads);
        if (path.startsWith('/coach/leads/')) {
          final lead = leads.firstWhere((l) => l['id'] == seg[2]);
          if (seg[3] == 'accept' && lead['source'] == 'annuaire') {
            lead['status'] = 'accepted';
            users[lead['clientId']]?['coachId'] = currentUser;
            return json({'attached': true, 'clientId': lead['clientId'], 'name': lead['name'], 'phone': lead['phone'], 'subscription': 'Premium'});
          }
          if (seg[3] == 'accept') {
            lead['status'] = 'accepted';
            lead['inviteCode'] = 'LEAD2345';
            return json({'code': 'LEAD2345', 'name': lead['name'], 'phone': lead['phone']});
          }
          lead['status'] = 'declined';
          return json({'ok': true});
        }
        if (path == '/coach/invites') {
          lastInvite = body as Map<String, dynamic>?;
          return json({'code': 'ABCD2345'});
        }
        if (path == '/auth/activate') {
          if (body['code'] != 'ABCD2345') return json({'error': 'Code d\'activation invalide ou déjà utilisé'}, 403);
          final u = users[currentUser]!..['coachId'] = 'coach1';
          return json({'token': 'jeton2', 'user': u});
        }
        if (seg.first == 'messages' && seg.length == 3 && seg[2] == 'voice') {
          final form = req.body;
          final ms = RegExp(r'name="durationMs"\r\n\r\n(\d+)').firstMatch(form)?.group(1);
          messages.add({
            'id': messages.length + 1, 'from': currentUser, 'to': seg[1], 'body': '🎤 Message vocal',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'kind': 'voice', 'mediaUrl': 'http://api/photos/voice/x?exp=1&sig=s', 'mediaType': 'audio/mp4', 'durationMs': int.parse(ms ?? '0'),
          });
          return json(messages.last);
        }
        if (seg.first == 'messages') {
          if (req.method == 'POST') {
            messages.add({'id': messages.length + 1, 'from': currentUser, 'to': seg[1], 'body': body['body'], 'createdAt': DateTime.now().toUtc().toIso8601String()});
            return json(messages.last);
          }
          final after = int.tryParse(req.url.queryParameters['after'] ?? '') ?? 0;
          return json(messages.where((m) => (m['from'] == seg[1] || m['to'] == seg[1]) && (m['id'] as int) > after).toList());
        }
        if (path == '/me/subscription') {
          return json({'subscription': subscription, 'instructions': 'RIB 0123 4567', 'graceDays': 3, 'checkoutUrl': null, 'onlinePayment': onlinePayment, 'pending': declared, 'history': []});
        }
        if (path == '/me/subscription/checkout') {
          checkouts++;
          return json({'url': 'https://checkout.stripe.com/c/pay/cs_test_1', 'id': 'cs_test_1'});
        }
        if (path == '/coach/stripe' || path == '/coach/stripe/refresh') {
          return json({
            'available': stripeStatus != null,
            'connectAvailable': stripeStatus != null,
            'status': stripeStatus ?? 'none',
            'acceptsCards': stripeStatus == 'ready',
            'feePercent': 0,
            'countries': [{'code': 'FR', 'name': 'France'}],
          });
        }
        if (path == '/me/subscription/declare') {
          declared = {'id': 'p1', 'amount': subscription?['price'] ?? 0, 'method': body['method'], 'status': 'pending'};
          return json({'ok': true, 'id': 'p1'});
        }
        if (path == '/coach/billing') {
          return json({
            'today': '2026-12-01',
            'settings': {'instructions': '', 'graceDays': 3, 'remindersEnabled': true, 'autoSuspend': true},
            'plans': billingPlans,
            'clients': [
              for (final u in users.values.where((u) => u['coachId'] == currentUser))
                {'id': u['id'], 'name': u['name'], 'avatarUrl': null, 'phone': null, 'subscription': subscription, 'pending': []},
            ],
            'totals': {'monthlyRevenue': subscription?['price'] ?? 0, 'collectedThisMonth': 0, 'late': 0, 'suspended': 0, 'pending': 0},
          });
        }
        if (path == '/coach/billing/plans') {
          billingPlans.add({'id': 'plan${billingPlans.length + 1}', 'active': true, 'currency': 'MAD', ...body as Map<String, dynamic>});
          return json(billingPlans.last);
        }
        if (seg.length == 4 && seg[1] == 'billing' && seg[2] == 'clients' && req.method == 'PUT') {
          final plan = billingPlans.firstWhere((p) => p['id'] == body['planId']);
          subscription = {
            'planId': plan['id'], 'planName': plan['name'], 'price': plan['price'], 'currency': 'MAD', 'months': plan['months'],
            'status': 'active', 'startDate': body['startDate'], 'paidUntil': '2026-11-30', 'state': 'grace', 'daysLeft': -1, 'suspended': false,
          };
          return json(subscription);
        }
        if (seg.length == 5 && seg[1] == 'billing' && seg[4] == 'payments' && req.method == 'POST') {
          payments.add(body as Map<String, dynamic>);
          subscription = {...?subscription, 'paidUntil': '2026-12-30', 'state': 'active', 'daysLeft': 29};
          return json({'id': 'pay1', 'amountCents': 40000, 'months': 1, 'periodStart': '2026-12-01', 'periodEnd': '2026-12-30'});
        }
        if (suspended && seg.first == 'users') return json({'error': 'Accès suspendu : abonnement à régler', 'code': 'subscription_suspended'}, 402);
        if (seg.first == 'images') return json([]);
        if (path == '/coach/ai-check') return json({'ok': true, 'model': 'claude-opus-5-5'});
        if (seg.first == 'users' && seg.length == 3 && seg[2] == 'health-doc') {
          healthDocKinds.add(RegExp(r'name="kind"\r\n\r\n([^\r]*)').firstMatch(latin1.decode(req.bodyBytes))?.group(1) ?? '');
          return healthDoc == null ? json({'error': "La lecture des documents n'est pas encore activée."}, 503) : json(healthDoc);
        }
        if (seg.first == 'users' && seg.length == 3 && seg[2] == 'food-photo') {
          foodPhotoHints.add(RegExp(r'name="hint"\r\n\r\n([^\r]*)').firstMatch(latin1.decode(req.bodyBytes))?.group(1) ?? '');
          return foodPhoto == null ? json({'error': "L'analyse de photo n'est pas encore activée."}, 503) : json(foodPhoto);
        }
        if (seg.first == 'users') {
          final uid = seg[1];
          switch (seg[2]) {
            case 'profile':
              if (req.method == 'PUT') {
                profiles[uid] = body as Map<String, dynamic>;
                return json({'ok': true});
              }
              return json({'data': profiles[uid]});
            case 'training-split':
              if (req.method == 'PUT') {
                splits[uid] = (body as Map<String, dynamic>)['split'] as String;
                return json({'ok': true, 'split': splits[uid]});
              }
              return json({'split': splits[uid] ?? 'auto'});
            case 'ai-coach':
              final st = aiCoach.putIfAbsent(uid, () => {
                    'mode': 'off', 'active': users[uid]?['coachId'] == null, 'configured': true,
                    'hasHumanCoach': users[uid]?['coachId'] != null, 'lastRunAt': null, 'history': <Map<String, dynamic>>[],
                  });
              final history = st['history'] as List;
              if (seg.length == 4 && seg[3] == 'photo-consent') {
                st['photoConsent'] = (body as Map)['consent'];
                return json({'ok': true, 'photoConsent': st['photoConsent']});
              }
              if (req.method == 'PUT') {
                st['mode'] = (body as Map)['mode'];
                st['active'] = st['mode'] == 'auto' || st['hasHumanCoach'] != true;
                return json({'ok': true, 'mode': st['mode']});
              }
              if (seg.length == 4 && seg[3] == 'run') {
                aiRuns++;
                final entry = {
                  'id': history.length + 1, 'createdAt': '2026-11-30T09:00:00.000Z', 'trigger': 'manual', 'status': 'applied',
                  'before': {'kcal': 2300, 'proteinG': 170, 'fatG': 70, 'carbsG': 245, 'mealStructure': null},
                  'after': {'kcal': 2150, 'proteinG': 175, 'fatG': 65, 'carbsG': 210, 'mealStructure': null},
                  'reason': 'Poids stable depuis 2 semaines avec un bon suivi.', 'message': 'Bravo pour ta régularité ! On baisse un peu les calories.',
                  'guards': <String>[],
                  'assessment': {
                    'bodyFatPct': st['photoConsent'] == true ? 18 : null, 'bodyFatLow': st['photoConsent'] == true ? 16 : null, 'bodyFatHigh': st['photoConsent'] == true ? 20 : null,
                    'photoComparison': st['photoConsent'] == true ? 'Taille plus fine de face.' : '', 'trainingSummary': 'Squat en progrès sur 3 séances.',
                    'photosAnalysed': st['photoConsent'] == true ? 8 : 0,
                  },
                  'loadsBefore': <String, dynamic>{},
                  'loadsAfter': {'squat_barre': {'weightKg': 82.5, 'reps': 8, 'sets': 3, 'note': '+2,5 kg', 'setAt': '2026-11-30T09:00:00.000Z'}},
                };
                history.insert(0, entry);
                plans['$uid/loads'] = {...?plans['$uid/loads'], ...entry['loadsAfter'] as Map<String, dynamic>};
                st['lastRunAt'] = entry['createdAt'];
                plans['$uid/targets'] = {'overrides': {'kcal': 2150, 'proteinG': 175, 'fatG': 65, 'carbsG': 210}};
                return json(entry);
              }
              if (seg.length == 5 && seg[4] == 'revert') {
                final e = history.firstWhere((h) => h['id'] == int.parse(seg[3])) as Map<String, dynamic>;
                e['status'] = 'reverted';
                plans['$uid/targets'] = {'overrides': e['before']};
                plans.remove('$uid/loads');
                return json(e);
              }
              return json(st);
            case 'plans':
              final k = '$uid/${seg[3]}';
              if (req.method == 'PUT') {
                plans[k] = body as Map<String, dynamic>;
                return json({'ok': true});
              }
              return json({'data': plans[k]});
            case 'scan':
              if (seg[3] == 'batch') {
                final list = [for (final c in (body['barcodes'] as List)) products[c] ?? {'code': c, 'found': false}];
                final found = list.where((p) => p['found'] != false).toList();
                return json({
                  'products': [for (final p in list) {'product': p, 'alert': alertOf(p)}],
                  'summary': {
                    'count': list.length, 'analysed': found.length,
                    'averageScore': found.isEmpty ? null : (found.map((p) => p['score'] as int).reduce((a, b) => a + b) / found.length).round(),
                    'ratings': {'excellent': 0, 'bon': 1, 'mediocre': 1, 'mauvais': 0},
                    'avoid': [for (final p in found) if (alertOf(p)['level'] == 'rouge') {'code': p['code'], 'name': p['name'], ...alertOf(p)}],
                    'ultraProcessed': [for (final p in found) if (p['nova'] == 4) {'code': p['code'], 'name': p['name']}],
                    'notHalal': [], 'doubtfulHalal': [], 'allergens': ['milk'],
                    'notFound': [for (final p in list) if (p['found'] == false) p['code']],
                  },
                  'approximations': [],
                });
              }
              final p = products[seg[3]];
              if (p == null) return json({'error': 'Produit inconnu des bases Open Food Facts.', 'code': 'not_found'}, 404);
              return json({'product': p, 'alert': alertOf(p), 'approximations': ['SOPK : analysé comme une sensibilité au sucre (approximation, pas un diagnostic).']});
            case 'records':
              final k = '$uid/${seg[3]}';
              final map = records.putIfAbsent(k, () => {});
              if (req.method == 'PUT') {
                map[Uri.decodeComponent(seg[4])] = body as Map<String, dynamic>;
                return json({'ok': true});
              }
              if (req.method == 'DELETE') {
                map.remove(Uri.decodeComponent(seg[4]));
                return json({'ok': true});
              }
              final list = map.entries.map((e) => {'id': e.key, 'date': e.value['date'], 'data': e.value['data']}).toList()
                ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
              return json(list);
          }
        }
        return json({'error': 'route inconnue $path'}, 404);
      });
}
