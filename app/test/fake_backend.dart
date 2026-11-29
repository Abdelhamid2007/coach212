// Faux backend en mémoire pour les tests d'interface (mêmes routes que l'API Worker).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeBackend {
  final users = <String, Map<String, dynamic>>{};
  final profiles = <String, Map<String, dynamic>>{};
  final records = <String, Map<String, Map<String, dynamic>>>{}; // "uid/kind" -> id -> {date,data}
  final plans = <String, Map<String, dynamic>>{};
  final messages = <Map<String, dynamic>>[];
  String? currentUser;
  Map<String, dynamic>? lastInvite;
  Map<String, dynamic>? lastWellbeing;
  Map<String, dynamic>? alert; // alerte santé ouverte du client
  Map<String, dynamic>? handled;

  Map<String, dynamic> addUser(String id, String role, {String? coachId}) =>
      users[id] = {'id': id, 'role': role, 'name': role == 'coach' ? 'Coach Test' : 'Client Test', 'email': '$id@test.ma', 'coachId': coachId};

  http.Client get client => MockClient((req) async {
        final path = req.url.path;
        final seg = path.split('/').where((s) => s.isNotEmpty).toList();
        http.Response json(Object? o, [int code = 200]) =>
            http.Response.bytes(utf8.encode(jsonEncode(o)), code, headers: {'content-type': 'application/json'});
        final body = req.body.isEmpty ? null : jsonDecode(req.body);

        if (path == '/me') {
          final u = users[currentUser]!;
          return json({...u, 'coach': u['coachId'] == null ? null : {'id': u['coachId'], 'name': users[u['coachId']]?['name']}});
        }
        if (path == '/dishes') return json([]);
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
        if (path == '/coach/alerts') return json(alert == null ? [] : [alert]);
        if (path.startsWith('/coach/alerts/')) {
          handled = {'id': seg[2], ...?body as Map<String, dynamic>?};
          alert = null;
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
        if (seg.first == 'messages') {
          if (req.method == 'POST') {
            messages.add({'id': messages.length + 1, 'from': currentUser, 'to': seg[1], 'body': body['body'], 'createdAt': DateTime.now().toUtc().toIso8601String()});
            return json(messages.last);
          }
          return json(messages.where((m) => m['from'] == seg[1] || m['to'] == seg[1]).toList());
        }
        if (seg.first == 'images') return json([]);
        if (seg.first == 'users') {
          final uid = seg[1];
          switch (seg[2]) {
            case 'profile':
              if (req.method == 'PUT') {
                profiles[uid] = body as Map<String, dynamic>;
                return json({'ok': true});
              }
              return json({'data': profiles[uid]});
            case 'plans':
              final k = '$uid/${seg[3]}';
              if (req.method == 'PUT') {
                plans[k] = body as Map<String, dynamic>;
                return json({'ok': true});
              }
              return json({'data': plans[k]});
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
