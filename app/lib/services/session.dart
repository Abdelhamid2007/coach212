// État de l'application : utilisateur connecté et données du client chargées.
import 'package:coach212/l10n/l10n.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Element, ThemeMode, WidgetsBinding;
import 'package:shared_preferences/shared_preferences.dart';

import 'sounds.dart';

import '../core/ai_coach.dart';
import '../core/alternatives.dart';
import '../core/challenges.dart';
import '../core/daily.dart';
import '../core/dishes.dart';
import '../core/models.dart';
import '../core/nutrition.dart';
import '../core/occasions.dart';
import '../core/planner.dart';
import '../core/plate.dart';
import '../core/training.dart';
import 'api.dart';
import 'biometric.dart';
import 'health_sync.dart';
import 'home_widget.dart';
import '../core/home_widget.dart';
import 'notifications.dart';
import 'offline.dart';
import '../core/recovery.dart';
import '../core/wellbeing.dart';
import '../core/mind.dart' show MindLog;
import 'passkey.dart';

/// Données d'un client, utilisées par l'espace client et par le coach qui consulte un client.
class ClientData extends ChangeNotifier {
  ClientData(this.api, this.uid);
  final Api api;
  final String uid;

  Profile? profile;
  TargetOverrides overrides = TargetOverrides();
  /// Les dernières cibles ont été écrites par le coach IA (sert aux anciens réglages sans auteur).
  bool aiWroteTargets = false;
  Map<String, dynamic> coachRules = {};
  /// Ajouts du coach IA au plan de repas (protéines, micronutriments).
  List<AiAddition> aiAdditions = [];
  Map<Slot, List<String>> pinned = {};
  String nutritionNotes = '';
  Program? program;
  /// Système d'entraînement choisi par le coach (sert au programme généré tant que le coach n'en a pas envoyé).
  TrainingSplit split = TrainingSplit.auto;
  /// Système réellement suivi : celui du coach, sinon celui choisi par le client dans son profil.
  TrainingSplit get activeSplit => profile == null ? split : effectiveSplit(split, profile!);
  /// Remplacements gardés par le client pour les prochaines séances : exercice du programme → exercice choisi.
  Map<String, String> swaps = {};
  /// Augmente à chaque analyse lancée par le bilan : la carte « Coach IA » se recharge.
  final ValueNotifier<int> aiRuns = ValueNotifier(0);
  /// Charges prescrites par le coach IA pour la prochaine séance (par exercice).
  Map<String, AiLoad> aiLoads = {};
  List<Dish> coachDishes = [];
  /// Abonnement Coach IA (essai, échéance) ; null si inconnu.
  Map<String, dynamic>? aiPlan;
  /// Essai fini sans abonnement : l'app affiche l'écran d'abonnement.
  bool get aiExpired => aiPlan?['active'] == false;
  List<Map<String, dynamic>> measurements = [];
  Map<String, Map<String, dynamic>> dayLogs = {};
  List<Map<String, dynamic>> foodEntries = [];
  List<Map<String, dynamic>> checkins = [];
  List<Map<String, dynamic>> sessions = [];
  List<Map<String, dynamic>> photos = [];
  bool loading = true;
  String? error;
  /// Accès coupé pour abonnement impayé (réponse 402 de l'API).
  bool suspended = false;

  List<Dish> get allDishes => [...coachDishes, ...starterDishes];

  /// Garde une copie des données sur l'appareil pour ouvrir l'app sans réseau (client connecté).
  bool offlineCache = false;
  /// Réessaie tout seul toutes les 30 s tant que le réseau manque ou que des saisies attendent.
  bool autoRetry = false;
  /// Pas de réseau au dernier essai : l'app montre la copie gardée sur l'appareil.
  bool offline = false;
  /// Saisies (journal, repas, eau, poids, séances…) faites sans réseau et pas encore envoyées.
  int pendingWrites = 0;
  int _queuedWrites = 0;
  /// Date de la copie affichée hors ligne.
  DateTime? offlineSince;
  Timer? _retryTimer;
  bool _syncing = false;

