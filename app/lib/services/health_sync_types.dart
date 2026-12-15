import 'dart:convert';

import 'package:coach212/l10n/l10n.dart';
/// Une séance enregistrée par la montre ou l'app sport du téléphone (via Health Connect).
class HealthWorkout {
  HealthWorkout({required this.type, required this.start, required this.minutes, this.kcal, this.avgHr, this.maxHr, this.source});
  final String type;
  final DateTime start;
  final int minutes;
  final int? kcal;
  final int? avgHr;
  final int? maxHr;
  final String? source;

  Map<String, dynamic> toJson() => {
        'type': type,
        'start': start.toIso8601String(),
        'minutes': minutes,
        if (kcal != null) 'kcal': kcal,
        if (avgHr != null) 'avgHr': avgHr,
        if (maxHr != null) 'maxHr': maxHr,
        if (source != null) 'source': source,
      };
}

class HealthDay {
  HealthDay({
    this.steps, this.distanceKm, this.activeKcal, this.totalKcal, this.sleepHours, this.sleepStart, this.sleepEnd,
    this.sleepDeepMin, this.sleepRemMin, this.sleepLightMin, this.sleepAwakeMin,
    this.weightKg, this.workoutMinutes, this.restingHr, this.maxHr, this.workouts = const [], this.device, this.partial = false,
  });
  final int? steps;
  /// Kilomètres parcourus dans la journée (marche et course), comme dans Samsung Health.
  final double? distanceKm;
  final double? activeKcal;
  final double? totalKcal;
  /// Nuit qui se termine ce jour-là : durée, coucher et réveil.
  final double? sleepHours;
  final DateTime? sleepStart;
  final DateTime? sleepEnd;
  /// Phases du sommeil en minutes, quand la montre les mesure.
  final int? sleepDeepMin;
  final int? sleepRemMin;
  final int? sleepLightMin;
  final int? sleepAwakeMin;
  final double? weightKg;
  final int? workoutMinutes;
  /// Fréquence cardiaque au repos (bpm) et maximum de la journée.
  final int? restingHr;
  final int? maxHr;
  final List<HealthWorkout> workouts;
  /// Modèle de l'appareil qui a mesuré (ex. « Galaxy Watch6 »), si l'app source l'indique.
  final String? device;
  /// Une partie des données n'a pas pu être lue (autorisation, quota) : la journée sera relue.
  final bool partial;

  bool get isEmpty => toJson().isEmpty;

  Map<String, dynamic> toJson() => {
        if (steps != null) 'steps': steps,
        if (distanceKm != null) 'distanceKm': double.parse(distanceKm!.toStringAsFixed(2)),
        if (activeKcal != null) 'activeKcal': activeKcal!.round(),
        if (totalKcal != null) 'totalKcal': totalKcal!.round(),
        if (sleepHours != null) ...{
          'sleepHours': double.parse(sleepHours!.toStringAsFixed(1)),
          'sleepSource': 'health',
          if (sleepStart != null) 'sleepStart': _localIso(sleepStart!),
          if (sleepEnd != null) 'sleepEnd': _localIso(sleepEnd!),
          if (sleepDeepMin != null) 'sleepDeepMin': sleepDeepMin,
          if (sleepRemMin != null) 'sleepRemMin': sleepRemMin,
          if (sleepLightMin != null) 'sleepLightMin': sleepLightMin,
          if (sleepAwakeMin != null) 'sleepAwakeMin': sleepAwakeMin,
        },
        if (weightKg != null) 'syncedWeightKg': double.parse(weightKg!.toStringAsFixed(1)),
        if (workoutMinutes != null) 'workoutMinutes': workoutMinutes,
        if (restingHr != null) 'restingHr': restingHr,
        if (maxHr != null) 'maxHr': maxHr,
        if (workouts.isNotEmpty) 'watchWorkouts': [for (final w in workouts) w.toJson()],
        if (device != null) 'device': device,
      };
}

String _localIso(DateTime d) => d.toLocal().toIso8601String().split('.').first;

