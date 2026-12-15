import 'dart:io' show Platform;

import 'package:health/health.dart';

import 'health_sync_types.dart';
export 'health_sync_types.dart';

/// Lecture des données de Health Connect, où Samsung Health envoie ses données.
class HealthSync {
  final _health = Health();
  bool _configured = false;

  static const _types = [
    HealthDataType.STEPS,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.TOTAL_CALORIES_BURNED,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.WEIGHT,
    HealthDataType.WORKOUT,
    HealthDataType.HEART_RATE,
    HealthDataType.RESTING_HEART_RATE,
  ];

  bool get supported => Platform.isAndroid;

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// Demande l'autorisation au client. Propose d'installer Health Connect s'il manque.
  Future<bool> connect() async {
    if (!supported) return false;
    await _configure();
    if (!await _health.isHealthConnectAvailable()) {
      await _health.installHealthConnect();
      return false;
    }
    return _health.requestAuthorization(_types, permissions: _types.map((_) => HealthDataAccess.READ).toList());
  }

  /// Pas entre deux instants (activité suivie sans podomètre lisible), null si indisponible.
  Future<int?> stepsBetween(DateTime start, DateTime end) async {
    if (!supported) return null;
    try {
      await _configure();
      return await _readSteps(start, end);
    } catch (_) {
      return null;
    }
  }

  /// Pas du jour seuls : un seul appel à Health Connect, pour la synchro fréquente.
  Future<int?> readSteps(DateTime day) async {
    if (!supported) return null;
    try {
      await _configure();
      if (!await _health.isHealthConnectAvailable()) return null;
      final start = DateTime(day.year, day.month, day.day);
      return await _readSteps(start, start.add(const Duration(days: 1)));
    } catch (_) {
      return null;
    }
  }

  /// Kilomètres marchés ou courus dans la journée (distance de Health Connect, comme Samsung Health),
  /// null si la distance n'a pas pu être lue (autorisation pas encore donnée, par exemple).
  Future<double?> readDistanceKm(DateTime day) async {
    final m = await _readDaySum(day, HealthDataType.DISTANCE_DELTA);
    return m == null ? null : m / 1000;
  }

  /// Calories d'activité et calories totales de la journée (kcal), comme dans Samsung Health.
  Future<({double? active, double? total})> readKcal(DateTime day) async => (
        active: await _readDaySum(day, HealthDataType.ACTIVE_ENERGY_BURNED),
        total: await _readDaySum(day, HealthDataType.TOTAL_CALORIES_BURNED),
      );

  Future<double?> _readDaySum(DateTime day, HealthDataType type) async {
    if (!supported) return null;
    try {
      await _configure();
      final start = DateTime(day.year, day.month, day.day);
      return await _readSum(type, start, start.add(const Duration(days: 1)));
    } catch (_) {
      return null;
    }
  }

  /// Somme d'un type d'activité (distance, calories), même logique que les pas : total de Health
  /// Connect (sans doublon montre + téléphone), sinon l'app qui en a enregistré le plus.
  Future<double?> _readSum(HealthDataType type, DateTime start, DateTime end) async {
    double? total;
    try {
      final days = await _health.getHealthIntervalDataFromTypes(
        startDate: start,
        endDate: end,
        types: [type],
        interval: end.difference(start).inSeconds,
      );
      total = days.fold<double>(0, (a, p) => a + ((p.value as NumericHealthValue?)?.numericValue.toDouble() ?? 0));
    } catch (_) {}
    if (total != null && total > 0) return total;
    try {
      final points = await _health.getHealthDataFromTypes(types: [type], startTime: start, endTime: end);
      final best = bestSourceTotal([
        for (final p in points)
          if (p.type == type && !p.dateFrom.isBefore(start))
            (p.sourceName.isEmpty ? p.sourceId : p.sourceName, (p.value as NumericHealthValue?)?.numericValue ?? 0),
      ]);
      if (best != null && best > 0) return best.toDouble();
      return total ?? best?.toDouble();
    } catch (_) {
      return total;
    }
  }

  /// Total de Health Connect (apps de la liste de priorité, sans doublon montre + téléphone).
  /// S'il donne 0 ou échoue, on additionne les relevés de pas de l'app qui en a le plus
  /// (Samsung Health hors liste de priorité, par exemple). null si rien n'a pu être lu.
  Future<int?> _readSteps(DateTime start, DateTime end) async {
    int? total;
    try {
      total = await _health.getTotalStepsInInterval(start, end);
    } catch (_) {}
    if (total != null && total > 0) return total;
    try {
      final points = await _health.getHealthDataFromTypes(types: const [HealthDataType.STEPS], startTime: start, endTime: end);
      final best = bestSourceSteps([
        for (final p in points)
          if (p.type == HealthDataType.STEPS && !p.dateFrom.isBefore(start))
            (p.sourceName.isEmpty ? p.sourceId : p.sourceName, (p.value as NumericHealthValue?)?.numericValue ?? 0),
      ]);
      if (best != null && best > 0) return best;
      return total ?? best;
    } catch (_) {
      return total;
    }
  }

