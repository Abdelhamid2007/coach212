// Calories brûlées : séances faites dans l'app, pas du jour et total « Dépensé » de la journée.
// Estimations simples (équivalents métaboliques, MET), calculées sur le téléphone.
import 'activity.dart';
import 'models.dart';
import 'nutrition.dart';
import 'training.dart';

/// Musculation avec temps de repos (MET moyen d'une séance).
const _strengthMet = 5.0;
/// Cardio en temps (vélo, tapis, jumping jacks, fractionné…).
const _cardioMet = 7.0;
/// Une séance plus longue que ça : chrono oublié, on ne compte pas au-delà.
const _maxSessionMin = 150;

/// Calories en plus du repos pour [minutes] à [met] : le métabolisme de base est déjà compté à part.
double _netKcal(double met, double kg, double minutes) => (met - 1) * kg * minutes / 60;

/// Calories brûlées pendant une séance enregistrée (données de `saveSession`), en plus du repos.
double sessionKcal(Map data, double weightKg) {
  final sets = ((data['sets'] as List?) ?? const []).whereType<Map>().toList();
  if (sets.isEmpty || weightKg <= 0) return 0;
  var cardioSec = 0;
  for (final s in sets) {
    final ex = exerciseById[s['exerciseId']];
    if (ex?.muscle == Muscle.cardio) cardioSec += (s['seconds'] as num?)?.toInt() ?? 0;
  }
  var minutes = (data['durationMin'] as num?)?.toDouble() ?? 0;
  // Pas de durée (ancienne séance, chrono à zéro) : environ 2 min 30 par série, repos compris.
  if (minutes <= 0) minutes = sets.length * 2.5;
  minutes = minutes.clamp(0, _maxSessionMin).toDouble();
  final cardioMin = (cardioSec / 60).clamp(0, minutes).toDouble();
  return _netKcal(_strengthMet, weightKg, minutes - cardioMin) + _netKcal(_cardioMet, weightKg, cardioMin);
}

/// Calories brûlées par la marche, en plus du repos : marche à ~100 pas/min, 3,5 MET,
/// soit ~0,03 kcal par pas pour 70 kg (~300 kcal pour 10 000 pas).
double stepsKcal(num steps, double weightKg) => steps <= 0 || weightKg <= 0 ? 0 : steps * 0.00042 * weightKg;

/// Dépense de la journée et ce qui la compose.
class DayBurn {
  const DayBurn({required this.total, this.sessionKcal = 0, this.stepsKcal = 0, this.activityKcal = 0, this.fromHealth = false});
  /// Total de la journée (kcal), métabolisme de base compris.
  final double total;
  /// Séances faites dans l'app, ajoutées au total (0 si la montre les a déjà comptées).
  final double sessionKcal;
  /// Pas estimés par l'app (0 si le téléphone donne déjà les calories).
  final double stepsKcal;
  /// Activités suivies dans l'app (course, vélo…), en plus de ce que leurs pas comptent déjà.
  final double activityKcal;
  /// Le total vient de Health Connect (Samsung Health, montre…).
  final bool fromHealth;
}

/// Dépense de la journée, null s'il n'y a rien de mesuré (on affiche alors la dépense estimée habituelle).
/// - Health Connect donne les calories : on les prend, et on ajoute les séances faites dans l'app
///   seulement si la montre n'a enregistré aucune séance ce jour-là (sinon elles seraient comptées deux fois).
///   Les pas y sont déjà comptés.
/// - Sinon : métabolisme de base + digestion, plus les pas et les séances estimés.
DayBurn? dayBurn(Profile p, Map log, Iterable<Map> daySessions) {
  final kg = p.weightKg;
  final base = bmr(p) * 1.1;
  final watchCounted = ((log['watchWorkouts'] as List?)?.isNotEmpty ?? false) || ((log['workoutMinutes'] as num?) ?? 0) > 0;
  final sessions = daySessions.fold(0.0, (a, s) => a + sessionKcal((s['data'] as Map?) ?? const {}, kg));
  final moves = activitiesExtraKcal(log, kg, stepsKcal);
  final total = (log['totalKcal'] as num?)?.toDouble();
  final active = (log['activeKcal'] as num?)?.toDouble();
  if (total != null || active != null) {
    final added = watchCounted ? 0.0 : sessions;
    final addedMoves = watchCounted ? 0.0 : moves;
    return DayBurn(total: (total ?? base + active!) + added + addedMoves, sessionKcal: added, activityKcal: addedMoves, fromHealth: true);
  }
  final steps = (log['steps'] as num?) ?? 0;
  if (steps <= 0 && sessions <= 0 && moves <= 0) return null;
  final walk = stepsKcal(steps, kg);
  if (steps <= 0) {
    // Séance faite mais pas de pas connus : la dépense habituelle compte déjà une activité moyenne,
    // on ne descend jamais en dessous.
    final t = tdee(p);
    final withSession = bmr(p) * 1.2 + sessions + moves;
    return DayBurn(total: withSession > t ? withSession : t, sessionKcal: sessions, activityKcal: moves);
  }
  return DayBurn(total: base + walk + sessions + moves, sessionKcal: sessions, stepsKcal: walk, activityKcal: moves);
}

