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
  HealthDay({this.steps, this.activeKcal, this.totalKcal, this.sleepHours, this.weightKg, this.workoutMinutes, this.restingHr, this.maxHr, this.workouts = const [], this.device});
  final int? steps;
  final double? activeKcal;
  final double? totalKcal;
  final double? sleepHours;
  final double? weightKg;
  final int? workoutMinutes;
  /// Fréquence cardiaque au repos (bpm) et maximum de la journée.
  final int? restingHr;
  final int? maxHr;
  final List<HealthWorkout> workouts;
  /// Modèle de l'appareil qui a mesuré (ex. « Galaxy Watch6 »), si l'app source l'indique.
  final String? device;

  Map<String, dynamic> toJson() => {
        if (steps != null) 'steps': steps,
        if (activeKcal != null) 'activeKcal': activeKcal!.round(),
        if (totalKcal != null) 'totalKcal': totalKcal!.round(),
        if (sleepHours != null) 'sleepHours': double.parse(sleepHours!.toStringAsFixed(1)),
        if (weightKg != null) 'syncedWeightKg': weightKg,
        if (workoutMinutes != null) 'workoutMinutes': workoutMinutes,
        if (restingHr != null) 'restingHr': restingHr,
        if (maxHr != null) 'maxHr': maxHr,
        if (workouts.isNotEmpty) 'watchWorkouts': [for (final w in workouts) w.toJson()],
        if (device != null) 'device': device,
      };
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
