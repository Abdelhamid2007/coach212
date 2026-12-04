// Mode hors ligne : copie des données du client gardée sur l'appareil, et file des saisies
// faites sans réseau, envoyées dans l'ordre dès que le réseau revient.
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// Une erreur sans réponse du serveur (pas de réseau, délai dépassé, portail Wi-Fi…).
/// Une [ApiException] veut dire que le serveur a répondu : ce n'est pas un problème de réseau.
bool isNetworkError(Object e) => e is! ApiException;

/// Délai au-delà duquel une requête est considérée comme perdue (réseau très faible).
const offlineLoadTimeout = Duration(seconds: 20);
const offlineWriteTimeout = Duration(seconds: 15);

/// Saisie en attente d'envoi.
class PendingWrite {
  PendingWrite({required this.uid, required this.op, this.kind = '', this.id = '', this.date = '', this.data});
  final String uid;
  /// put (enregistrer un record), del (supprimer un record) ou profile (enregistrer le profil).
  final String op;
  final String kind;
  final String id;
  final String date;
  final Map<String, dynamic>? data;

  /// Deux saisies sur le même élément : seule la dernière compte.
  String get key => op == 'profile' ? '$uid/profile' : '$uid/$kind/$id';

  Map<String, dynamic> toJson() => {'uid': uid, 'op': op, 'kind': kind, 'id': id, 'date': date, 'data': data};
  factory PendingWrite.fromJson(Map<String, dynamic> j) => PendingWrite(
        uid: j['uid'] as String? ?? '',
        op: j['op'] as String? ?? 'put',
        kind: j['kind'] as String? ?? '',
        id: j['id'] as String? ?? '',
        date: j['date'] as String? ?? '',
        data: (j['data'] as Map?)?.cast<String, dynamic>(),
      );

  Future<void> send(Api api) => switch (op) {
        'del' => api.deleteRecord(uid, kind, id),
        'profile' => api.saveProfile(uid, data ?? const {}),
        _ => api.saveRecord(uid, kind, id, date, data ?? const {}),
      };
}

class OfflineStore {
  static const kQueue = 'coach212_pending_writes';
  static String snapshotKey(String uid) => 'coach212_offline_$uid';

  static Future<List<PendingWrite>> queue() async {
    final raw = (await SharedPreferences.getInstance()).getStringList(kQueue) ?? const [];
    return [
      for (final r in raw)
        if (_decode(r) case final Map<String, dynamic> m) PendingWrite.fromJson(m),
    ];
  }

  static Object? _decode(String s) {
    try {
      return jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveQueue(List<PendingWrite> list) async =>
      (await SharedPreferences.getInstance()).setStringList(kQueue, [for (final w in list) jsonEncode(w.toJson())]);

  /// Ajoute une saisie à la file ; une saisie plus ancienne sur le même élément est remplacée.
  static Future<void> enqueue(PendingWrite w) async {
    final list = await queue();
    list.removeWhere((x) => x.key == w.key);
    list.add(w);
    await _saveQueue(list);
  }

  static Future<int> count(String uid) async => (await queue()).where((w) => w.uid == uid).length;

  /// Retire de la file les saisies d'un client qui correspondent à [test] (ex. « Recommencer à zéro »).
  static Future<void> drop(String uid, bool Function(PendingWrite w) test) async {
    final list = await queue();
    list.removeWhere((w) => w.uid == uid && test(w));
    await _saveQueue(list);
  }

  /// Envoie les saisies en attente de [uid], dans l'ordre. S'arrête au premier échec réseau
  /// (le reste attend le prochain essai). Une saisie refusée par le serveur (4xx) est abandonnée.
  /// Renvoie le nombre de saisies envoyées, ou lève l'erreur réseau si rien n'a pu partir.
  static Future<int> flush(Api api, String uid) async {
    final list = await queue();
    final mine = list.where((w) => w.uid == uid).toList();
    if (mine.isEmpty) return 0;
    var sent = 0;
    Object? networkError;
    final done = <PendingWrite>{};
    for (final w in mine) {
      try {
        await w.send(api).timeout(offlineWriteTimeout);
        sent++;
        done.add(w);
      } on ApiException catch (e) {
        final retry = e.status == null || e.status! >= 500 || e.status == 401 || e.status == 402 || e.status == 429;
        if (retry) {
          networkError = e;
          break;
        }
        done.add(w); // refusée pour de bon : on ne bloque pas les suivantes
      } catch (e) {
        networkError = e;
        break;
      }
    }
    // Relit la file : une saisie a pu être ajoutée pendant l'envoi.
    final now = await queue();
    now.removeWhere((w) => done.any((d) => identical(d, w) || (d.key == w.key && jsonEncode(d.toJson()) == jsonEncode(w.toJson()))));
    await _saveQueue(now);
    if (sent == 0 && networkError != null) throw networkError;
    return sent;
  }

  static Future<Map<String, dynamic>?> loadSnapshot(String uid) async {
    final raw = (await SharedPreferences.getInstance()).getString(snapshotKey(uid));
    if (raw == null) return null;
    final m = _decode(raw);
    return m is Map<String, dynamic> ? m : null;
  }

  static Future<void> saveSnapshot(String uid, Map<String, dynamic> data) async =>
      (await SharedPreferences.getInstance()).setString(snapshotKey(uid), jsonEncode(data));

  static Future<void> clearSnapshot(String uid) async => (await SharedPreferences.getInstance()).remove(snapshotKey(uid));
}
