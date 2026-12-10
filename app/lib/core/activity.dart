// Activité physique en cours (marche, course, vélo…) : catalogue, calories selon l'activité et enregistrement.
// Calculé sur le téléphone. Équivalents métaboliques (MET) du Compendium des activités physiques (2024) ;
// pour la marche, la course et la randonnée avec les pas mesurés, vitesse estimée depuis la cadence
// et la taille, puis formules de l'ACSM (VO2 = 3,5 + 0,1 × vitesse en marche, 3,5 + 0,2 × vitesse en course).

/// Façon de calculer les calories d'une activité.
enum ActivityModel {
  /// Marche : vitesse tirée des pas, formule de marche de l'ACSM.
  walk,
  /// Course : vitesse tirée des pas, formule de course de l'ACSM.
  run,
  /// Randonnée : marche avec une pente moyenne de 8 %.
  hike,
  /// Les pas ne disent rien de l'effort (vélo, natation…) : MET selon l'intensité choisie.
  met,
}

/// Intensité choisie pour une activité sans pas (vélo, natation…).
enum ActivityIntensity {
  light('Tranquille'),
  moderate('Modéré'),
  hard('À fond');

  const ActivityIntensity(this.labelFr);
  final String labelFr;
}

class ActivityKind {
  const ActivityKind({
    required this.id,
    required this.labelFr,
    required this.emoji,
    required this.color,
    required this.model,
    required this.mets,
    this.cadence = 0,
    this.countsSteps = false,
  });

  final String id;
  final String labelFr;
  final String emoji;
  /// Couleur pastel de la tuile (ARGB).
  final int color;
  final ActivityModel model;
  /// MET tranquille, modéré, à fond. Pour la marche et la course : allure habituelle sans pas mesurés.
  final List<double> mets;
  /// Pas par minute habituels (estimation quand le téléphone ne compte pas les pas).
  final int cadence;
  /// Les pas comptent pendant cette activité (affichés, ajoutés aux pas du jour).
  final bool countsSteps;

  bool get stepBased => model != ActivityModel.met;

  double met(ActivityIntensity i) => mets[i.index];
}

const activityKinds = <ActivityKind>[
  ActivityKind(id: 'marche', labelFr: 'Marche normale', emoji: '🚶', color: 0xFFFFE2C7, model: ActivityModel.walk, mets: [2.8, 3.5, 4.3], cadence: 100, countsSteps: true),
  ActivityKind(id: 'marche_rapide', labelFr: 'Marche rapide', emoji: '👟', color: 0xFFFFD3A8, model: ActivityModel.walk, mets: [4.3, 5.0, 6.3], cadence: 120, countsSteps: true),
  ActivityKind(id: 'course', labelFr: 'Course', emoji: '🏃', color: 0xFFFFC2C2, model: ActivityModel.run, mets: [8.0, 9.8, 11.5], cadence: 160, countsSteps: true),
  ActivityKind(id: 'velo', labelFr: 'Vélo', emoji: '🚴', color: 0xFFD6E8FF, model: ActivityModel.met, mets: [4.0, 6.8, 10.0]),
  ActivityKind(id: 'velo_appart', labelFr: 'Vélo d\'appartement', emoji: '🚲', color: 0xFFC9DEFF, model: ActivityModel.met, mets: [3.5, 6.8, 8.8]),
  ActivityKind(id: 'rando', labelFr: 'Randonnée', emoji: '🥾', color: 0xFFDDF2C4, model: ActivityModel.hike, mets: [5.3, 6.0, 7.8], cadence: 95, countsSteps: true),
  ActivityKind(id: 'escaliers', labelFr: 'Escaliers', emoji: '🪜', color: 0xFFF1E3C8, model: ActivityModel.met, mets: [4.0, 8.8, 9.5], countsSteps: true, cadence: 70),
  ActivityKind(id: 'natation', labelFr: 'Natation', emoji: '🏊', color: 0xFFC7F0F2, model: ActivityModel.met, mets: [5.8, 8.3, 10.0]),
  ActivityKind(id: 'corde', labelFr: 'Corde à sauter', emoji: '🪢', color: 0xFFE6DCFF, model: ActivityModel.met, mets: [8.8, 11.8, 12.3]),
  ActivityKind(id: 'foot', labelFr: 'Football', emoji: '⚽', color: 0xFFD4F5D0, model: ActivityModel.met, mets: [7.0, 8.0, 10.0], countsSteps: true, cadence: 90),
  ActivityKind(id: 'danse', labelFr: 'Danse', emoji: '💃', color: 0xFFFFD6EC, model: ActivityModel.met, mets: [4.5, 5.5, 7.8]),
  ActivityKind(id: 'elliptique', labelFr: 'Elliptique', emoji: '⛷️', color: 0xFFF1F1EC, model: ActivityModel.met, mets: [5.0, 6.8, 8.0]),
];

final _byId = {for (final k in activityKinds) k.id: k};
ActivityKind? activityById(String? id) => _byId[id];

/// Longueur d'un pas (m) selon la taille : ~41 % en marchant, ~65 % en courant.
double strideM(double heightCm, ActivityModel model) => heightCm / 100 * (model == ActivityModel.run ? 0.65 : 0.415);

