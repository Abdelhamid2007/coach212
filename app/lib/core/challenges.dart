// Défis lancés par le coach (pas, eau, séances, journal, sommeil ou défi libre) et leur progression.
// La progression est calculée à partir du journal du client : rien à saisir en plus,
// sauf pour un défi libre que le client coche chaque jour.
import 'package:coach212/l10n/l10n.dart';
import 'models.dart';

enum ChallengeType {
  steps('Pas par jour', 'pas', '👟'),
  water('Eau par jour', 'ml', '💧'),
  workouts('Séances sur la période', 'séances', '💪'),
  foodlog('Journal alimentaire rempli', 'jours', '📒'),
  sleep('Sommeil par nuit', 'h', '😴'),
  custom('Défi libre (le client coche)', 'jours', '⭐');

  const ChallengeType(this.labelFr, this.unitFr, this.emoji);
  final String labelFr;
  String get label => tr(labelFr);
  final String unitFr;
  String get unit => tr(unitFr);
  final String emoji;

  /// Un défi « par jour » compte les jours réussis ; les séances se comptent sur toute la période.
  bool get daily => this != ChallengeType.workouts;
  /// Faut-il une valeur cible par jour ?
  bool get hasTarget => this == steps || this == water || this == sleep;

  double get defaultTarget => switch (this) {
        steps => 10000,
        water => 2000,
        sleep => 7,
        _ => 1,
      };
}

class Challenge {
  Challenge({
    required this.id,
    required this.title,
    required this.type,
    required this.start,
    required this.days,
    this.target = 0,
    int? goal,
    this.note = '',
  }) : goal = goal ?? (type == ChallengeType.workouts ? 3 : days);

  final String id;
  final String title;
  final ChallengeType type;
  /// Premier jour du défi (aaaa-mm-jj).
  final String start;
  /// Durée en jours.
  final int days;
  /// Valeur à atteindre chaque jour (pas, ml d'eau, heures de sommeil).
  final double target;
  /// Jours réussis demandés (ou nombre de séances pour un défi « séances »).
  final int goal;
  final String note;

  DateTime get startDate => DateTime.parse(start);
  DateTime get endDate => startDate.add(Duration(days: days - 1));
  String get end => isoDate(endDate);

  /// Ce qu'il faut faire, en une phrase.
  String get rule => switch (type) {
        ChallengeType.steps => tr('${_n(target)} pas par jour, $goal jours sur $days'),
        ChallengeType.water => tr('${(target / 1000).toStringAsFixed(target % 1000 == 0 ? 0 : 1)} L d\'eau par jour, $goal jours sur $days'),
        ChallengeType.sleep => tr('${_n(target)} h de sommeil par nuit, $goal nuits sur $days'),
        ChallengeType.workouts => tr('$goal séances en $days jours'),
        ChallengeType.foodlog => tr('Remplir son journal alimentaire $goal jours sur $days'),
        ChallengeType.custom => tr('À cocher chaque jour réussi, $goal jours sur $days'),
      };

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'type': type.name, 'start': start, 'days': days,
        'target': target, 'goal': goal, if (note.isNotEmpty) 'note': note,
      };

  static Challenge? fromJson(Object? j) {
    if (j is! Map) return null;
    final type = ChallengeType.values.where((t) => t.name == j['type']).firstOrNull;
    final start = j['start'];
    final days = (j['days'] as num?)?.toInt() ?? 0;
    if (type == null || start is! String || DateTime.tryParse(start) == null || days <= 0) return null;
    return Challenge(
      id: '${j['id']}',
      title: '${j['title'] ?? type.label}',
      type: type,
      start: start,
      days: days,
      target: (j['target'] as num?)?.toDouble() ?? type.defaultTarget,
      goal: (j['goal'] as num?)?.toInt(),
      note: '${j['note'] ?? ''}',
    );
  }

  static List<Challenge> listFromPlan(Map<String, dynamic>? plan) =>
      [for (final j in (plan?['items'] as List? ?? const [])) ?Challenge.fromJson(j)];
}