// ---------- Historique des calories brûlées (graphe de l'onglet Progrès) ----------

/// Calories brûlées en bougeant sur une journée (ou un regroupement de jours), en plus du repos.
class BurnDay {
  const BurnDay(this.date, {this.walkKcal = 0, this.trainingKcal = 0, this.days = 1});
  /// Premier jour de la barre.
  final DateTime date;
  /// Marche : estimée depuis les pas du jour.
  final double walkKcal;
  /// Entraînement : séances et activités faites dans l'app, ou séances de la montre si elles comptent plus.
  final double trainingKcal;
  /// Nombre de jours regroupés dans la barre (1 = un jour).
  final int days;
  double get total => walkKcal + trainingKcal;
}

/// Calories brûlées par la marche et l'entraînement le jour de [log].
/// Les séances de la montre (Health Connect) ne s'ajoutent pas à celles de l'app : on garde la plus grande valeur,
/// sinon la même séance serait comptée deux fois.
BurnDay burnOfDay(DateTime date, double weightKg, Map log, Iterable<Map> daySessions) {
  final walk = stepsKcal((log['steps'] as num?) ?? 0, weightKg);
  final app = daySessions.fold(0.0, (a, s) => a + sessionKcal((s['data'] as Map?) ?? const {}, weightKg)) +
      activitiesExtraKcal(log, weightKg, stepsKcal);
  final watch = ((log['watchWorkouts'] as List?) ?? const []).whereType<Map>().fold(0.0, (a, w) => a + ((w['kcal'] as num?) ?? 0));
  return BurnDay(DateTime(date.year, date.month, date.day), walkKcal: walk, trainingKcal: app > watch ? app : watch);
}

/// Périodes proposées au-dessus du graphe.
enum BurnPeriod {
  week(7, 1),
  twoWeeks(15, 1),
  month(30, 1),
  quarter(91, 7),
  year(365, 0);

  const BurnPeriod(this.days, this.groupDays);
  /// Jours affichés, aujourd'hui compris.
  final int days;
  /// Jours par barre (1 = par jour, 7 = par semaine, 0 = par mois du calendrier).
  final int groupDays;
}

/// Calories brûlées sur [period] jusqu'à [today] compris, une barre par jour, semaine ou mois.
List<BurnDay> burnHistory({
  required double weightKg,
  required Map<String, Map> logs,
  required Iterable<Map> sessions,
  required DateTime today,
  required BurnPeriod period,
}) {
  final byDate = <String, List<Map>>{};
  for (final s in sessions) {
    final d = s['date'];
    if (d is String) (byDate[d] ??= []).add(s);
  }
  final end = DateTime(today.year, today.month, today.day);
  final days = [
    for (var i = period.days - 1; i >= 0; i--)
      () {
        final d = DateTime(end.year, end.month, end.day - i);
        final k = isoDate(d);
        return burnOfDay(d, weightKg, logs[k] ?? const {}, byDate[k] ?? const []);
      }(),
  ];
  if (period.groupDays == 1) return days;
  final groups = <BurnDay>[];
  for (final d in days) {
    final last = groups.isEmpty ? null : groups.last;
    final same = last != null &&
        (period.groupDays == 0 ? last.date.month == d.date.month && last.date.year == d.date.year : last.days < period.groupDays);
    if (same) {
      groups[groups.length - 1] =
          BurnDay(last.date, walkKcal: last.walkKcal + d.walkKcal, trainingKcal: last.trainingKcal + d.trainingKcal, days: last.days + 1);
    } else {
      groups.add(d);
    }
  }
  return groups;
}