/// Pas de la journée d'après les relevés bruts (source, pas) : total de l'app qui en compte le plus.
/// On n'additionne pas deux apps, qui comptent souvent les mêmes pas (téléphone et montre).
int? bestSourceSteps(Iterable<(String, num)> records) => bestSourceTotal(records)?.round();

/// Somme des relevés (source, valeur) de l'app qui en a le plus (pas, distance), null sans relevé.
num? bestSourceTotal(Iterable<(String, num)> records) {
  final bySource = <String, num>{};
  for (final (source, n) in records) {
    bySource[source] = (bySource[source] ?? 0) + n;
  }
  if (bySource.isEmpty) return null;
  return bySource.values.reduce((a, b) => a > b ? a : b);
}

/// Clés du sommeil écrites par la synchro (le client garde la main sur une saisie manuelle).
const sleepKeys = ['sleepHours', 'sleepSource', 'sleepStart', 'sleepEnd', 'sleepDeepMin', 'sleepRemMin', 'sleepLightMin', 'sleepAwakeMin'];

/// Ce qu'il faut écrire dans le journal du jour après une lecture de Health Connect,
/// ou null si rien n'a changé. Un sommeil saisi à la main (`sleepSource: 'manual'`) n'est pas écrasé.
Map<String, dynamic>? healthDayChanges(Map<String, dynamic> current, Map<String, dynamic> fresh) {
  final out = {...fresh};
  if (current['sleepSource'] == 'manual') {
    for (final k in sleepKeys) {
      out.remove(k);
    }
  }
  final changed = out.entries.where((e) => jsonEncode(current[e.key]) != jsonEncode(e.value));
  return changed.isEmpty ? null : out;
}

/// Poids de la balance à enregistrer dans les mensurations du jour, ou null.
/// Une pesée saisie à la main ce jour-là reste prioritaire ; une pesée déjà venue de Health Connect est mise à jour.
Map<String, dynamic>? healthWeightChange(Map<String, dynamic>? dayMeasurement, double? syncedKg) {
  if (syncedKg == null || syncedKg < 20 || syncedKg > 400) return null;
  final kg = double.parse(syncedKg.toStringAsFixed(1));
  final m = dayMeasurement ?? const <String, dynamic>{};
  final existing = m['weight'];
  if (existing is num && m['weightSource'] != 'health') return null;
  if (existing is num && (existing - kg).abs() < 0.05) return null;
  return {'weight': kg, 'weightSource': 'health'};
}

/// Jours à relire dans Health Connect : aujourd'hui, plus les jours manqués depuis la dernière
/// relecture complète (7 jours au plus), pour combler un téléphone resté sans l'app.
List<DateTime> healthDaysToSync(DateTime now, DateTime? lastFullSync, {int maxDays = 7}) {
  final today = DateTime(now.year, now.month, now.day);
  var back = 0;
  if (lastFullSync == null) {
    back = maxDays - 1;
  } else {
    final last = DateTime(lastFullSync.year, lastFullSync.month, lastFullSync.day);
    back = today.difference(last).inDays.clamp(0, maxDays - 1);
  }
  return [for (var i = back; i >= 0; i--) today.subtract(Duration(days: i))];
}

/// Sources possibles des données d'activité, avec la marche à suivre pour les relier à Health Connect.
class HealthSource {
  const HealthSource(this.id, this.labelFr, this.stepsFr, {this.works = true});
  final String id;
  final String labelFr;
  String get label => tr(labelFr);
  final List<String> stepsFr;
  List<String> get steps => stepsFr.map(tr).toList();
  /// false si la marque n'envoie pas (ou pas encore) ses données à Health Connect.
  final bool works;
}

