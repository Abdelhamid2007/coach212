import 'package:coach212/l10n/l10n.dart';

import 'training.dart';

// Sommeil et récupération : la nuit notée (ou importée de Health Connect) ajuste la séance du jour.
//
// Modèle de données, dans le journal du jour (dayLogs[date], nuit qui se termine ce jour-là) :
// - sleepHours (heures, 1 décimale), sleepSource ('manual' saisi par le client, 'health' importé de Health Connect) ;
// - sleepQuality (1 à 5, saisi par le client, jamais écrit par la synchro) ;
// - sleepStart / sleepEnd (ISO 8601, heure locale) et, si la montre les donne, sleepDeepMin, sleepRemMin,
//   sleepLightMin, sleepAwakeMin (minutes) ;
// - sleepAdjust : 'off' quand le client garde sa séance normale malgré la nuit.
// Conseils généraux : ils ne remplacent pas l'avis d'un médecin.

/// Une nuit lue dans le journal du jour.
class SleepNight {
  const SleepNight({this.hours, this.quality, this.source, this.start, this.end, this.deepMin, this.remMin, this.lightMin, this.awakeMin});

  final double? hours;
  /// Ressenti du client, 1 (très mauvaise nuit) à 5 (excellente).
  final int? quality;
  final String? source;
  final DateTime? start, end;
  final int? deepMin, remMin, lightMin, awakeMin;

  static SleepNight? fromLog(Map<String, dynamic>? log) {
    if (log == null) return null;
    double? d(String k) => (log[k] as num?)?.toDouble();
    int? i(String k) => (log[k] as num?)?.round();
    final q = i('sleepQuality');
    final n = SleepNight(
      hours: d('sleepHours'),
      quality: q?.clamp(1, 5),
      source: log['sleepSource'] as String?,
      start: DateTime.tryParse(log['sleepStart'] as String? ?? ''),
      end: DateTime.tryParse(log['sleepEnd'] as String? ?? ''),
      deepMin: i('sleepDeepMin'),
      remMin: i('sleepRemMin'),
      lightMin: i('sleepLightMin'),
      awakeMin: i('sleepAwakeMin'),
    );
    return n.isEmpty ? null : n;
  }

  bool get isEmpty => hours == null && quality == null;
  bool get fromHealth => source == 'health';
  bool get hasStages => deepMin != null && (lightMin != null || remMin != null);

  /// Qualité estimée d'après les phases de la montre (part de sommeil profond, temps éveillé), sinon null.
  int? get stageQuality {
    if (!hasStages) return null;
    final asleep = (deepMin ?? 0) + (remMin ?? 0) + (lightMin ?? 0);
    if (asleep <= 0) return null;
    final awake = awakeMin ?? 0;
    final deep = deepMin! / asleep, awakeShare = awake / (asleep + awake);
    var q = 3;
    if (deep >= 0.18) q++;
    if (deep < 0.10) q--;
    if (awakeShare <= 0.05) q++;
    if (awakeShare > 0.15) q--;
    if (awakeShare > 0.25) q--;
    return q.clamp(1, 5);
  }

  /// Qualité retenue : le ressenti du client d'abord, puis celle des phases.
  int? get effectiveQuality => quality ?? stageQuality;
}

/// Ressenti de la nuit : emoji et libellé (1 à 5).
const sleepQualityEmojis = ['😫', '😕', '😐', '🙂', '😴'];
const sleepQualityLabelsFr = ['Très mauvaise', 'Mauvaise', 'Moyenne', 'Bonne', 'Excellente'];
String sleepQualityLabel(int q) => tr(sleepQualityLabelsFr[q.clamp(1, 5) - 1]);
String sleepQualityEmoji(int q) => sleepQualityEmojis[q.clamp(1, 5) - 1];

enum RecoveryLevel {
  /// Rien à changer (ou rien de noté).
  normal,
  /// Nuit courte ou moyenne : charges un peu plus basses.
  light,
  /// Mauvaise nuit : séance de récupération (une série de moins, charges plus basses).
  recovery,
}

class Recovery {
  const Recovery(this.level, this.score, this.reasons, {this.known = true});
  final RecoveryLevel level;
  /// Forme de 0 à 100 (100 = nuit complète et reposante).
  final int score;
  final List<String> reasons;
  /// Faux quand rien n'est noté pour la nuit.
  final bool known;

  bool get adjusts => level != RecoveryLevel.normal;

  /// Charges proposées multipliées par ce facteur.
  double get loadFactor => switch (level) {
        RecoveryLevel.normal => 1.0,
        RecoveryLevel.light => 0.9,
        RecoveryLevel.recovery => 0.8,
      };