  /// Données brutes reçues du serveur qui ne changent pas sur l'appareil (plans, plats du coach…).
  Map<String, dynamic> _rawPlans = {};

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      loading = true;
      error = null;
      suspended = false;
      notifyListeners();
    }
    try {
      // Saisies faites hors ligne : envoyées avant de relire, pour que le serveur soit à jour.
      try {
        await _flushWrites();
      } catch (e) {
        if (isNetworkError(e)) rethrow;
      }
      final raw = await _fetch().timeout(offlineLoadTimeout);
      _apply(raw);
      offline = false;
      offlineSince = null;
      error = null;
      suspended = false;
      await _overlayPending();
      _persist();
    } catch (e) {
      final cached = isNetworkError(e) ? await OfflineStore.loadSnapshot(uid) : null;
      if (cached != null && (!silent || profile == null)) {
        try {
          _apply(cached);
          await _overlayPending();
          offline = true;
          offlineSince = DateTime.tryParse('${cached['savedAt'] ?? ''}');
          error = null;
        } catch (_) {
          error = e.toString();
        }
      } else if (silent && isNetworkError(e)) {
        offline = true;
      } else if (!silent || !isNetworkError(e)) {
        error = e.toString();
        suspended = e is ApiException && e.status == 402;
      }
    }
    loading = false;
    await _countPending();
    notifyListeners();
    _scheduleRetry();
    // Séances finies hors ligne : envoyées dès que le réseau revient.
    if (error == null && !offline) unawaited(flushPendingSessions().catchError((_) => 0));
  }

  Future<Map<String, dynamic>> _fetch() async {
    final from = isoDate(DateTime.now().subtract(const Duration(days: 120)));
    final results = await Future.wait([
      api.profile(uid),
      api.plan(uid, 'targets'),
      api.plan(uid, 'nutrition'),
      api.plan(uid, 'training'),
      api.dishes(),
      api.records(uid, 'measurement'),
      api.records(uid, 'daylog', from: from),
      api.records(uid, 'food', from: isoDate(DateTime.now().subtract(const Duration(days: 30)))),
      api.records(uid, 'checkin'),
      // Un an de séances pour les courbes de charge et les records.
      api.records(uid, 'session', from: isoDate(DateTime.now().subtract(const Duration(days: 365)))),
      api.records(uid, 'photo'),
      // Toléré si l'API n'a pas encore les paniers.
      api.records(uid, 'basket', from: isoDate(DateTime.now().subtract(const Duration(days: 30)))).catchError((_) => <Map<String, dynamic>>[]),
      // Toléré si l'API n'a pas encore les défis.
      api.plan(uid, 'challenges').catchError((_) => null),
      // Toléré si l'API n'a pas encore le choix du système d'entraînement.
      api.trainingSplit(uid).catchError((_) => TrainingSplit.auto),
      // Toléré si l'API n'a pas encore les remplacements d'exercices.
      api.records(uid, 'swap').catchError((_) => <Map<String, dynamic>>[]),
      // Toléré si l'API n'a pas encore les charges du coach IA.
      api.plan(uid, 'loads').catchError((_) => null),
      // Abonnement Coach IA (hors ligne ou API ancienne : pas de blocage).
      api.aiPlan().then<Map<String, dynamic>?>((v) => v).catchError((_) => aiPlan),
      // « Mes analyses » (toléré si l'API ne les a pas encore).
      api.records(uid, 'healthdoc').catchError((_) => <Map<String, dynamic>>[]),
    ]);
    return {
      'profile': results[0],
      'targets': results[1],
      'nutrition': results[2],
      'training': results[3],
      'dishes': results[4],
      'measurement': results[5],
      'daylog': results[6],
      'food': results[7],
      'checkin': results[8],
      'session': results[9],
      'photo': results[10],
      'basket': results[11],
      'challenges': results[12],
      'split': (results[13] as TrainingSplit).name,
      'swap': results[14],
      'loads': results[15],
      'aiPlan': results[16],
      'healthdoc': results[17],
    };
  }

  static List<Map<String, dynamic>> _list(Object? v) => [for (final r in (v as List? ?? const [])) _map(r)!];
  static Map<String, dynamic>? _map(Object? v) => v is Map<String, dynamic> ? v : (v as Map?)?.cast<String, dynamic>();

  /// Remplit les données à partir de la réponse du serveur ou de la copie gardée sur l'appareil.
  void _apply(Map<String, dynamic> raw) {
    _rawPlans = {for (final k in const ['targets', 'nutrition', 'training', 'dishes', 'loads']) k: raw[k]};
    aiPlan = _map(raw['aiPlan']);
    final p = _map(raw['profile']);
    profile = p == null ? null : Profile.fromJson(p);
    final t = _map(raw['targets']);
    overrides = TargetOverrides.fromJson(_map(t?['overrides']));
    aiWroteTargets = t?['ai'] != null;
    coachRules = _map(t?['rules']) ?? {};
    aiAdditions = AiAddition.listFromJson(t?['aiAdditions']);
    final n = _map(raw['nutrition']);
    pinned = {
      for (final e in (_map(n?['pinned']) ?? {}).entries)
        if (Slot.values.any((s) => s.name == e.key)) Slot.values.byName(e.key): (e.value as List).cast<String>(),
    };
    nutritionNotes = n?['notes'] as String? ?? '';
    final tr = _map(raw['training']);
    program = tr == null ? null : Program.fromJson(tr);
    coachDishes = _list(raw['dishes']).map(Dish.fromJson).toList();
    measurements = _list(raw['measurement']);
    dayLogs = {for (final r in _list(raw['daylog'])) r['date'] as String: _map(r['data']) ?? {}};
    foodEntries = _list(raw['food']);
    checkins = _list(raw['checkin']);
    sessions = _list(raw['session']);
    photos = _list(raw['photo']);
    healthDocs = _list(raw['healthdoc']);
    baskets = _list(raw['basket']);
    challenges = Challenge.listFromPlan(_map(raw['challenges']));
    split = TrainingSplit.values.firstWhere((s) => s.name == raw['split'], orElse: () => TrainingSplit.auto);
    final sw = _list(raw['swap']).where((r) => r['id'] == swapRecordId).firstOrNull;
    aiLoads = AiLoad.mapFromJson(raw['loads']);
    swaps = {
      for (final e in (((sw?['data'] as Map?)?['swaps'] as Map?) ?? const {}).entries)
        if (e.key is String && e.value is String) e.key as String: e.value as String,
    };
  }

  /// Copie actuelle des données, au format de la réponse du serveur.
  Map<String, dynamic> _snapshot() => {
        ..._rawPlans,
        'savedAt': DateTime.now().toIso8601String(),
        'profile': profile?.toJson(),
        'aiPlan': aiPlan,
        'measurement': measurements,
        'daylog': [for (final e in dayLogs.entries) {'id': e.key, 'date': e.key, 'data': e.value}],
        'food': foodEntries,
        'checkin': checkins,
        'session': sessions,
        'photo': photos,
        'healthdoc': healthDocs,
        'basket': baskets,
        'challenges': {'items': [for (final c in challenges) c.toJson()]},
        'split': split.name,
        'swap': [
          {'id': swapRecordId, 'data': {'swaps': swaps}},
        ],
      };

  bool _persisting = false;
  bool _persistAgain = false;

  /// Enregistre la copie sur l'appareil (une écriture à la fois, la dernière version gagne).
  void _persist() {
    if (!offlineCache || profile == null) return;
    if (_persisting) {
      _persistAgain = true;
      return;
    }
    _persisting = true;
    () async {
      do {
        _persistAgain = false;
        try {
          await OfflineStore.saveSnapshot(uid, _snapshot());
        } catch (_) {}
      } while (_persistAgain);
      _persisting = false;
    }();
  }

  /// Réapplique les saisies pas encore envoyées sur les données reçues (elles sont plus récentes).
  Future<void> _overlayPending() async {
    for (final w in await OfflineStore.queue()) {
      if (w.uid != uid) continue;
      final d = w.data ?? const <String, dynamic>{};
      if (w.op == 'profile') {
        profile = Profile.fromJson(d);
      } else if (w.op == 'del') {
        _recordList(w.kind)?.removeWhere((r) => r['id'] == w.id);
      } else if (w.kind == 'daylog') {
        dayLogs[w.id] = d;
      } else if (w.kind == 'swap') {
        swaps = {for (final e in ((d['swaps'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'};
      } else if (_recordList(w.kind) case final list?) {
        list.removeWhere((r) => r['id'] == w.id);
        list.add({'id': w.id, 'date': w.date, 'data': d});
        list.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
      }
    }
  }

  List<Map<String, dynamic>>? _recordList(String kind) => switch (kind) {
        'food' => foodEntries,
        'measurement' => measurements,
        'checkin' => checkins,
        'session' => sessions,
        'basket' => baskets,
        _ => null,
      };

  Future<void> _countPending() async {
    final before = pendingWrites;
    try {
      final prefs = await SharedPreferences.getInstance();
      final sessionsWaiting = (prefs.getStringList(kPendingSessions) ?? const []).where((r) => (jsonDecode(r) as Map)['uid'] == uid).length;
      _queuedWrites = await OfflineStore.count(uid);
      pendingWrites = _queuedWrites + sessionsWaiting;
    } catch (_) {}
    if (before != pendingWrites) notifyListeners();
  }

  /// Envoie une saisie ; sans réseau, elle est gardée sur l'appareil et partira au retour du réseau.
  /// Une erreur du serveur (accès refusé, abonnement…) remonte comme avant.
  Future<void> _send(PendingWrite w) async {
    _persist();
    // Des saisies attendent déjà : celle-ci passe après, pour garder l'ordre.
    if (offline || _queuedWrites > 0) {
      await _queue(w);
      if (!offline) unawaited(sync());
      return;
    }
    try {
      await w.send(api).timeout(offlineWriteTimeout);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      await _queue(w);
    }
  }

  Future<void> _queue(PendingWrite w) async {
    await OfflineStore.enqueue(w);
    if (!offline) {
      offline = true;
      offlineSince ??= DateTime.now();
    }
    await _countPending();
    notifyListeners();
    _scheduleRetry();
  }

  Future<void> _flushWrites() async {
    await OfflineStore.flush(api, uid);
    await _countPending();
  }

  /// Retour du réseau : envoie les saisies en attente puis recharge les données (sans écran de chargement).
  /// Renvoie vrai si l'app est de nouveau en ligne.
  Future<bool> sync() async {
    if (_syncing) return !offline;
    _syncing = true;
    try {
      if (offline) {
        await load(silent: true);
      } else {
        try {
          await _flushWrites();
          if (pendingWrites > 0) await flushPendingSessions();
        } catch (e) {
          if (isNetworkError(e)) offline = true;
        }
        await _countPending();
        notifyListeners();
        _scheduleRetry();
      }
    } finally {
      _syncing = false;
    }
    return !offline;
  }

  void _scheduleRetry() {
    final need = autoRetry && (offline || pendingWrites > 0);
    if (!need) {
      _retryTimer?.cancel();
      _retryTimer = null;
    } else {
      _retryTimer ??= Timer.periodic(const Duration(seconds: 30), (_) => sync());
    }
  }

  /// Plus de nouvel essai automatique (déconnexion, autre compte).
  void stopRetry() {
    autoRetry = false;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  @override
  void dispose() {
    stopRetry();
    super.dispose();
  }

  // ----- Journée -----

  Map<String, dynamic> dayLog(String date) => dayLogs[date] ?? {};

  /// Types de rappels coupés par le client : le dernier choix enregistré vaut pour les jours suivants.
  Set<String> get remindersOff {
    final today = isoDate(DateTime.now());
    final keys = dayLogs.keys.where((k) => k.compareTo(today) <= 0 && dayLogs[k]!['remindersOff'] is List).toList()..sort();
    if (keys.isEmpty) return {};
    return (dayLogs[keys.last]!['remindersOff'] as List).cast<String>().toSet();
  }

  /// Rappels des prochains jours, placés sur le calendrier (hier soir inclus pour les rappels après minuit).
  List<TimedReminder> upcomingReminders({int days = 7, DateTime? now}) {
    final p = profile;
    if (p == null) return [];
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final list = <(DateTime, List<Reminder>)>[];
    final waterDone = <DateTime>{};
    for (var i = -1; i < days; i++) {
      final d = DateTime(today.year, today.month, today.day + i);
      final t = targets(d);
      list.add((d, remindersForDay(p, dayContext(d), t.waterMl, date: d, drunkMl: waterDrunk(d), fromMinutes: waterRemindersFrom(d, n),
          nextDayFasting: dayContext(d.add(const Duration(days: 1))).fasting)));
      if (((dayLog(isoDate(d))['waterMl'] as num?) ?? 0) >= t.waterMl) waterDone.add(d);
    }
    return timedReminders(list, now: n, wakeTime: p.wakeTime, disabledKinds: remindersOff, waterDoneDays: waterDone, city: p.city);
  }

  /// Eau bue ce jour-là (ml).
  int waterDrunk(DateTime date) => ((dayLog(isoDate(date))['waterMl'] as num?) ?? 0).round();

  /// Heure de la ville du client (minutes depuis 0 h de [date]) à partir de laquelle placer les rappels d'eau :
  /// maintenant, et au moins 45 min après le dernier verre noté. Null pour un jour à venir.
  int? waterRemindersFrom(DateTime date, DateTime now) {
    final city = profile?.city;
    final base = DateTime(date.year, date.month, date.day);
    int sinceBase(DateTime instant) => (city == null ? instant : cityWallClock(instant, city)).difference(base).inMinutes;
    final nowMin = sinceBase(now);
    if (nowMin < 0) return null;
    var from = nowMin;
    final at = DateTime.tryParse('${dayLog(isoDate(date))['waterAt'] ?? ''}');
    if (at != null) from = math.max(from, sinceBase(at) + 45);
    return from;
  }

  DayContext dayContext(DateTime date) {
    final saved = dayLogs[isoDate(date)]?['context'];
    if (saved is Map<String, dynamic>) return DayContext.fromJson(saved);
    return defaultDayContext(profile!, date, ramadan: profile!.ramadanActive);
  }

  Future<void> updateDayLog(DateTime date, Map<String, dynamic> changes) async {
    final key = isoDate(date);
    final data = {...dayLog(key), ...changes};
    dayLogs[key] = data;
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'put', kind: 'daylog', id: key, date: key, data: data));
  }

  /// Remet une journée comme avant (enregistrement refusé ou sans réseau).
  void restoreDayLog(String date, Map<String, dynamic> data) {
    dayLogs[date] = data;
    notifyListeners();
  }

  /// Le client signale son état (fièvre, fatigue…). Le coach est prévenu si le client a un coach.
  Wellbeing? wellbeing(DateTime date) => Wellbeing.fromJson(dayLog(isoDate(date))['wellbeing']);

  Future<bool> reportWellbeing(DateTime date, Wellbeing w, {required bool urgent}) async {
    await updateDayLog(date, {'wellbeing': w.toJson()});
    if (api.token == null) return false;
    return api.reportWellbeing(isoDate(date), {
      'symptoms': [for (final s in w.symptoms) s.name],
      'intensity': w.intensity.name,
      'note': w.note,
      'summary': w.summary,
      'urgent': urgent,
    });
  }

  /// Occasion notée pour ce jour (mariage, Aïd, invités…), ou null.
  Occasion? occasionOn(DateTime date) => Occasion.parse(dayLog(isoDate(date))['occasion']);

  /// Profil avec la dernière pesée : les calories (objectif, maintien, déficit, prise) suivent le poids.
  Profile get profileWithLatestWeight {
    final p = profile!;
    final w = weightPoints.isEmpty ? null : weightPoints.last.kg;
    if (w == null || w == p.weightKg || w < 30 || w > 300) return p;
    return Profile.fromJson(p.toJson())..weightKg = w;
  }

  Targets targets(DateTime date) => occasionDayTargets(
        computeTargets(profileWithLatestWeight, day: dayContext(date), overrides: overrides, date: date),
        profile!,
        today: occasionOn(date),
        yesterday: occasionOn(date.subtract(const Duration(days: 1))),
      );

  DayPlan dayPlan(DateTime date) {
    final ctx = dayContext(date);
    final forced = ctx.fasting ? null : forcedMealStructure(overrides, profile!, legacyAi: aiWroteTargets);
    return buildDayPlan(
      profile: profile!,
      targets: occasionPlanTargets(targets(date), occasionOn(date), profile!),
      day: ctx,
      dishes: allDishes,
      dayIndex: date.difference(DateTime(2024)).inDays,
      forcedStructure: forced?.$1,
      forcedReason: forced?.$2,
      pinned: pinned,
      additions: aiAdditions,
    );
  }

  /// Programme suivi : celui envoyé par le coach, sinon celui généré selon le profil.
  Program get activeProgram => program ?? generateProgram(profile!, split: effectiveSplit(split, profile!));

  /// Séance prévue ce jour-là dans la rotation : celle qui suit la dernière séance faite
  /// (même si le client avait changé de séance ce jour-là), sinon selon le nombre de séances faites.
  int plannedWorkoutIndex(DateTime date) {
    final workouts = activeProgram.workouts;
    if (workouts.isEmpty) return 0;
    final before = sessions.where((s) => (s['date'] as String).compareTo(isoDate(date)) < 0).toList();
    if (before.isNotEmpty) {
      final last = before.reduce((a, b) => (b['date'] as String).compareTo(a['date'] as String) >= 0 ? b : a);
      final i = _workoutIndexByName(workouts, (last['data'] as Map?)?['workout']);
      if (i != null) return (i + 1) % workouts.length;
    }
    return before.length % workouts.length;
  }

  static int? _workoutIndexByName(List<Workout> workouts, Object? name) {
    if (name is! String) return null;
    // Séance adaptée au jeûne ou au sommeil : « Jambes (adaptée jeûne) », « Jambes (allégée sommeil) ».
    var base = name;
    for (final suffix in [sleepWorkoutSuffix, ' (adaptée jeûne)']) {
      if (base.endsWith(suffix)) base = base.substring(0, base.length - suffix.length);
    }
    final i = workouts.indexWhere((w) => w.name == base);
    return i < 0 ? null : i;
  }

  /// Séance choisie par le client à la place de celle prévue ce jour-là (null : celle prévue).
  int? chosenWorkoutIndex(DateTime date) => _workoutIndexByName(activeProgram.workouts, dayLog(isoDate(date))['workout']);

  /// Change la séance du jour (par exemple Poussée au lieu de Jambes). [name] null ou celle prévue : retour à la séance prévue.
  /// Les remplacements d'exercices faits pour ce jour-là repartent de zéro.
  Future<void> chooseWorkout(DateTime date, String? name) async {
    final workouts = activeProgram.workouts;
    final i = _workoutIndexByName(workouts, name);
    final keep = i != null && i != plannedWorkoutIndex(date);
    if ((keep ? workouts[i].name : null) == dayLog(isoDate(date))['workout']) return;
    await updateDayLog(date, {'workout': keep ? workouts[i].name : null, 'swaps': <String, String>{}});
  }

  Workout? workoutFor(DateTime date) {
    final ctx = dayContext(date);
    if (!ctx.training) return null;
    final prog = activeProgram;
    if (prog.workouts.isEmpty) return null;
    final w = applySwaps(prog.workouts[chosenWorkoutIndex(date) ?? plannedWorkoutIndex(date)], {...swaps, ...daySwaps(date)});
    final lighten = ctx.fasting && (coachRules['fastingLight'] ?? true) == true;
    final adapted = lighten ? adaptWorkoutForDay(w, ctx) : w;
    final r = appliedRecovery(date);
    return r == null ? adapted : adaptWorkoutForRecovery(adapted, r);
  }

  /// Nuit qui se termine ce jour-là (saisie ou importée de Health Connect).
  SleepNight? sleepNight(DateTime date) => SleepNight.fromLog(dayLog(isoDate(date)));

  /// Récupération du jour : la nuit, la dette des 3 nuits d'avant et le « mal dormi » signalé.
  Recovery recovery(DateTime date) => assessRecovery(
        night: sleepNight(date),
        previous: [for (var i = 1; i <= 3; i++) sleepNight(date.subtract(Duration(days: i)))],
        targetHours: profile?.sleepHours ?? 8,
        reportedBadSleep: wellbeing(date)?.symptoms.contains(Symptom.malDormi) ?? false,
      );

  /// Le coach laisse l'app alléger la séance après une mauvaise nuit (oui par défaut).
  bool get sleepLightAllowed => (coachRules['sleepLight'] ?? true) == true;

  /// Le client a choisi de garder sa séance normale malgré la nuit.
  bool sleepAdjustOff(DateTime date) => dayLog(isoDate(date))['sleepAdjust'] == 'off';

  /// Récupération appliquée à la séance du jour, null si la séance reste normale.
  Recovery? appliedRecovery(DateTime date) {
    if (!sleepLightAllowed || sleepAdjustOff(date)) return null;
    final r = recovery(date);
    return r.adjusts ? r : null;
  }

  /// Le client note sa nuit (heures et ressenti). Une saisie manuelle des heures n'est plus écrasée par la synchro.
  Future<void> saveSleep(DateTime date, {double? hours, int? quality}) async {
    final log = dayLog(isoDate(date));
    final changedHours = hours != null && hours != (log['sleepHours'] as num?)?.toDouble();
    await updateDayLog(date, {
      if (hours != null) 'sleepHours': double.parse(hours.toStringAsFixed(1)),
      if (changedHours) 'sleepSource': 'manual',
      'sleepQuality': ?quality,
    });
  }

  List<Map<String, dynamic>> foodsOn(String date) => foodEntries.where((f) => f['date'] == date).toList();

  Macros eatenOn(String date) => foodsOn(date).fold(Macros.zero, (m, f) {
        final d = f['data'] as Map<String, dynamic>;
        num v(String k) => (d[k] as num?) ?? 0;
        return m + Macros(v('kcal').toDouble(), v('protein').toDouble(), v('carbs').toDouble(), v('fat').toDouble(), 0, v('sodiumMg').toDouble());
      });

  Future<void> logFood(DateTime date, {required String name, required Macros macros, String? slot, String? dishId, double? grams, Map<String, dynamic>? scan, Map<String, dynamic>? photo}) async {
    final id = '${isoDate(date)}_${DateTime.now().microsecondsSinceEpoch}';
    final data = {
      'name': name, 'slot': slot, 'dishId': dishId, 'grams': grams,
      'kcal': macros.kcal.round(), 'protein': macros.protein.round(), 'carbs': macros.carbs.round(),
      'fat': macros.fat.round(), 'sodiumMg': macros.sodiumMg.round(),
      // Produit scanné (Limpide) : code-barres, note, verdict, alerte.
      'scan': ?scan,
      // Estimé d'après une photo (Claude) : unité (g ou ml) et fiabilité.
      'photo': ?photo,
    };
    foodEntries.add({'id': id, 'date': isoDate(date), 'data': data});
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'put', kind: 'food', id: id, date: isoDate(date), data: data));
  }

  /// Paniers vérifiés (30 derniers jours).
  List<Map<String, dynamic>> baskets = [];

  /// « Mes analyses » : valeurs validées (analyses de sang, DEXA, InBody, plis cutanés), par date.
  List<Map<String, dynamic>> healthDocs = [];

  /// Garde un document validé, puis applique au profil et aux mesures ce que le client a accepté.
  Future<void> saveHealthDoc(Map<String, dynamic> doc, {Profile? profile, Map<String, dynamic> measurement = const {}}) async {
    final date = doc['date'] as String;
    final id = '$date-${doc['kind']}-${DateTime.now().millisecondsSinceEpoch}';
    healthDocs.add({'id': id, 'date': date, 'data': doc});
    healthDocs.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    notifyListeners();
    await api.saveRecord(uid, 'healthdoc', id, date, doc);
    if (measurement.isNotEmpty) await saveMeasurement(DateTime.parse(date), measurement);
    if (profile != null) await saveProfile(profile);
  }

  /// Supprime une photo de progression : l'image (R2 ou D1) et sa fiche sont effacées sur le serveur,
  /// puis retirées du téléphone. En cas d'erreur réseau, la photo reste affichée.
  Future<void> deletePhoto(String id) async {
    await api.deleteRecord(uid, 'photo', id);
    photos.removeWhere((p) => p['id'] == id);
    notifyListeners();
  }

  Future<void> deleteHealthDoc(String id) async {
    healthDocs.removeWhere((d) => d['id'] == id);
    notifyListeners();
    await api.deleteRecord(uid, 'healthdoc', id);
  }

  Future<Map<String, dynamic>> checkBasket(List<String> codes) async {
    final r = await api.scanBasket(uid, codes);
    final now = DateTime.now();
    final id = '${isoDate(now)}_${now.microsecondsSinceEpoch}';
    final data = {
      'createdAt': now.toIso8601String(),
      'summary': r['summary'],
      'products': [
        for (final p in (r['products'] as List).cast<Map<String, dynamic>>())
          {
            'code': p['product']?['code'], 'name': p['product']?['name'], 'score': p['product']?['score'],
            'rating': p['product']?['rating'], 'found': p['product']?['found'] != false, 'alert': p['alert']?['level'],
          },
      ],
    };
    baskets.add({'id': id, 'date': isoDate(now), 'data': data});
    notifyListeners();
    await api.saveRecord(uid, 'basket', id, isoDate(now), data);
    return r;
  }

  Future<void> deleteFood(String id) async {
    foodEntries.removeWhere((f) => f['id'] == id);
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'del', kind: 'food', id: id));
  }

  // ----- Progression -----

  List<WeightPoint> get weightPoints => [
        for (final m in measurements)
          if ((m['data'] as Map)['weight'] is num) WeightPoint(DateTime.parse(m['date'] as String), ((m['data'] as Map)['weight'] as num).toDouble()),
      ];

  double? get currentWeight => weightPoints.isEmpty ? profile?.weightKg : weightPoints.last.kg;

  Future<void> saveMeasurement(DateTime date, Map<String, dynamic> data) async {
    final key = isoDate(date);
    final i = measurements.indexWhere((m) => m['date'] == key);
    final merged = {...(i >= 0 ? measurements[i]['data'] as Map<String, dynamic> : <String, dynamic>{}), ...data};
    // Une pesée saisie à la main n'est plus celle de la balance connectée : la synchro ne l'écrase pas.
    if (data.containsKey('weight') && !data.containsKey('weightSource')) merged.remove('weightSource');
    final p = profile!;
    if (merged['waist'] is num && merged['neck'] is num) {
      merged['bodyFatNavy'] = navyBodyFat(
        sex: p.sex, heightCm: p.heightCm, waistCm: (merged['waist'] as num).toDouble(),
        neckCm: (merged['neck'] as num).toDouble(), hipCm: (merged['hips'] as num?)?.toDouble(),
      );
    }
    final rec = {'id': key, 'date': key, 'data': merged};
    if (i >= 0) {
      measurements[i] = rec;
    } else {
      measurements.add(rec);
      measurements.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    }
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'put', kind: 'measurement', id: key, date: key, data: merged));
  }

  Future<void> saveCheckin(DateTime date, Map<String, dynamic> data) async {
    final key = isoDate(date);
    checkins.removeWhere((c) => c['id'] == key);
    checkins.add({'id': key, 'date': key, 'data': data});
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'put', kind: 'checkin', id: key, date: key, data: data));
  }

  static const swapRecordId = 'exercices';

  /// Garde (ou retire, si [replacement] est null) le remplacement d'un exercice du programme pour les prochaines séances.
  Future<void> setSwap(String original, String? replacement) async {
    if (replacement == null || replacement == original) {
      swaps.remove(original);
    } else {
      swaps[original] = replacement;
    }
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'put', kind: 'swap', id: swapRecordId, date: isoDate(DateTime.now()), data: {'swaps': {...swaps}}));
  }

  /// Remplacements valables seulement ce jour-là (appareil occupé, séance à la maison…).
  Map<String, String> daySwaps(DateTime date) => {
        for (final e in ((dayLog(isoDate(date))['swaps'] as Map?) ?? const {}).entries)
          if (e.key is String && e.value is String) e.key as String: e.value as String,
      };

  /// Remplace un exercice de la séance du jour : pour ce jour seulement, ou aussi pour les prochaines séances ([keep]).
  /// Comme pendant la séance, désactiver [keep] retire aussi le remplacement gardé.
  Future<void> swapForDay(DateTime date, String original, String replacement, {required bool keep}) async {
    final day = daySwaps(date)..remove(original);
    if (!keep && replacement != original) day[original] = replacement;
    await updateDayLog(date, {'swaps': day});
    final kept = keep && replacement != original ? replacement : null;
    if (swaps[original] != kept) await setSwap(original, kept);
  }

  /// Séance de posture finie : notée dans le journal du jour (clé `posture`), à part des séances du programme
  /// (la séance du jour n'est pas cochée). Sans réseau, la journée est gardée et renvoyée au retour du réseau.
  Future<void> savePosture(DateTime date, String program, {required int minutes, required int sets}) async {
    final list = [...(dayLog(isoDate(date))['posture'] as List? ?? const [])];
    list.add({'program': program, 'min': minutes, 'sets': sets});
    Sounds.play(Sfx.celebrate);
    await updateDayLog(date, {'posture': list});
  }

  /// Séances finies sans réseau : gardées sur le téléphone puis envoyées au retour du réseau.
  static const kPendingSessions = 'coach212_pending_sessions';

  /// Enregistre la séance. Renvoie false si le réseau manque : la séance est gardée sur le
  /// téléphone et repartira toute seule au prochain chargement (rien n'est perdu).
  Future<bool> saveSession(DateTime date, Map<String, dynamic> data) async {
    final id = '${isoDate(date)}_${DateTime.now().millisecondsSinceEpoch}';
    sessions.add({'id': id, 'date': isoDate(date), 'data': data});
    Sounds.play(Sfx.celebrate); // séance terminée
    _persist();
    try {
      await api.saveRecord(uid, 'session', id, isoDate(date), data).timeout(offlineWriteTimeout);
      await updateDayLog(date, {'workoutDone': true});
      return true;
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(kPendingSessions) ?? [];
      list.add(jsonEncode({'uid': uid, 'id': id, 'date': isoDate(date), 'data': data}));
      await prefs.setStringList(kPendingSessions, list);
      final key = isoDate(date);
      dayLogs[key] = {...dayLog(key), 'workoutDone': true};
      await _queue(PendingWrite(uid: uid, op: 'put', kind: 'daylog', id: key, date: key, data: dayLogs[key]));
      return false;
    }
  }

  /// Envoie les séances gardées sur le téléphone (finies sans réseau).
  Future<int> flushPendingSessions() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(kPendingSessions) ?? [];
    if (list.isEmpty) return 0;
    final keep = <String>[];
    var sent = 0;
    for (final raw in list) {
      final r = jsonDecode(raw) as Map<String, dynamic>;
      if (r['uid'] != uid) {
        keep.add(raw);
        continue;
      }
      try {
        await api.saveRecord(uid, 'session', r['id'] as String, r['date'] as String, (r['data'] as Map).cast<String, dynamic>()).timeout(offlineWriteTimeout);
        if (!sessions.any((x) => x['id'] == r['id'])) sessions.add({'id': r['id'], 'date': r['date'], 'data': r['data']});
        sent++;
        if (dayLog(r['date'] as String)['workoutDone'] != true) await updateDayLog(DateTime.parse(r['date'] as String), {'workoutDone': true});
      } catch (_) {
        keep.add(raw);
      }
    }
    await prefs.setStringList(kPendingSessions, keep);
    await _countPending();
    if (sent > 0) {
      _persist();
      notifyListeners();
    }
    return sent;
  }

  /// « Recommencer à zéro » : repas notés et cochés, séances, charges, poids et mensurations effacés
  /// sur le serveur (voir api/src/sport_reset.ts), puis sur ce téléphone (séance en cours, séances en attente).
  Future<void> resetSportData() async {
    await api.resetSportData();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kSessionDraftPref);
    final pending = prefs.getStringList(kPendingSessions) ?? [];
    await prefs.setStringList(kPendingSessions, [
      for (final raw in pending)
        if ((jsonDecode(raw) as Map)['uid'] != uid) raw,
    ]);
    // Saisies hors ligne effacées elles aussi (repas, séances, poids) ; l'eau, les pas et le reste restent.
    await OfflineStore.drop(uid, (w) => const {'food', 'session', 'measurement'}.contains(w.kind));
    await load();
  }

  /// « Recommencer à zéro » complet : tout est effacé sur le serveur (profil, journal, séances, photos,
  /// programme, plans, Coach IA ; voir api/src/full_reset.ts), puis sur ce téléphone. Le profil
  /// redevient vide : l'app rouvre le questionnaire d'accueil.
  Future<void> resetAllData() async {
    await api.resetAllData();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kSessionDraftPref);
    await prefs.remove(kPostureDraftPref);
    final pending = prefs.getStringList(kPendingSessions) ?? [];
    await prefs.setStringList(kPendingSessions, [
      for (final raw in pending)
        if ((jsonDecode(raw) as Map)['uid'] != uid) raw,
    ]);
    await OfflineStore.drop(uid, (_) => true);
    await OfflineStore.clearSnapshot(uid);
    // Données gardées sur le téléphone : liste de courses, calme, rappels déjà vus ou repoussés.
    for (final k in prefs.getKeys().toList()) {
      final local = k == 'coach212_mind' ||
          k == 'coach212_week_bravo' ||
          k == 'coach212_budget_repas_plus_tard' ||
          k == 'coach212_badges_seen_$uid' ||
          k.startsWith('coach212_ramadan_later_') ||
          (k.startsWith('coach212_courses_') && k != 'coach212_courses_lieu');
      if (local) await prefs.remove(k);
    }
    await MindLog.instance.clearAll();
    profile = null;
    program = null;
    notifyListeners();
    await load();
  }

  /// Séance en cours gardée sur le téléphone (voir training_tab.dart).
  static const kSessionDraftPref = 'coach212_session_draft';
  /// Séance de posture en cours (à part : elle n'écrase pas la séance du programme laissée en cours).
  static const kPostureDraftPref = 'coach212_posture_draft';

  Future<void> saveProfile(Profile p) async {
    profile = p;
    notifyListeners();
    await _send(PendingWrite(uid: uid, op: 'profile', data: p.toJson()));
  }

  /// Meilleures performances par exercice (1RM estimé).
  Map<String, double> personalRecords() {
    final out = <String, double>{};
    for (final s in sessions) {
      for (final set in ((s['data'] as Map)['sets'] as List? ?? [])) {
        final w = (set['weight'] as num?)?.toDouble() ?? 0;
        final r = (set['reps'] as num?)?.toInt() ?? 0;
        if (w <= 0 || r <= 0) continue;
        final orm = estimated1RM(w, r);
        final id = set['exerciseId'] as String;
        if (orm > (out[id] ?? 0)) out[id] = orm;
      }
    }
    return out;
  }

  // ----- Défis lancés par le coach -----

  List<Challenge> challenges = [];

  /// Journée vue par un défi (`id` : défi libre coché ce jour-là).
  ChallengeDay challengeDay(String date, [String? id]) {
    final log = dayLog(date);
    final checked = log['challenges'];
    return ChallengeDay(
      steps: (log['steps'] as num?)?.toDouble() ?? 0,
      waterMl: (log['waterMl'] as num?)?.toDouble() ?? 0,
      sleepHours: (log['sleepHours'] as num?)?.toDouble(),
      workoutDone: log['workoutDone'] == true || sessions.any((s) => s['date'] == date),
      foodLogged: foodEntries.any((f) => f['date'] == date),
      checked: id != null && checked is Map && checked[id] == true,
    );
  }

  ChallengeProgress progressOf(Challenge c, {DateTime? now}) => challengeProgress(c, (d) => challengeDay(d, c.id), now ?? DateTime.now());

  List<ChallengeProgress> challengeProgressList({DateTime? now}) => [for (final c in challenges) progressOf(c, now: now)];
  int get challengesWon => challengeProgressList().where((p) => p.status == ChallengeStatus.won).length;

  /// Défi libre : le client coche (ou décoche) le jour.
  Future<void> setChallengeChecked(Challenge c, DateTime date, bool value) {
    if (value) Sounds.play(Sfx.check);
    final old = dayLog(isoDate(date))['challenges'];
    return updateDayLog(date, {'challenges': {...(old is Map ? old : const {}), c.id: value}});
  }

  /// Le coach enregistre la liste des défis du client.
  Future<void> saveChallenges(List<Challenge> list) async {
    challenges = list;
    notifyListeners();
    await api.savePlan(uid, 'challenges', {'items': [for (final c in list) c.toJson()]});
  }

  int get currentStreak => streak({
        for (final e in dayLogs.entries)
          if (e.value['waterMl'] != null || e.value['workoutDone'] == true || e.value['weight'] != null) e.key,
        ...foodEntries.map((f) => f['date'] as String),
      }, DateTime.now());
}

