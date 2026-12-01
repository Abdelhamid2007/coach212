// Occasions spéciales (mariage, Aïd, invités, restaurant, anniversaire) : le client prévient l'app,
// les repas du jour sont allégés pour garder de la place au repas de fête, et le lendemain
// est un peu plus léger. Pas de culpabilité : on profite, puis on reprend simplement.
import 'package:coach212/l10n/l10n.dart';

import 'models.dart';
import 'nutrition.dart';

enum Occasion {
  mariage('Mariage', 900),
  aid('Aïd', 700),
  invites('Invités ou repas de famille', 600),
  restaurant('Restaurant', 700),
  anniversaire('Anniversaire', 500);

  const Occasion(this.labelFr, this.reserveKcal);
  final String labelFr;
  String get label => tr(labelFr);
  /// Calories gardées pour le repas de fête (non prévues dans le plan du jour).
  final int reserveKcal;

  static Occasion? parse(Object? v) => Occasion.values.where((o) => o.name == v).firstOrNull;
}

/// Baisse du lendemain (kcal) : légère, jamais sous le plancher.
const occasionNextDayCut = 200;

int _floor(Profile p) => p.sex == Sex.femme ? 1200 : 1500;

Targets _withKcal(Targets t, int kcal, String note) {
  final delta = kcal - t.kcal;
  // Les protéines restent ; les glucides absorbent la différence (au moins 50 g).
  final carbs = (t.carbsG + delta / 4).round().clamp(50, 1000);
  return Targets(
    kcal: kcal,
    proteinG: t.proteinG,
    fatG: t.fatG,
    carbsG: carbs,
    waterMl: t.waterMl,
    saltG: t.saltG,
    steps: t.steps,
    tdee: t.tdee,
    notes: [...t.notes, note],
  );
}

/// Objectif du jour (ce qui s'affiche dans l'anneau) : le jour de l'occasion, la moitié de la
/// réserve s'ajoute à la journée ; le lendemain, un peu moins.
Targets occasionDayTargets(Targets t, Profile p, {Occasion? today, Occasion? yesterday}) {
  if (today != null) return _withKcal(t, t.kcal + today.reserveKcal ~/ 2, tr('${today.label} : ${today.reserveKcal} kcal gardées pour le repas de fête.'));
  if (yesterday != null) {
    final kcal = (t.kcal - occasionNextDayCut).clamp(_floor(p), t.kcal);
    if (kcal < t.kcal) return _withKcal(t, kcal, tr('Lendemain de fête : ${t.kcal - kcal} kcal de moins, sans sauter de repas.'));
  }
  return t;
}

/// Calories pour les repas du plan le jour de l'occasion : objectif du jour moins la réserve.
Targets occasionPlanTargets(Targets day, Occasion? today, Profile p) {
  if (today == null) return day;
  final kcal = (day.kcal - today.reserveKcal).clamp(_floor(p) - 300, day.kcal);
  return _withKcal(day, kcal, tr('Repas allégés pour garder de la place au repas de fête.'));
}