const healthSources = [
  HealthSource('telephone', 'Téléphone seul (Samsung Health, Google Fit…)', [
    'Garde ton téléphone sur toi : il compte les pas sans GPS ni internet.',
    'Ouvre Samsung Health (ou ton app sport) > Paramètres > Health Connect, puis autorise le partage.',
    'Dans Coach212 : Mon compte > Samsung Health > active la synchro automatique.',
  ]),
  HealthSource('samsung', 'Samsung Galaxy Watch', [
    'La montre se synchronise avec Samsung Health sur ton téléphone (app Galaxy Wearable).',
    'Samsung Health > Paramètres > Health Connect : autorise tout (pas, calories, cœur, exercices, sommeil).',
    'Pendant le sport, lance l\'exercice sur la montre : la séance arrivera avec ses calories et son rythme cardiaque.',
  ]),
  HealthSource('fitbit', 'Google Pixel Watch / Fitbit', [
    'App Fitbit > Profil > Paramètres de l\'app > Health Connect : active le partage.',
    'Lance tes séances depuis la montre pour avoir calories et rythme cardiaque.',
  ]),
  HealthSource('xiaomi', 'Xiaomi / Redmi (Mi Fitness)', [
    'App Mi Fitness > Profil > cherche « Health Connect » dans les paramètres et active le partage.',
    'Si l\'option n\'existe pas dans ta version, mets l\'app à jour ou passe par le mode « Téléphone seul ».',
  ]),
  HealthSource('amazfit', 'Amazfit (Zepp)', [
    'App Zepp > Profil > Ajouter des comptes > Health Connect : active le partage.',
  ]),
  HealthSource('withings', 'Withings', [
    'App Withings > Paramètres > Applications partenaires > Health Connect : active le partage.',
  ]),
  HealthSource('polar', 'Polar', [
    'App Polar Flow > Paramètres > Applications connectées > Health Connect : active le partage.',
  ]),
  HealthSource('garmin', 'Garmin', [
    'Garmin Connect ne partage qu\'une partie de ses données avec Health Connect, selon la version de l\'app.',
    'Vérifie dans Garmin Connect > Paramètres > Applications connectées si « Health Connect » est proposé.',
    'Sinon, choisis « Téléphone seul » pour les pas, et saisis tes séances dans l\'onglet Séance.',
  ], works: false),
  HealthSource('huawei', 'Huawei / Honor', [
    'Huawei Santé n\'envoie pas ses données à Health Connect : Coach212 ne peut pas les lire.',
    'Choisis « Téléphone seul » pour les pas, et saisis tes séances dans l\'onglet Séance.',
  ], works: false),
  HealthSource('autre', 'Autre montre', [
    'Ouvre l\'app de ta montre et cherche « Health Connect » dans ses paramètres.',
    'Si l\'option existe, active le partage des pas, calories, cœur et exercices.',
  ]),
];

String workoutLabel(String type) => switch (type) {
      'RUNNING' || 'RUNNING_TREADMILL' => tr('Course'),
      'WALKING' => tr('Marche'),
      'HIKING' => tr('Randonnée'),
      'BIKING' || 'BIKING_STATIONARY' => tr('Vélo'),
      'STRENGTH_TRAINING' || 'WEIGHTLIFTING' || 'TRADITIONAL_STRENGTH_TRAINING' || 'FUNCTIONAL_STRENGTH_TRAINING' => tr('Musculation'),
      'SWIMMING' || 'SWIMMING_POOL' || 'SWIMMING_OPEN_WATER' => tr('Natation'),
      'HIGH_INTENSITY_INTERVAL_TRAINING' => 'HIIT',
      'YOGA' => tr('Yoga'),
      'PILATES' => tr('Pilates'),
      'ELLIPTICAL' => tr('Elliptique'),
      'ROWING' || 'ROWING_MACHINE' => tr('Rameur'),
      'SOCCER' => tr('Football'),
      'BASKETBALL' => tr('Basket'),
      'TENNIS' => tr('Tennis'),
      'BOXING' || 'MARTIAL_ARTS' => tr('Sports de combat'),
      'STAIR_CLIMBING' || 'STAIR_CLIMBING_MACHINE' => tr('Escaliers'),
      'DANCING' => tr('Danse'),
      _ => tr('Activité'),
    };
