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
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.TOTAL_CALORIES_BURNED,
    HealthDataType.SLEEP_SESSION,
    HealthDataType.WEIGHT,
    HealthDataType.WORKOUT,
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

  Future<HealthDay?> readDay(DateTime day) async {
    if (!supported) return null;
    await _configure();
    if (!await _health.isHealthConnectAvailable()) return null;
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    try {
      final steps = await _health.getTotalStepsInInterval(start, end);
      final points = await _health.getHealthDataFromTypes(
        types: _types.where((t) => t != HealthDataType.STEPS).toList(),
        startTime: start.subtract(const Duration(hours: 6)), // le sommeil commence souvent la veille
        endTime: end,
      );
      double sum(HealthDataType t) => points
          .where((p) => p.type == t && !p.dateFrom.isBefore(start))
          .fold(0.0, (a, p) => a + ((p.value as NumericHealthValue?)?.numericValue.toDouble() ?? 0));
      final sleepMin = points
          .where((p) => p.type == HealthDataType.SLEEP_SESSION && p.dateTo.isAfter(start) && p.dateTo.isBefore(start.add(const Duration(hours: 14))))
          .fold(0, (a, p) => a + p.dateTo.difference(p.dateFrom).inMinutes);
      final weights = points.where((p) => p.type == HealthDataType.WEIGHT && !p.dateFrom.isBefore(start)).toList();
      final workoutMin = points
          .where((p) => p.type == HealthDataType.WORKOUT && !p.dateFrom.isBefore(start))
          .fold(0, (a, p) => a + p.dateTo.difference(p.dateFrom).inMinutes);
      final active = sum(HealthDataType.ACTIVE_ENERGY_BURNED);
      final total = sum(HealthDataType.TOTAL_CALORIES_BURNED);
      return HealthDay(
        steps: steps,
        activeKcal: active > 0 ? active : null,
        totalKcal: total > 0 ? total : null,
        sleepHours: sleepMin > 0 ? sleepMin / 60 : null,
        weightKg: weights.isEmpty ? null : (weights.last.value as NumericHealthValue).numericValue.toDouble(),
        workoutMinutes: workoutMin > 0 ? workoutMin : null,
      );
    } catch (_) {
      return null;
    }
  }
}