  Future<HealthDay?> readDay(DateTime day) async {
    if (!supported) return null;
    await _configure();
    if (!await _health.isHealthConnectAvailable()) return null;
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    try {
      // Les pas d'abord et à part : un autre type refusé ou en panne ne les fait plus perdre.
      final steps = await _readSteps(start, end);
      var partial = steps == null;
      final points = <HealthDataPoint>[];
      final meters = await _readSum(HealthDataType.DISTANCE_DELTA, start, end);
      final distanceKm = meters == null ? null : meters / 1000;
      // Calories : totaux de Health Connect, sans compter deux fois montre et téléphone.
      final active = await _readSum(HealthDataType.ACTIVE_ENERGY_BURNED, start, end);
      final total = await _readSum(HealthDataType.TOTAL_CALORIES_BURNED, start, end);
      const summed = {HealthDataType.STEPS, HealthDataType.DISTANCE_DELTA, HealthDataType.ACTIVE_ENERGY_BURNED, HealthDataType.TOTAL_CALORIES_BURNED};
      for (final t in _types.where((t) => !summed.contains(t))) {
        try {
          points.addAll(await _health.getHealthDataFromTypes(
            types: [t],
            startTime: start.subtract(const Duration(hours: 6)), // le sommeil commence souvent la veille
            endTime: end,
          ));
        } catch (_) {
          partial = true;
        }
      }
      // Nuit du jour : sessions de sommeil qui se terminent entre minuit et 14 h.
      final nights = points
          .where((p) => p.type == HealthDataType.SLEEP_SESSION && p.dateTo.isAfter(start) && p.dateTo.isBefore(start.add(const Duration(hours: 14))))
          .toList()
        ..sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
      final sleepMin = nights.fold(0, (a, p) => a + p.dateTo.difference(p.dateFrom).inMinutes);
      int? stageMin(HealthDataType t) {
        final m = points
            .where((p) => p.type == t && nights.any((n) => !p.dateFrom.isBefore(n.dateFrom) && !p.dateFrom.isAfter(n.dateTo)))
            .fold(0, (a, p) => a + p.dateTo.difference(p.dateFrom).inMinutes);
        return m > 0 ? m : null;
      }
      final weights = points.where((p) => p.type == HealthDataType.WEIGHT && !p.dateFrom.isBefore(start)).toList()
        ..sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
      final workoutMin = points
          .where((p) => p.type == HealthDataType.WORKOUT && !p.dateFrom.isBefore(start))
          .fold(0, (a, p) => a + p.dateTo.difference(p.dateFrom).inMinutes);
      double num0(HealthDataPoint p) => (p.value as NumericHealthValue?)?.numericValue.toDouble() ?? 0;

      // Rythme cardiaque : repos (dernière mesure du jour) et maximum.
      final hr = points.where((p) => p.type == HealthDataType.HEART_RATE && !p.dateFrom.isBefore(start)).toList();
      final resting = points.where((p) => p.type == HealthDataType.RESTING_HEART_RATE && !p.dateFrom.isBefore(start)).toList();
      final maxHr = hr.isEmpty ? null : hr.map(num0).reduce((a, b) => a > b ? a : b).round();

      // Séances de la montre / de l'app sport, avec calories et cœur pendant l'effort.
      final workouts = <HealthWorkout>[];
      for (final p in points.where((p) => p.type == HealthDataType.WORKOUT && !p.dateFrom.isBefore(start))) {
        final v = p.value is WorkoutHealthValue ? p.value as WorkoutHealthValue : null;
        final during = hr.where((h) => !h.dateFrom.isBefore(p.dateFrom) && !h.dateFrom.isAfter(p.dateTo)).map(num0).toList();
        workouts.add(HealthWorkout(
          type: v?.workoutActivityType.name ?? 'OTHER',
          start: p.dateFrom,
          minutes: p.dateTo.difference(p.dateFrom).inMinutes,
          kcal: v?.totalEnergyBurned,
          avgHr: during.isEmpty ? null : (during.reduce((a, b) => a + b) / during.length).round(),
          maxHr: during.isEmpty ? null : during.reduce((a, b) => a > b ? a : b).round(),
          source: p.deviceModel ?? p.sourceName,
        ));
      }
      workouts.sort((a, b) => a.start.compareTo(b.start));
      final device = [...hr, ...points.where((p) => p.type == HealthDataType.WORKOUT)].map((p) => p.deviceModel).whereType<String>().firstOrNull;

      return HealthDay(
        steps: steps,
        distanceKm: distanceKm,
        activeKcal: active != null && active > 0 ? active : null,
        totalKcal: total != null && total > 0 ? total : null,
        sleepHours: sleepMin > 0 ? sleepMin / 60 : null,
        sleepStart: nights.isEmpty ? null : nights.first.dateFrom,
        sleepEnd: nights.isEmpty ? null : nights.last.dateTo,
        sleepDeepMin: stageMin(HealthDataType.SLEEP_DEEP),
        sleepRemMin: stageMin(HealthDataType.SLEEP_REM),
        sleepLightMin: stageMin(HealthDataType.SLEEP_LIGHT),
        sleepAwakeMin: stageMin(HealthDataType.SLEEP_AWAKE),
        weightKg: weights.isEmpty ? null : (weights.last.value as NumericHealthValue).numericValue.toDouble(),
        workoutMinutes: workoutMin > 0 ? workoutMin : null,
        restingHr: resting.isEmpty ? null : num0(resting.last).round(),
        maxHr: maxHr,
        workouts: workouts,
        device: device,
        partial: partial,
      );
    } catch (_) {
      return null;
    }
  }
}
