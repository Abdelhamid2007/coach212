// Résumé de fin de séance : chiffres clés et mot du Coach IA (calculé sur le téléphone, sans appel au serveur).
import 'package:coach212/l10n/l10n.dart';

class SessionStats {
  const SessionStats({
    required this.duration,
    required this.setsDone,
    required this.setsPlanned,
    required this.exercisesDone,
    required this.exercisesPlanned,
    this.volumeKg = 0,
    this.effortSec = 0,
    this.records = const [],
    this.heartRateAvg,
    this.heartRateMax,
    this.kcal = 0,
  });

  final Duration duration;
  final int setsDone;
  final int setsPlanned;
  final int exercisesDone;
  final int exercisesPlanned;
  /// Charge totale soulevée (kg × répétitions des séries faites).
  final double volumeKg;
  /// Temps d'effort des exercices en temps (gainage, cardio, fractionné), en secondes.
  final int effortSec;
  /// Records battus : « Squat barre : 62,5 kg × 8 ».
  final List<String> records;
  /// Cardio moyen et maximum (capteur Bluetooth), null sans capteur.
  final int? heartRateAvg;
  final int? heartRateMax;
  /// Calories brûlées estimées (en plus du repos), ajoutées au « Dépensé » du jour.
  final int kcal;

  double get completion => setsPlanned == 0 ? 0 : setsDone / setsPlanned;
}

/// Mot du Coach IA selon la séance : records, séance complète ou partielle.
String coachNote(SessionStats s) {
  if (s.setsDone == 0) {
    return tr('Aucune série cochée aujourd\'hui. Ce n\'est pas grave : l\'important est de revenir à la prochaine séance.');
  }
  final n = s.records.length;
  if (n > 0) {
    return tr('Bravo, $n record${n > 1 ? 's' : ''} battu${n > 1 ? 's' : ''} ! Tu progresses : garde ces charges et vise une répétition de plus la prochaine fois.');
  }
  if (s.completion >= 0.9) {
    return tr('Séance complète, bravo ! Bois bien et prends des protéines dans l\'heure qui suit pour récupérer.');
  }
  if (s.completion >= 0.5) {
    return tr('Bonne séance : ${s.setsDone} séries sur ${s.setsPlanned}. La régularité compte plus que la perfection.');
  }
  return tr('Chaque séance compte. Aujourd\'hui ${s.setsDone} séries sur ${s.setsPlanned} : la prochaine fois, essaie d\'aller un peu plus loin.');
}

/// « 1 250 kg » ou « 12,5 t ».
String formatVolume(double kg) {
  if (kg >= 10000) return '${(kg / 1000).toStringAsFixed(1).replaceAll('.', ',')} t';
  final r = kg.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < r.length; i++) {
    if (i > 0 && (r.length - i) % 3 == 0) b.write(' ');
    b.write(r[i]);
  }
  return '$b kg';
}
