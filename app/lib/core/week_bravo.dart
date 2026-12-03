// Semaine réussie : un « Bravo » une fois par semaine (à la première ouverture à partir du lundi),
// puis, au clic sur OK, l'invitation à parrainer ses amis avec son code promo.
// Le verdict reprend le résumé du bilan hebdomadaire (`buildWeeklyReview`).
import 'models.dart';
import 'weekly_review.dart';

/// Préférence locale : lundi de la dernière semaine déjà félicitée.
const weekBravoPrefKey = 'coach212_week_bravo';

/// Régularité minimale (sur 100) pour féliciter la semaine.
const weekBravoMinScore = 70;

/// Dernière semaine complète (lundi → dimanche) avant le jour de `now`.
({DateTime start, DateTime end}) lastFullWeek(DateTime now) {
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - DateTime.monday));
  return (start: DateTime(monday.year, monday.month, monday.day - 7), end: DateTime(monday.year, monday.month, monday.day - 1));
}

/// Clé de la semaine (date ISO de son lundi).
String weekBravoKey(DateTime now) => isoDate(lastFullWeek(now).start);

/// Semaine satisfaisante : bonne régularité, au moins un point fort, et une vraie activité
/// (journal tenu au moins 4 jours ou au moins une séance faite).
bool weekWorthBravo(WeeklyReview r) =>
    r.score >= weekBravoMinScore && r.positives.isNotEmpty && (r.foodDays >= 4 || r.sessionsDone >= 1);

/// Le Bravo n'a pas encore été montré pour la dernière semaine complète.
bool weekBravoDue(String? lastShown, DateTime now) => lastShown != weekBravoKey(now);