/// Vitesse (km/h) tirée de la cadence (pas/min), 0 si l'activité ne se mesure pas en pas.
double speedKmh(ActivityKind k, double cadence, double heightCm) =>
    !k.stepBased || cadence <= 0 ? 0 : cadence * strideM(heightCm <= 0 ? 170 : heightCm, k.model) * 60 / 1000;

/// MET de l'activité. Marche, course, randonnée : d'après la cadence mesurée si elle est plausible,
/// sinon l'allure habituelle (intensité choisie). Autres activités : intensité choisie.
double activityMet(ActivityKind k, ActivityIntensity i, {double cadence = 0, double heightCm = 170}) {
  final fallback = k.met(i);
  if (!k.stepBased || cadence < 40) return fallback;
  final v = speedKmh(k, cadence, heightCm) * 1000 / 60; // m/min
  final double vo2;
  switch (k.model) {
    case ActivityModel.run:
      // Cadence trop basse pour courir : on garde l'allure habituelle de course.
      if (cadence < 120) return fallback;
      vo2 = 3.5 + 0.2 * v.clamp(80, 400);
    case ActivityModel.hike:
      vo2 = 3.5 + 0.1 * v.clamp(30, 120) + 1.8 * v.clamp(30, 120) * 0.08;
    default:
      vo2 = 3.5 + 0.1 * v.clamp(30, 140);
  }
  return vo2 / 3.5;
}

/// Calories brûlées en plus du repos (le métabolisme de base est compté à part dans la journée).
double activityKcal(double met, double weightKg, double minutes) =>
    met <= 1 || weightKg <= 0 || minutes <= 0 ? 0 : (met - 1) * weightKg * minutes / 60;

/// Pas estimés quand le téléphone ne les compte pas.
int estimatedSteps(ActivityKind k, double minutes) => k.countsSteps ? (k.cadence * minutes).round() : 0;

/// Une activité terminée, gardée dans le journal du jour (`activities`).
class ActivityRecord {
  ActivityRecord({
    required this.kind,
    required this.intensity,
    required this.start,
    required this.seconds,
    this.steps = 0,
    this.stepsMeasured = false,
    this.kcal = 0,
    this.met = 0,
  });

  final String kind;
  final ActivityIntensity intensity;
  final DateTime start;
  final int seconds;
  final int steps;
  /// Pas comptés par le téléphone (sinon estimés ou corrigés à la main).
  final bool stepsMeasured;
  final double kcal;
  final double met;

  double get minutes => seconds / 60;
  ActivityKind? get activity => activityById(kind);

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'intensity': intensity.name,
        'start': start.toUtc().toIso8601String(),
        'seconds': seconds,
        'steps': steps,
        'stepsMeasured': stepsMeasured,
        'kcal': double.parse(kcal.toStringAsFixed(1)),
        'met': double.parse(met.toStringAsFixed(2)),
      };

  static ActivityRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final start = DateTime.tryParse('${j['start']}');
    if (start == null) return null;
    return ActivityRecord(
      kind: '${j['kind']}',
      intensity: ActivityIntensity.values.where((i) => i.name == j['intensity']).firstOrNull ?? ActivityIntensity.moderate,
      start: start.toLocal(),
      seconds: (j['seconds'] as num?)?.toInt() ?? 0,
      steps: (j['steps'] as num?)?.toInt() ?? 0,
      stepsMeasured: j['stepsMeasured'] == true,
      kcal: (j['kcal'] as num?)?.toDouble() ?? 0,
      met: (j['met'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Calcule une activité terminée : cadence mesurée (si les pas l'ont été), MET puis calories.
ActivityRecord buildActivity({
  required ActivityKind kind,
  required ActivityIntensity intensity,
  required DateTime start,
  required int seconds,
  required double weightKg,
  required double heightCm,
  int? measuredSteps,
}) {
  final minutes = seconds / 60;
  final measured = measuredSteps != null && measuredSteps > 0 && kind.countsSteps;
  final steps = measured ? measuredSteps : estimatedSteps(kind, minutes);
  final cadence = measured && minutes >= 0.5 ? steps / minutes : 0.0;
  final met = activityMet(kind, intensity, cadence: cadence, heightCm: heightCm);
  return ActivityRecord(
    kind: kind.id,
    intensity: intensity,
    start: start,
    seconds: seconds,
    steps: steps,
    stepsMeasured: measured,
    kcal: activityKcal(met, weightKg, minutes),
    met: met,
  );
}

/// Activités enregistrées dans le journal du jour.
List<ActivityRecord> dayActivities(Map log) =>
    ((log['activities'] as List?) ?? const []).map(ActivityRecord.fromJson).whereType<ActivityRecord>().toList();

/// Calories des activités à ajouter à la journée : les pas de l'activité sont déjà comptés
/// dans les pas du jour, on n'ajoute que ce que l'activité brûle en plus de la simple marche.
double activitiesExtraKcal(Map log, double weightKg, double Function(num steps, double kg) stepsKcal) =>
    dayActivities(log).fold(0.0, (a, r) {
      final extra = r.kcal - (r.activity?.countsSteps == true ? stepsKcal(r.steps, weightKg) : 0);
      return a + (extra > 0 ? extra : 0);
    });
