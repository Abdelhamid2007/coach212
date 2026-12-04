// Mode Ramadan : dates estimées du mois (calendrier hégirien), nuit du client (ftour, séance,
// snack, coucher, shour), plan d'eau réparti entre le ftour et le shour, et conseils du mois.
// Les horaires viennent des prières de la ville du profil (fajr = début du jeûne, maghrib = ftour).
import 'package:coach212/l10n/l10n.dart';

import 'daily.dart';
import 'models.dart';

// ---------------- Calendrier hégirien ----------------

int _jdn(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000 + 2440588;

DateTime _fromJdn(int jdn) {
  final u = DateTime.fromMillisecondsSinceEpoch((jdn - 2440588) * 86400000, isUtc: true);
  return DateTime(u.year, u.month, u.day);
}

/// Date hégirienne (année, mois, jour) selon le calendrier tabulaire civil.
/// Il peut différer d'un ou deux jours de l'observation de la lune.
(int year, int month, int day) hijriOf(DateTime date) {
  var l = _jdn(date) - 1948440 + 10632;
  final n = (l - 1) ~/ 10631;
  l = l - 10631 * n + 354;
  final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) + (l ~/ 5670) * ((43 * l) ~/ 15238);
  l = l - ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) - (j ~/ 16) * ((15238 * j) ~/ 43) + 29;
  final m = (24 * l) ~/ 709;
  final d = l - (709 * m) ~/ 24;
  return (30 * n + j - 30, m, d);
}

int _hijriJdn(int y, int m, int d) => (11 * y + 3) ~/ 30 + 354 * y + 30 * m - (m - 1) ~/ 2 + d + 1948440 - 385;

/// Premier jour de jeûne et jour de l'Aïd al-Fitr estimés.
class RamadanDates {
  RamadanDates(this.start, this.eid);
  final DateTime start;
  final DateTime eid;
  int get days => eid.difference(start).inDays;
}

/// Ramadan de l'année hégirienne [hijriYear]. Au Maroc, le mois commence en général
/// un jour après l'Arabie saoudite (observation locale de la lune) : on décale le début d'un jour.
RamadanDates ramadanOfHijriYear(int hijriYear, {String city = 'Casablanca'}) {
  final morocco = cityOf(city).country == 'Maroc';
  final start = _fromJdn(_hijriJdn(hijriYear, 9, 1) + (morocco ? 1 : 0));
  final eid = _fromJdn(_hijriJdn(hijriYear, 10, 1));
  return RamadanDates(start, eid);
}

/// Où en est le Ramadan à cette date : en cours (jour n), à venir (dans n jours) ou fini depuis n jours.
class RamadanStatus {
  RamadanStatus({required this.dates, this.day, this.daysUntil, this.daysSinceEnd});
  final RamadanDates dates;
  /// Jour du Ramadan (1 = premier jour de jeûne), null hors du mois.
  final int? day;
  /// Jours avant le premier jour de jeûne (null si déjà commencé).
  final int? daysUntil;
  /// Jours depuis l'Aïd al-Fitr (0 = le jour de l'Aïd), null avant la fin.
  final int? daysSinceEnd;
  bool get inProgress => day != null;
}

/// Ramadan le plus proche de [date] : celui en cours, le prochain, ou celui qui vient de finir (moins de 15 jours).
RamadanStatus ramadanStatus(DateTime date, {String city = 'Casablanca'}) {
  final d = DateTime(date.year, date.month, date.day);
  final (hy, _, _) = hijriOf(d);
  for (final y in [hy - 1, hy, hy + 1]) {
    final r = ramadanOfHijriYear(y, city: city);
    if (d.isBefore(r.start)) return RamadanStatus(dates: r, daysUntil: r.start.difference(d).inDays);
    if (d.isBefore(r.eid)) return RamadanStatus(dates: r, day: d.difference(r.start).inDays + 1);
    final since = d.difference(r.eid).inDays;
    if (since < 15) return RamadanStatus(dates: r, daysSinceEnd: since);
  }
  final next = ramadanOfHijriYear(hy + 1, city: city);
  return RamadanStatus(dates: next, daysUntil: next.start.difference(d).inDays);
}

/// Proposition du jour : activer le mode Ramadan (7 jours avant et pendant le mois),
/// ou le couper (à partir de l'Aïd). Null quand il n'y a rien à proposer.
enum RamadanPrompt { activer, desactiver }

RamadanPrompt? ramadanPrompt(Profile p, DateTime date) {
  if (!p.fastsRamadan) return null;
  final s = ramadanStatus(date, city: p.city);
  if (!p.ramadanActive && (s.inProgress || (s.daysUntil ?? 99) <= 7)) return RamadanPrompt.activer;
  if (p.ramadanActive && s.daysSinceEnd != null) return RamadanPrompt.desactiver;
  return null;
}

// ---------------- Séance pendant le jeûne ----------------

/// Moment de la séance pendant le Ramadan.
enum RamadanTraining {
  apres('Après le ftour', 'Séance 1 h 30 après le ftour : énergie et eau disponibles, la meilleure option pour la force.'),
  avant('Avant le ftour', 'Séance courte et modérée qui finit juste avant le ftour : tu manges et bois tout de suite après.');