String _n(double v) {
  final s = v.round().toString();
  // 10000 -> 10 000
  return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
}

/// Ce que le journal du client contient pour un jour donné.
class ChallengeDay {
  const ChallengeDay({this.steps = 0, this.waterMl = 0, this.sleepHours, this.workoutDone = false, this.foodLogged = false, this.checked = false});
  final double steps;
  final double waterMl;
  final double? sleepHours;
  final bool workoutDone;
  final bool foodLogged;
  /// Défi libre coché par le client ce jour-là.
  final bool checked;
}

enum ChallengeStatus { upcoming, active, won, lost }

class ChallengeProgress {
  const ChallengeProgress({required this.challenge, required this.done, required this.elapsed, required this.status, required this.todayDone, required this.dayResults});
  final Challenge challenge;
  /// Jours réussis (ou séances faites).
  final int done;
  /// Jours écoulés depuis le début (au plus la durée du défi).
  final int elapsed;
  final ChallengeStatus status;
  /// Le défi est-il déjà réussi pour aujourd'hui ?
  final bool todayDone;
  /// Résultat jour par jour, du premier jour à aujourd'hui.
  final List<bool> dayResults;

  double get ratio => challenge.goal == 0 ? 1 : (done / challenge.goal).clamp(0, 1).toDouble();
  int get daysLeft => challenge.days - elapsed;

  String get statusLabel => switch (status) {
        ChallengeStatus.upcoming => tr('Commence le ${challenge.start.substring(8)}/${challenge.start.substring(5, 7)}'),
        ChallengeStatus.active => daysLeft <= 0 ? tr('Dernier jour') : tr('${daysLeft + 1} jours restants'),
        ChallengeStatus.won => tr('Défi réussi 🏆'),
        ChallengeStatus.lost => tr('Terminé'),
      };
}

bool dayMeets(Challenge c, ChallengeDay d) => switch (c.type) {
      ChallengeType.steps => d.steps >= c.target,
      ChallengeType.water => d.waterMl >= c.target,
      ChallengeType.sleep => (d.sleepHours ?? 0) >= c.target,
      ChallengeType.workouts => d.workoutDone,
      ChallengeType.foodlog => d.foodLogged,
      ChallengeType.custom => d.checked,
    };

ChallengeProgress challengeProgress(Challenge c, ChallengeDay Function(String date) dayOf, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final start = c.startDate;
  final results = <bool>[];
  for (var i = 0; i < c.days; i++) {
    final d = DateTime(start.year, start.month, start.day + i);
    if (d.isAfter(today)) break;
    results.add(dayMeets(c, dayOf(isoDate(d))));
  }
  final done = results.where((r) => r).length;
  final ended = today.isAfter(c.endDate);
  final status = today.isBefore(start)
      ? ChallengeStatus.upcoming
      : done >= c.goal
          ? ChallengeStatus.won
          : ended
              ? ChallengeStatus.lost
              : ChallengeStatus.active;
  final todayDone = !today.isBefore(start) && !ended && results.isNotEmpty && results.last;
  return ChallengeProgress(challenge: c, done: done, elapsed: results.length, status: status, todayDone: todayDone, dayResults: results);
}

/// Défis à afficher : en cours et à venir d'abord, puis ceux terminés depuis moins de 7 jours.
List<ChallengeProgress> visibleChallenges(List<ChallengeProgress> all, DateTime now) {
  final cutoff = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
  int rank(ChallengeProgress p) => switch (p.status) {
        ChallengeStatus.active => 0,
        ChallengeStatus.upcoming => 1,
        ChallengeStatus.won => 2,
        ChallengeStatus.lost => 3,
      };
  return [
    for (final p in all)
      if (p.status == ChallengeStatus.active || p.status == ChallengeStatus.upcoming || !p.challenge.endDate.isBefore(cutoff)) p,
  ]..sort((a, b) => rank(a).compareTo(rank(b)));
}