/// Session globale : utilisateur connecté, réglages et services du téléphone.
class AppSession extends ChangeNotifier {
  AppSession(this.api) {
    notifications.api = api;
    Notifications.instance = notifications;
  }
  final Api api;
  final health = HealthSync();
  final notifications = Notifications();
  final biometric = Biometric();
  final passkeys = Passkeys();
  AppUser? user;
  ClientData? client;
  bool starting = true;

  /// Réglages gardés sur l'appareil.
  ThemeMode themeMode = ThemeMode.system;
  bool biometricLock = false;
  bool autoHealthSync = false;
  /// Source des données d'activité : 'telephone' ou une marque de montre (voir healthSources).
  String healthSource = 'telephone';

  /// Dernier compte connecté sur cet appareil (écran « Bon retour »).
  RememberedUser? remembered;
  /// Un jeton est gardé dans le coffre du téléphone : connexion par empreinte possible.
  bool hasBioToken = false;

  bool get canBiometricLogin => remembered != null && biometricLock && hasBioToken && biometric.platformSupported;
  bool get canPasskeyLogin => passkeys.supported;

  /// Vrai tant que l'utilisateur n'a pas déverrouillé l'app avec empreinte / visage.
  bool locked = false;
  DateTime? _pausedAt;

  static const _kTheme = 'coach212_theme';
  static const _kLang = 'coach212_lang';
  static const _kBio = 'coach212_biometric_lock';
  static const _kHealth = 'coach212_health_auto';
  static const _kSource = 'coach212_health_source';
  static const _kRemembered = 'coach212_remembered';
  /// Dernière réponse de /me, pour ouvrir l'app sans réseau.
  static const _kMe = 'coach212_me_cache';