  String get title => switch (level) {
        RecoveryLevel.normal => tr('Bien récupéré'),
        RecoveryLevel.light => tr('Séance allégée : nuit un peu courte'),
        RecoveryLevel.recovery => tr('Séance de récupération : mauvaise nuit'),
      };

  /// Ce qui change dans la séance.
  String get changes => switch (level) {
        RecoveryLevel.normal => tr('Ta séance reste telle que prévue.'),
        RecoveryLevel.light => tr('Charges proposées -10 %, pas de séries lourdes (3-5 reps), 30 s de repos en plus. Garde 2 répétitions en réserve.'),
        RecoveryLevel.recovery => tr('Charges proposées -20 %, une série de moins par exercice, fractionné réduit de moitié, 30 s de repos en plus. Pas d\'échec musculaire.'),
      };
}

/// Évalue la récupération du jour d'après la nuit, les nuits d'avant (dette de sommeil) et le « mal dormi » signalé.
/// [previous] : les nuits précédentes, de la plus récente à la plus ancienne (3 suffisent).
Recovery assessRecovery({SleepNight? night, List<SleepNight?> previous = const [], required double targetHours, bool reportedBadSleep = false}) {
  final hours = night?.hours, quality = night?.effectiveQuality;
  if (hours == null && quality == null && !reportedBadSleep) return const Recovery(RecoveryLevel.normal, 100, [], known: false);
  var score = 100;
  final reasons = <String>[];
  if (hours != null) {
    final deficit = targetHours - hours;
    if (deficit > 0.25) {
      score -= (deficit * 20).round().clamp(0, 70);
      reasons.add(tr('${_h(hours)} h de sommeil pour ${_h(targetHours)} h visées'));
    }
  }
  if (quality != null) {
    score += const [-40, -25, -10, 0, 5][quality - 1];
    if (quality <= 3) {
      reasons.add(night?.quality == null
          ? tr('Sommeil agité d\'après ta montre')
          : tr('Nuit notée « ${sleepQualityLabel(quality).toLowerCase()} »'));
    }
  } else if (reportedBadSleep) {
    score -= 30;
    reasons.add(tr('Tu as signalé avoir mal dormi'));
  }
  final debt = previous.take(3).fold<double>(0, (s, n) => s + (n?.hours == null ? 0 : (targetHours - n!.hours!).clamp(0, 24)));
  if (debt >= 3) {
    score -= 10;
    reasons.add(tr('Dette de sommeil : ${_h(debt)} h manquées ces 3 dernières nuits'));
  }
  score = score.clamp(0, 100);
  final level = score >= 75 ? RecoveryLevel.normal : (score >= 45 ? RecoveryLevel.light : RecoveryLevel.recovery);
  return Recovery(level, score, reasons);
}

String _h(double h) => h.toStringAsFixed(h == h.roundToDouble() ? 0 : 1).replaceFirst('.', ',');

/// Suffixe du nom d'une séance allégée après une mauvaise nuit (« Jambes (allégée sommeil) »).
const sleepWorkoutSuffix = ' (allégée sommeil)';

/// Adapte la séance à la récupération. Les charges, elles, baissent dans la séance en direct ([Recovery.loadFactor]).
Workout adaptWorkoutForRecovery(Workout w, Recovery r) {
  if (!r.adjusts) return w;
  final hard = r.level == RecoveryLevel.recovery;
  final note = hard ? 'Mauvaise nuit : pas d\'échec, charges -20 %' : 'Nuit courte : 2 répétitions en réserve';
  return Workout('${w.name}$sleepWorkoutSuffix', [
    for (final e in w.exercises)
      ProgramExercise(
        e.exerciseId,
        !hard ? e.sets : (e.isInterval && e.sets > 3 ? (e.sets / 2).ceil() : (e.sets > 2 ? e.sets - 1 : e.sets)),
        e.reps == '3-5' ? (hard ? '8-10' : '6-8') : e.reps,
        e.restSec > 0 ? e.restSec + 30 : e.restSec,
        note: '$note${e.note.isEmpty ? '' : ' · ${e.note}'}',
        videoUrl: e.videoUrl,
        replaces: e.replaces,
      ),
  ]);
}

/// Charge proposée allégée, arrondie au demi-kilo (les charges à 0 restent à 0).
double lightenLoad(double kg, double factor) => factor >= 1 || kg <= 0 ? kg : (kg * factor / 0.5).round() * 0.5;