  const RamadanTraining(this.labelFr, this.hintFr);
  final String labelFr;
  final String hintFr;
  String get label => tr(labelFr);
  String get hint => tr(hintFr);

  static RamadanTraining parse(Object? v) => RamadanTraining.values.where((t) => t.name == v).firstOrNull ?? RamadanTraining.apres;
}

/// Heure de début de séance préférée un jour de jeûne (minutes depuis 0 h).
/// Après : 90 min après le ftour. Avant : la séance finit 10 min avant le ftour.
int ramadanSessionStart(RamadanTraining when, FastingTimes t, int durationMinutes) {
  final ftour = t.maghrib.hour * 60 + t.maghrib.minute;
  return when == RamadanTraining.avant ? ftour - durationMinutes - 10 : ftour + 90;
}

// ---------------- Nuit du Ramadan ----------------

class NightStep {
  NightStep(this.minutes, this.label, this.detail, this.icon);
  /// Minutes depuis 0 h du jour (au-delà de 1440 après minuit).
  final int minutes;
  final String label;
  final String detail;
  /// ftour, seance, snack, coucher, shour, imsak
  final String icon;
  String get time => formatMinutes(minutes);
}

/// Fin du shour conseillée : 10 min avant l'adhan du fajr.
const imsakMinutes = 10;

int _min(DateTime d) => d.hour * 60 + d.minute;

/// Déroulé de la nuit : ftour, séance (si prévue), snack, coucher, shour, dernier verre.
/// [sessionStart] : minute de début de la séance du jour (null sans séance). [nextFajr] : fajr du lendemain.
List<NightStep> ramadanNight({
  required FastingTimes today,
  required DateTime nextFajr,
  int? sessionStart,
  int sessionMinutes = 60,
  bool snack = true,
}) {
  final ftour = _min(today.maghrib);
  final fajr = _min(nextFajr) + 1440;
  final shourStart = fajr - 50;
  final out = <NightStep>[
    NightStep(ftour, tr('Ftour'), tr('Dattes et eau, prière, puis la soupe et le plat.'), 'ftour'),
    if (sessionStart != null)
      NightStep(sessionStart, tr('Séance'), sessionStart < ftour ? tr('$sessionMinutes min, intensité modérée, juste avant de manger.') : tr('$sessionMinutes min, 1 h 30 après le ftour.'), 'seance'),
    if (snack) NightStep(ftour + 180, tr('Snack'), tr('Fruit, yaourt ou lben, une poignée d\'amandes.'), 'snack'),
  ];
  // Coucher : au moins 4 h 30 avant le shour, sans aller avant 22 h 30.
  final bed = (shourStart - 270).clamp(22 * 60 + 30, 24 * 60 + 30);
  out.add(NightStep(bed, tr('Coucher'), tr('Une première partie de nuit, puis une sieste de 20 min dans la journée.'), 'coucher'));
  out.add(NightStep(shourStart, tr('Shour'), tr('Œufs, avoine, lben ou bissara, pain complet, dattes et 2 verres d\'eau.'), 'shour'));
  out.add(NightStep(fajr - imsakMinutes, tr('Dernier verre'), tr('Fin du shour, début du jeûne à ${formatMinutes(fajr)}.'), 'imsak'));
  out.sort((a, b) => a.minutes.compareTo(b.minutes));
  return out;
}

// ---------------- Eau entre le ftour et le shour ----------------

class WaterWindow {
  WaterWindow(this.label, this.from, this.to, this.ml);
  final String label;
  final int from;
  final int to;
  final int ml;
  int glasses(int glassMl) => (ml / glassMl).ceil();
}

/// Plan d'eau de la nuit : un quart au ftour, la moitié dans la soirée, un quart au shour.
List<WaterWindow> ramadanWater(int waterMl, {required FastingTimes today, required DateTime nextFajr}) {
  final ftour = _min(today.maghrib);
  final fajr = _min(nextFajr) + 1440;
  final q = (waterMl / 4).round();
  return [
    WaterWindow(tr('Au ftour'), ftour, ftour + 60, q),
    WaterWindow(tr('Dans la soirée'), ftour + 60, fajr - 60, waterMl - 2 * q),
    WaterWindow(tr('Au shour'), fajr - 60, fajr - imsakMinutes, q),
  ];
}

/// Conseils du mois selon la santé du client.
List<String> ramadanTips(Profile p) => [
      tr('Romps le jeûne doucement : dattes et eau, puis soupe, et le plat après la prière.'),
      tr('Chebakia, briouates et friture : une ou deux pièces, pas tous les soirs.'),
      tr('Peu de sel le soir et le thé loin du shour : ils donnent soif le lendemain.'),
      tr('Au shour, des protéines et des fibres tiennent jusqu\'au ftour.'),
      if (p.has(Condition.diabete)) tr('Diabète : demande l\'avis de ton médecin avant de jeûner et romps le jeûne si tu as un malaise.'),
      if (p.has(Condition.hypertension)) tr('Tension : garde tes médicaments aux horaires vus avec ton médecin.'),
      if (p.has(Condition.grossesse)) tr('Grossesse : le jeûne n\'est pas obligatoire, demande l\'avis de ton médecin.'),
      if (p.has(Condition.reflux) || p.has(Condition.gastrite)) tr('Estomac sensible : ftour en deux temps et rien de gras juste avant de dormir.'),
    ];