  /// L'app a démarré sans réseau, avec le compte gardé sur l'appareil.
  bool startedOffline = false;

  AppUser? _cachedMe(SharedPreferences prefs) {
    final raw = prefs.getString(_kMe);
    if (raw == null) return null;
    try {
      final u = AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      // Seulement le compte mémorisé sur cet appareil.
      return remembered == null || remembered!.id == u.id ? u : null;
    } catch (_) {
      return null;
    }
  }

  /// Le réseau revient après un démarrage hors ligne : on relit le compte (abonnement, coach…).
  void _clientChanged() {
    if (!startedOffline || client == null || client!.offline) return;
    startedOffline = false;
    api.me().then((u) async {
      user = u;
      await _remember();
      notifyListeners();
    }).catchError((_) {});
  }

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values.firstWhere((m) => m.name == prefs.getString(_kTheme), orElse: () => ThemeMode.system);
    // Langue : celle choisie sur cet appareil, sinon celle du téléphone (arabe ou anglais), sinon le français.
    appLang = AppLang.parse(prefs.getString(_kLang) ?? WidgetsBinding.instance.platformDispatcher.locale.languageCode);
    biometricLock = prefs.getBool(_kBio) ?? false;
    autoHealthSync = prefs.getBool(_kHealth) ?? false;
    healthSource = prefs.getString(_kSource) ?? 'telephone';
    await Sounds.load();
    final r = prefs.getString(_kRemembered);
    if (r != null) {
      try {
        remembered = RememberedUser.fromJson(jsonDecode(r) as Map<String, dynamic>);
      } catch (_) {}
    }
    hasBioToken = biometricLock && await biometric.readToken() != null;
    await api.loadToken();
    if (api.token != null) {
      locked = biometricLock && biometric.platformSupported;
      try {
        user = await api.me();
        await _remember();
        await _afterLogin();
      } catch (e) {
        // Pas de réseau : on ouvre l'app avec le compte gardé sur l'appareil (mode hors ligne).
        final cached = isNetworkError(e) ? _cachedMe(prefs) : null;
        if (cached != null) {
          user = cached;
          startedOffline = true;
          await _afterLogin();
        } else {
          await api.logout();
          locked = false;
        }
      }
    }
    starting = false;
    notifyListeners();
  }

  Future<void> _afterLogin() async {
    await _cancelReminders();
    client?.stopRetry();
    client = null;
    if (user != null && user!.hasClientSpace) {
      client = ClientData(api, user!.id)
        ..offlineCache = true
        ..autoRetry = watchEnabled;
      await client!.load();
      client!.addListener(_remindersChanged);
      client!.addListener(_clientChanged);
      client!.addListener(_widgetChanged);
      await applyWidgetWater();
    }
    startWatch();
    await scheduleReminders();
    notifyListeners();
    _syncLang();
    unawaited(updateHomeWidget());
  }

  // ----- Widget d'écran d'accueil (Android) -----
  // Mis à jour à l'ouverture, au retour dans l'app, quand elle passe en arrière-plan et à chaque
  // changement de la journée. Les verres notés depuis le widget sont enregistrés ici.
  Timer? _widgetTimer;

  bool get widgetActive => watchEnabled && HomeWidgetBridge.supported;

  void _widgetChanged() {
    if (!widgetActive) return;
    _widgetTimer?.cancel();
    _widgetTimer = Timer(const Duration(seconds: 1), updateHomeWidget);
  }

  Future<void> updateHomeWidget() async {
    if (!widgetActive) return;
    HomeWidgetBridge.instance.onPendingWater = applyWidgetWater;
    final c = client;
    if (c == null || c.profile == null) return HomeWidgetBridge.instance.signOut();
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final key = isoDate(today);
      final log = c.dayLog(key);
      final workout = c.workoutFor(today);
      final plan = c.dayPlan(today);
      await HomeWidgetBridge.instance.update(buildWidgetSnapshot(
        date: key,
        workoutName: workout == null ? null : tr(workout.name),
        workoutTime: workout == null ? null : suggestedTrainingTime(c.profile!, c.dayContext(today), date: today),
        workoutDone: log['workoutDone'] == true,
        waterMl: c.waterDrunk(today),
        waterTargetMl: c.targets(today).waterMl,
        meals: [for (final m in dayMealsSummary([for (final m in plan.meals) (m.slot, m.targetKcal)], log['plates'])) WidgetMeal(m.$1, m.$2)],
        eaten: ((log['mealsEaten'] as List?) ?? const []).whereType<int>().toList(),
      ));
    } catch (e) {
      debugPrint(tr('Widget non mis à jour : $e'));
    }
  }

  bool _applyingWater = false;

  /// Enregistre les verres d'eau notés avec le bouton « +1 verre » du widget.
  /// Un verre qui n'a pas pu être envoyé (pas de réseau) reste sur le téléphone pour la prochaine fois.
  Future<void> applyWidgetWater() async {
    final c = client;
    if (!widgetActive || c == null || c.profile == null || _applyingWater) return;
    _applyingWater = true;
    try {
      final pending = await HomeWidgetBridge.instance.peekPendingWater();
      final saved = <String, int>{};
      for (final e in pending.entries) {
        final d = DateTime.tryParse(e.key);
        if (d == null || e.value <= 0) continue;
        final before = Map<String, dynamic>.of(c.dayLog(e.key));
        try {
          await c.updateDayLog(d, {
            'waterMl': (c.waterDrunk(d) + e.value).clamp(0, 10000),
            'waterAt': DateTime.now().toUtc().toIso8601String(),
          });
          saved[e.key] = e.value;
        } catch (_) {
          // Pas enregistré : on remet la journée comme avant, le verre attend sur le téléphone.
          c.restoreDayLog(e.key, before);
        }
      }
      if (saved.isNotEmpty) await HomeWidgetBridge.instance.ackPendingWater(saved);
    } finally {
      _applyingWater = false;
    }
  }

  /// Le serveur connaît la langue pour que le Coach IA et l'analyse des photos répondent dans cette langue.
  void _syncLang() {
    if (user == null) return;
    api.setLang(appLang.name).catchError((_) {});
  }

  // ----- Rappels du client (eau, séance, pesée, coucher) -----
  // Reprogrammés tout seuls à l'ouverture, au retour dans l'app et à chaque changement
  // (profil, mode du jour, eau bue, rappels coupés), 7 jours d'avance.
  Timer? _remindersTimer;
  String? _remindersKey;

  void _remindersChanged() {
    if (!remindersActive) return;
    _remindersTimer?.cancel();
    _remindersTimer = Timer(const Duration(seconds: 2), scheduleReminders);
  }

  /// Rappels programmés sur ce téléphone (app Android, hors tests).
  bool get remindersActive => watchEnabled && notifications.supported;

  Future<int> scheduleReminders({bool force = false}) async {
    final c = client;
    if (!remindersActive || c == null || c.profile == null) return 0;
    try {
      final list = c.upcomingReminders();
      final key = list.map((t) => '${t.at.toIso8601String()}|${t.reminder.kind}|${t.reminder.title}|${t.reminder.body}').join(';');
      if (!force && key == _remindersKey) return list.length;
      final n = await notifications.scheduleAll(list);
      _remindersKey = key;
      return n;
    } catch (e) {
      debugPrint(tr('Rappels non programmés : $e'));
      return 0;
    }
  }

  Future<void> _cancelReminders({bool signOut = false}) async {
    _remindersTimer?.cancel();
    _remindersKey = null;
    client?.removeListener(_remindersChanged);
    client?.removeListener(_widgetChanged);
    _widgetTimer?.cancel();
    if (!remindersActive) return;
    try {
      await notifications.cancelReminders(signOut: signOut);
    } catch (_) {}
  }

  // ----- Veille : alertes santé (coach) et nouveaux messages -> notification -----
  Timer? _watchTimer;
  int? _lastUnread;
  /// Désactivée dans les tests (avec les rappels programmés).
  bool watchEnabled = true;
  static const _kSeenAlerts = 'coach212_seen_alerts';

  void startWatch() {
    _watchTimer?.cancel();
    _lastUnread = null;
    // Notifications locales : seulement dans l'app Android (le site affiche les badges).
    if (!watchEnabled || !notifications.supportedLocal || user == null || (!user!.isCoach && user!.coachId == null)) return; // Coach IA : pas de messagerie
    _watch();
    _watchTimer = Timer.periodic(const Duration(seconds: 30), (_) => _watch());
  }

  void stopWatch() {
    _watchTimer?.cancel();
    _watchTimer = null;
  }

  Future<void> _watch() async {
    final u = user;
    if (u == null) return;
    try {
      var alerted = false;
      if (u.isCoach) {
        final alerts = await api.coachAlerts();
        final prefs = await SharedPreferences.getInstance();
        final seen = prefs.getStringList(_kSeenAlerts) ?? [];
        for (final a in alerts) {
          final key = '${a['id']}@${a['updatedAt']}';
          if (seen.contains(key)) continue;
          seen.add(key);
          alerted = true;
          final first = (a['clientName'] as String? ?? tr('Un client')).split(' ').first;
          final note = (a['note'] as String? ?? '').trim();
          await notifications.showNow(
            '${a['urgent'] == true ? '🚨' : '🩺'} $first : ${a['summary'] ?? 'pas en forme'}',
            note.isNotEmpty ? tr('« $note »\nOuvre Coach212 pour adapter son programme ou lui écrire.') : tr('Ouvre Coach212 pour adapter son programme ou lui écrire.'),
          );
        }
        // Mot de passe oublié par un client (ou un coach, pour le propriétaire).
        try {
          for (final r in await api.passwordRequests()) {
            final key = 'mdp:${r['userId']}@${r['requestedAt']}';
            if (seen.contains(key)) continue;
            seen.add(key);
            alerted = true;
            final first = (r['name'] as String? ?? tr('Un client')).split(' ').first;
            await notifications.showNow(tr('🔑 $first a oublié son mot de passe'), tr('Ouvre Coach212 pour lui envoyer un code par WhatsApp.'));
          }
        } catch (_) {}
        await prefs.setStringList(_kSeenAlerts, seen.length > 200 ? seen.sublist(seen.length - 200) : seen);
      }
      final n = await api.unread();
      if (_lastUnread != null && n > _lastUnread! && !alerted) {
        await notifications.showNow(
          u.isCoach ? tr('💬 Nouveau message d\'un client') : tr('💬 ${u.coachName ?? 'Ton coach'} t\'a écrit'),
          tr('Ouvre Coach212 pour lire et répondre.'),
          kind: 'messages',
        );
      }
      _lastUnread = n;
    } catch (_) {}
  }

  /// [withPassword] : connexion tapée à la main (mot de passe ou code) : on proposera ensuite
  /// l'empreinte / le visage pour ne plus avoir à le taper.
  Future<void> signedIn(AppUser u, {bool withPassword = false}) async {
    // Autre compte que celui mémorisé : on oublie l'empreinte de l'ancien.
    if (remembered != null && remembered!.id != u.id) await _forgetBiometric();
    user = u;
    locked = false;
    try {
      user = await api.me();
    } catch (_) {}
    await _remember();
    if (withPassword) await _checkQuickLoginOffer();
    await _afterLogin();
  }

  // ----- Ne plus taper son mot de passe : empreinte (Android) ou passkey (navigateur) proposée une fois -----
  static const _kQuickOffered = 'coach212_quick_login_offered';
  /// À proposer après une connexion par mot de passe : 'biometric' (app Android), 'passkey' (navigateur) ou null.
  String? quickLoginOffer;

  Future<void> _checkQuickLoginOffer() async {
    final u = user;
    if (u == null) return;
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getStringList(_kQuickOffered) ?? const []).contains(u.id)) return;
    if (biometric.platformSupported) {
      if (!biometricLock && await biometric.available()) quickLoginOffer = 'biometric';
    } else if (passkeys.supported && u.passkeys == 0) {
      quickLoginOffer = 'passkey';
    }
  }

  /// La proposition a été vue (acceptée ou non) : on ne la refait pas pour ce compte sur cet appareil.
  Future<void> quickLoginOfferSeen() async {
    quickLoginOffer = null;
    final u = user;
    if (u == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kQuickOffered, {...?prefs.getStringList(_kQuickOffered), u.id}.toList());
  }

  // ----- Identifiants : nom, email, mot de passe -----
  Future<void> updateName(String name) async {
    final n = await api.updateName(name);
    user = user!.copyWith(name: n);
    await _remember();
    notifyListeners();
  }

  /// Renvoie vrai si le propriétaire de Coach212 garde ses droits grâce à ce changement.
  Future<bool> updateEmail(String email, String password) async {
    final r = await api.updateEmail(email, password);
    user = user!.copyWith(email: r.email);
    await _remember();
    notifyListeners();
    return r.ownerKept;
  }

  /// Nouveau mot de passe : cet appareil reste connecté (nouveau jeton, aussi pour l'empreinte), les autres sont déconnectés.
  Future<void> changePassword(String current, String next) async {
    await api.changePassword(current, next);
    if (biometricLock && api.token != null) {
      await biometric.saveToken(api.token!);
      hasBioToken = true;
    }
    notifyListeners();
  }

  Future<String> createRecoveryCode(String password) async {
    final code = await api.createRecoveryCode(password);
    user = user!.copyWith(hasRecoveryCode: true);
    notifyListeners();
    return code;
  }

  /// Mot de passe oublié : nouveau mot de passe avec le code reçu (ou le code de secours), puis connexion.
  Future<void> resetPassword({required String email, required String code, required String password}) async =>
      signedIn(await api.resetPassword(email: email, code: code, password: password), withPassword: true);

  /// Garde le compte (nom, photo, email) pour l'écran « Bon retour », et renouvelle le jeton.
  Future<void> _remember() async {
    final u = user;
    if (u == null) return;
    if (api.lastMe != null) await (await SharedPreferences.getInstance()).setString(_kMe, jsonEncode(api.lastMe));
    try {
      await api.refreshToken();
    } catch (_) {}
    remembered = RememberedUser(id: u.id, name: u.name, email: u.email, avatarUrl: u.avatarUrl, isCoach: u.isCoach);
    await (await SharedPreferences.getInstance()).setString(_kRemembered, jsonEncode(remembered!.toJson()));
    if (biometricLock && api.token != null) {
      await biometric.saveToken(api.token!);
      hasBioToken = true;
    }
  }

  /// Déconnexion « douce » : le compte reste mémorisé et l'empreinte reste proposée.
  Future<void> logout() async {
    // Téléphone partagé : la copie hors ligne et le compte gardé partent avec la déconnexion.
    final uid = user?.id;
    if (uid != null) await OfflineStore.clearSnapshot(uid);
    await (await SharedPreferences.getInstance()).remove(_kMe);
    client?.stopRetry();
    stopHealthAutoSync();
    stopWatch();
    await _cancelReminders(signOut: true);
    await api.logout();
    user = null;
    client = null;
    locked = false;
    quickLoginOffer = null;
    notifyListeners();
    unawaited(updateHomeWidget());
  }

  /// Suppression définitive du compte : effacé sur le serveur, puis oublié sur cet appareil.
  Future<void> deleteAccount(String password) async {
    await api.deleteAccount(password);
    await forgetAccount();
    await logout();
  }

  /// L'utilisateur ferme un avis (« Ton coach a fermé son compte »…).
  Future<void> dismissNotice(AppNotice n) async {
    final u = user;
    if (u == null) return;
    user = u.copyWith(notices: u.notices.where((x) => x.id != n.id).toList());
    notifyListeners();
    await api.dismissNotice(n.id);
  }

  /// « Changer de compte » : on oublie ce compte sur cet appareil.
  Future<void> forgetAccount() async {
    await _forgetBiometric();
    remembered = null;
    await (await SharedPreferences.getInstance()).remove(_kRemembered);
    notifyListeners();
  }

  Future<void> _forgetBiometric() async {
    await biometric.deleteToken();
    hasBioToken = false;
    biometricLock = false;
    await (await SharedPreferences.getInstance()).setBool(_kBio, false);
  }

  /// Connexion par empreinte / visage dans l'app Android, sans mot de passe.
  Future<void> loginWithBiometric() async {
    if (!await biometric.authenticate(tr('Connecte-toi à Coach212'))) throw Exception(tr('Vérification annulée.'));
    final t = await biometric.readToken();
    if (t == null) {
      hasBioToken = false;
      notifyListeners();
      throw Exception(tr('Empreinte non configurée : connecte-toi avec ton mot de passe.'));
    }
    await api.useToken(t);
    try {
      user = await api.me();
    } catch (_) {
      await api.logout();
      await biometric.deleteToken();
      hasBioToken = false;
      notifyListeners();
      throw Exception(tr('Ta session a expiré : connecte-toi une fois avec ton mot de passe.'));
    }
    locked = false;
    await _remember();
    await _afterLogin();
  }

  // ----- Réglages -----
  Future<void> setLang(AppLang l) async {
    if (l == appLang) return;
    appLang = l;
    notifyListeners();
    // Les textes sont traduits au moment de construire chaque écran : on reconstruit tout,
    // sans fermer les écrans ouverts.
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }
    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    await (await SharedPreferences.getInstance()).setString(_kLang, l.name);
    _syncLang();
    try {
      await scheduleReminders(); // textes des rappels dans la nouvelle langue
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_kTheme, m.name);
  }

  /// Active le verrouillage : on vérifie d'abord l'empreinte / le visage.
  Future<bool> setBiometricLock(bool on) async {
    if (on && !await biometric.authenticate(tr('Confirme avec ton empreinte ou ton visage'))) return false;
    biometricLock = on;
    if (on && api.token != null) {
      await biometric.saveToken(api.token!);
      hasBioToken = true;
    } else if (!on) {
      await biometric.deleteToken();
      hasBioToken = false;
    }
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_kBio, on);
    return true;
  }

  Future<void> setAutoHealthSync(bool on) async {
    autoHealthSync = on;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_kHealth, on);
  }

  Future<void> setHealthSource(String id) async {
    healthSource = id;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_kSource, id);
    // Le coach voit aussi d'où viennent les données.
    final c = client;
    if (c != null) {
      try {
        await c.updateDayLog(DateTime.now(), {'source': id});
      } catch (_) {}
    }
  }

  Future<bool> unlock() async {
    final ok = await biometric.authenticate(tr('Déverrouille Coach212'));
    if (ok) {
      locked = false;
      notifyListeners();
    }
    return ok;
  }

  /// Appelé quand l'app passe en arrière-plan / revient : on reverrouille après 3 min.
  void paused() {
    _pausedAt = DateTime.now();
    unawaited(updateHomeWidget());
  }

  void resumed() {
    final at = _pausedAt;
    _pausedAt = null;
    scheduleReminders(); // nouveau jour, ou rappels effacés par le téléphone
    // Retour dans l'app : on tente d'envoyer les saisies faites hors ligne.
    final c = client;
    if (c != null && (c.offline || c.pendingWrites > 0)) unawaited(c.sync());
    // Verres notés depuis le widget, puis widget remis à jour (nouveau jour).
    unawaited(applyWidgetWater().whenComplete(updateHomeWidget));
    if (user != null && biometricLock && biometric.platformSupported && at != null && DateTime.now().difference(at) > const Duration(minutes: 3)) {
      locked = true;
      notifyListeners();
    }
  }

  // ----- Photo de profil -----
  Future<void> setMyAvatar(Uint8List bytes) async {
    final url = await api.uploadAvatar(user!.id, bytes, 'visage.jpg');
    user = user!.copyWith(avatarUrl: url);
    notifyListeners();
  }

  Future<void> removeMyAvatar() async {
    await api.deleteAvatar(user!.id);
    user = user!.copyWith(clearAvatar: true);
    notifyListeners();
  }

  // ----- Marque du coach (nom, logo, couleur vus par ses clients) -----
  /// Couleur d'accent de l'app : celle du coach (ou du coach du client), sinon le rouge Coach212.
  int? get accentColor => user?.brand?.color;

  Future<void> saveBrand({required String name, int? color}) async {
    user = user!.copyWith(brand: await api.saveBrand(name: name, color: color));
    notifyListeners();
  }

  Future<void> setLogo(Uint8List bytes) async {
    final url = await api.uploadLogo(bytes, 'logo.png');
    final b = user!.brand;
    user = user!.copyWith(brand: CoachBrand(name: b?.name ?? user!.name, color: b?.color, logoUrl: url));
    notifyListeners();
  }

  Future<void> removeLogo() async {
    await api.deleteLogo();
    final b = user!.brand;
    user = user!.copyWith(brand: CoachBrand(name: b?.name ?? user!.name, color: b?.color));
    notifyListeners();
  }

  /// Recharge le compte (abonnement à jour après une action du propriétaire, par exemple).
  Future<void> reloadMe() async {
    user = await api.me();
    notifyListeners();
  }

  // ----- Passkeys (site web) -----
  Future<void> addPasskey(String device) async {
    await api.passkeyRegister(passkeys.create, device: device);
    user = user!.copyWith(passkeys: user!.passkeys + 1);
    notifyListeners();
  }

  /// Le client entre le code de son coach : son espace s'active.
  Future<void> activate(String code) async => signedIn(await api.activate(code.trim().toUpperCase()));

  /// Le client choisit le Coach IA, ou quitte son coach humain pour lui.
  Future<void> chooseAiCoach() async => signedIn(await api.chooseAiCoach());

  /// Après une demande envoyée, annulée, ou un changement de coach : on recharge le compte
  /// et l'espace client si le suivi a changé.
  Future<void> refreshCoach() async {
    final before = user;
    user = await api.me();
    if (before?.coachId != user!.coachId || before?.hasClientSpace != user!.hasClientSpace) {
      try {
        await api.refreshToken();
      } catch (_) {}
      client = null;
      await _afterLogin();
    }
    notifyListeners();
  }

  Future<void> loginWithPasskey() async => signedIn(await api.passkeyLogin(passkeys.get));

  // ----- Synchronisation Health Connect automatique (Samsung Health, montres…) -----
  Timer? _healthTimer;
  bool _syncing = false;
  final _healthPending = <String>{};
  /// Dernière lecture réussie des pas du jour dans Health Connect (affichée sous les pas et dans Mon compte).
  DateTime? lastHealthSync;
  /// true quand la dernière lecture des pas du jour a échoué (autorisation retirée, Health Connect absent…).
  bool healthFailed = false;
  DateTime? _lastFullHealthRead;
  static const _kHealthFull = 'coach212_health_full_sync';

  void startHealthAutoSync() {
    _healthTimer?.cancel();
    if (!health.supported || !autoHealthSync || client == null) return;
    syncHealthNow();
    // Toutes les minutes, seulement les pas du jour (1 appel) ; tout le reste toutes les 15 min :
    // relire cœur, sommeil et séances toutes les 30 s épuisait le quota de Health Connect.
    _healthTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final last = _lastFullHealthRead;
      syncHealthNow(stepsOnly: last != null && DateTime.now().difference(last) < const Duration(minutes: 15));
    });
  }

  void stopHealthAutoSync() {
    _healthTimer?.cancel();
    _healthTimer = null;
  }

  /// Lit dans Health Connect les pas, calories, sommeil, poids et séances du jour (et des jours
  /// manqués, 7 au plus, au premier passage de la journée) et les écrit si ça a changé.
  /// [stepsOnly] : seulement les pas du jour. Sans réseau, l'envoi échoue en silence et sera refait.
  Future<void> syncHealthNow({bool lastWeek = false, bool stepsOnly = false}) async {
    final c = client;
    if (c == null || _syncing) return;
    _syncing = true;
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      if (stepsOnly) {
        final steps = await health.readSteps(today);
        final km = await health.readDistanceKm(today);
        final kcal = await health.readKcal(today);
        _markHealthRead(now, steps != null);
        final d = HealthDay(
          steps: steps,
          distanceKm: km,
          activeKcal: kcal.active != null && kcal.active! > 0 ? kcal.active : null,
          totalKcal: kcal.total != null && kcal.total! > 0 ? kcal.total : null,
        );
        if (!d.isEmpty) await applyHealthDay(c, today, d);
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final lastFull = lastWeek ? null : DateTime.tryParse(prefs.getString(_kHealthFull) ?? '');
      var allOk = true;
      for (final day in healthDaysToSync(now, lastFull)) {
        final d = await health.readDay(day);
        if (day == today) _markHealthRead(now, d?.steps != null);
        if (d == null || d.partial) allOk = false;
        if (d == null) continue;
        try {
          await applyHealthDay(c, day, d);
        } catch (_) {
          allOk = false;
        }
      }
      _lastFullHealthRead = now;
      if (allOk) await prefs.setString(_kHealthFull, isoDate(now));
    } catch (_) {
    } finally {
      _syncing = false;
    }
  }

  void _markHealthRead(DateTime now, bool ok) {
    if (ok) lastHealthSync = now;
    if (ok || healthFailed != !ok) {
      healthFailed = !ok;
      notifyListeners();
    }
  }

  /// Écrit une journée lue dans Health Connect : journal du jour (sans écraser un sommeil saisi
  /// à la main) et poids de la balance dans la courbe (sans écraser une pesée saisie à la main).
  Future<void> applyHealthDay(ClientData c, DateTime day, HealthDay d) async {
    final key = isoDate(day);
    final current = c.dayLog(key);
    // Un envoi raté (pas de réseau) est refait en entier : le journal local est déjà à jour.
    final changes = healthDayChanges(_healthPending.contains(key) ? {'sleepSource': current['sleepSource']} : current, d.toJson());
    if (changes != null) {
      _healthPending.add(key);
      await c.updateDayLog(day, changes);
      _healthPending.remove(key);
    }
    final m = c.measurements.where((m) => m['date'] == key).firstOrNull;
    final w = healthWeightChange(m == null ? null : Map<String, dynamic>.from(m['data'] as Map), d.weightKg);
    if (w != null) await c.saveMeasurement(day, w);
  }
}

/// Compte mémorisé sur l'appareil pour l'écran de connexion rapide.
class RememberedUser {
  RememberedUser({required this.id, required this.name, required this.email, this.avatarUrl, this.isCoach = false});
  final String id;
  final String name;
  final String email;
  final String? avatarUrl;
  final bool isCoach;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// « k•••@gmail.com » : on n'affiche pas l'email en entier.
  String get maskedEmail {
    final at = email.indexOf('@');
    if (at <= 1) return email;
    return '${email[0]}•••${email.substring(at)}';
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'avatarUrl': avatarUrl, 'isCoach': isCoach};
  factory RememberedUser.fromJson(Map<String, dynamic> j) => RememberedUser(
        id: j['id'] as String,
        name: j['name'] as String,
        email: j['email'] as String,
        avatarUrl: j['avatarUrl'] as String?,
        isCoach: j['isCoach'] as bool? ?? false,
      );
}
