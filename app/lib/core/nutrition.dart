// Calculs nutritionnels : métabolisme, calories selon l'objectif, macros,
// eau, sel, pas, % de masse grasse (US Navy), structure des repas.
import 'package:coach212/l10n/l10n.dart';
import 'dart:math' as math;

import 'package:clock/clock.dart';

import 'models.dart';
import 'season.dart';

/// Mesure de masse grasse prise en compte pour les calories : 180 jours au plus (comme l'API).
const bodyFatMaxDays = 180;

/// % de masse grasse mesuré et encore récent, sinon null.
double? measuredBodyFat(Profile p, {DateTime? now}) {
  final bf = p.bodyFat;
  if (bf == null || bf.pct < 3 || bf.pct > 65) return null;
  final d = DateTime.tryParse(bf.date);
  if (d == null) return null;
  final days = (now ?? clock.now()).difference(d).inDays;
  return days >= 0 && days <= bodyFatMaxDays ? bf.pct : null;
}

/// Métabolisme de base en kcal : Katch-McArdle sur la masse maigre si la masse grasse est mesurée
/// (DEXA, plis cutanés, InBody accepté par le client), sinon Mifflin-St Jeor.
double bmr(Profile p) {
  final bf = measuredBodyFat(p);
  if (bf != null) return 370 + 21.6 * p.weightKg * (1 - bf / 100);
  final base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age;
  return p.sex == Sex.homme ? base + 5 : base - 161;
}

/// Dépense énergétique totale estimée (kcal/jour).
double tdee(Profile p) => bmr(p) * p.activity.factor;

/// Calories de maintien, de déficit (perte de poids) et de surplus (prise de poids).
class CalorieLevels {
  const CalorieLevels({required this.maintenance, required this.deficit, required this.surplus, required this.weightKg});
  /// Calories pour garder le même poids (dépense totale estimée).
  final int maintenance;
  /// Calories pour perdre du poids (déficit de 20 %, jamais sous le minimum de sécurité).
  final int deficit;
  /// Calories pour prendre du poids (surplus de 10 %).
  final int surplus;
  /// Poids utilisé pour le calcul.
  final double weightKg;

  /// Variation de poids attendue par semaine (1 kg de graisse ≈ 7700 kcal).
  double get weeklyLossKg => (maintenance - deficit) * 7 / 7700;
  double get weeklyGainKg => (surplus - maintenance) * 7 / 7700;
}

/// Niveau de calories qui correspond à l'objectif du client.
enum CalorieLevel { deficit, maintenance, surplus }

CalorieLevel levelForGoal(Goal g) {
  final a = goalRules[g]!.kcalAdjust;
  if (a <= -0.10) return CalorieLevel.deficit;
  if (a >= 0.08) return CalorieLevel.surplus;
  return CalorieLevel.maintenance;
}

int _round10(double v) => (v / 10).round() * 10;

/// Calcule les trois niveaux à partir du profil (taille, âge, sexe, activité, masse grasse mesurée).
/// [weightKg] : dernière pesée si elle existe, pour rester à jour sans modifier le profil.
CalorieLevels calorieLevels(Profile p, {double? weightKg}) {
  final w = weightKg ?? p.weightKg;
  final q = w == p.weightKg ? p : (Profile.fromJson(p.toJson())..weightKg = w);
  final maintenance = tdee(q);
  final floor = q.sex == Sex.homme ? 1500.0 : 1200.0;
  var deficit = math.max(maintenance * 0.80, floor);
  if (deficit > maintenance) deficit = maintenance;
  return CalorieLevels(
    maintenance: _round10(maintenance),
    deficit: _round10(deficit),
    surplus: _round10(maintenance * 1.10),
    weightKg: w,
  );
}

class GoalRule {
  const GoalRule(this.kcalAdjust, this.proteinPerKg, this.fatPerKg);
  /// Ajustement des calories par rapport à la dépense (-0.20 = déficit de 20 %).
  final double kcalAdjust;
  final double proteinPerKg;
  final double fatPerKg;
}

const goalRules = <Goal, GoalRule>{
  Goal.perteGras: GoalRule(-0.20, 2.0, 0.8),
  Goal.priseMuscle: GoalRule(0.08, 1.8, 1.0),
  Goal.recomposition: GoalRule(-0.05, 2.2, 0.9),
  Goal.maintien: GoalRule(0, 1.6, 1.0),
  Goal.force: GoalRule(0.05, 1.8, 1.0),
  Goal.endurance: GoalRule(0, 1.5, 0.9),
  Goal.sante: GoalRule(0, 1.4, 1.0),
  Goal.seche: GoalRule(-0.25, 2.3, 0.7),
  Goal.reprise: GoalRule(0, 1.6, 1.0),
  Goal.prisePoids: GoalRule(0.12, 1.6, 1.1),
};

class Targets {
  Targets({
    required this.kcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
    required this.waterMl,
    required this.saltG,
    required this.steps,
    required this.tdee,
    required this.notes,
  });
  final int kcal;
  final int proteinG;
  final int fatG;
  final int carbsG;
  final int waterMl;
  final double saltG;
  final int steps;
  final int tdee;
  final List<String> notes;

  /// Sodium maximum en mg (1 g de sel ≈ 400 mg de sodium).
  int get sodiumMg => (saltG * 400).round();
}

double bmi(Profile p) => p.weightKg / math.pow(p.heightCm / 100, 2);

/// Poids de référence pour les protéines : en cas d'obésité, on utilise le poids à IMC 25.
double proteinRefWeight(Profile p) {
  if (bmi(p) <= 30) return p.weightKg;
  return 25 * math.pow(p.heightCm / 100, 2).toDouble();
}

/// [rule] remplace la règle de l'objectif du client (modèle de plan repas du coach).
/// [date] : jour concerné, pour ajuster l'eau à la saison (plus en été).
Targets computeTargets(Profile p, {DayContext? day, TargetOverrides? overrides, GoalRule? rule, DateTime? date}) {
  final notes = <String>[];
  final custom = rule != null;
  rule ??= goalRules[p.goal]!;
  final expenditure = tdee(p);
  var adjust = rule.kcalAdjust;
  if (!custom && p.goal == Goal.sante && bmi(p) > 27) {
    adjust = -0.10;
    notes.add(tr('Léger déficit car IMC supérieur à 27.'));
  }
  if (p.has(Condition.grossesse) && adjust < 0) {
    adjust = 0;
    notes.add(tr('Grossesse / allaitement : pas de déficit calorique. Suivi avec le médecin ou la sage-femme.'));
  }
  var kcal = expenditure * (1 + adjust);
  final floor = p.sex == Sex.homme ? 1500.0 : 1200.0;
  if (kcal < floor) {
    kcal = floor;
    notes.add(tr('Calories relevées au minimum de sécurité ($floor kcal).'));
  }

  final ref = proteinRefWeight(p);
  var protein = ref * rule.proteinPerKg;
  var fat = math.max(ref * rule.fatPerKg, kcal * 0.20 / 9);
  var carbs = (kcal - protein * 4 - fat * 9) / 4;

  if (p.has(Condition.diabete) || p.has(Condition.sopk)) {
    final maxCarbs = kcal * 0.40 / 4;
    if (carbs > maxCarbs) {
      fat += (carbs - maxCarbs) * 4 / 9;
      carbs = maxCarbs;
      notes.add(tr('Glucides limités à 40 % des calories (glycémie).'));
    }
  }
  if (p.goal == Goal.endurance) notes.add(tr('Glucides prioritaires autour des séances de cardio.'));
  if (carbs < 50) {
    carbs = 50;
    notes.add(tr('Minimum de 50 g de glucides conservé.'));
  }

  // Eau : 35 ml/kg + 500 ml les jours d'entraînement, entre 1,5 et 4,5 L, + 500 ml en été (5 L au plus).
  var water = p.weightKg * 35;
  if (day?.training ?? false) water += 500;
  water = water.clamp(1500, 4500).toDouble();
  final season = date == null ? null : seasonOf(date, city: p.city);
  if (season != null && season.extraWaterMl > 0) {
    water = (water + season.extraWaterMl).clamp(1500, 5000).toDouble();
    if (overrides?.waterMl == null) notes.add(tr('${season.label} : +${(season.extraWaterMl / 1000).toStringAsFixed(1)} L d\'eau (chaleur).'));
  }

  // Sel : 5 g/jour max (OMS), 3,75 g en cas d'hypertension ou de rétention d'eau.
  var salt = 5.0;
  if (p.has(Condition.hypertension) || p.has(Condition.retentionEau) || p.has(Condition.renal)) {
    salt = 3.75;
    notes.add(tr('Sel limité à 3,75 g/jour.'));
  }
  if (p.has(Condition.renal)) notes.add(tr('Maladie rénale : quantité de protéines à valider avec le néphrologue.'));

  final steps = stepsTarget(p, day);

  // Ajustements du coach.
  final o = overrides;
  final finalKcal = o?.kcal ?? kcal.round();
  int finalCarbs = o?.carbsG ?? carbs.round();
  if (o?.kcal != null && o?.carbsG == null) {
    finalCarbs = ((finalKcal - (o?.proteinG ?? protein.round()) * 4 - (o?.fatG ?? fat.round()) * 9) / 4).round().clamp(50, 1000);
  }

  return Targets(
    kcal: finalKcal,
    proteinG: o?.proteinG ?? protein.round(),
    fatG: o?.fatG ?? fat.round(),
    carbsG: finalCarbs,
    waterMl: o?.waterMl ?? (water / 50).round() * 50,
    saltG: o?.saltG ?? salt,
    steps: o?.steps ?? steps,
    tdee: expenditure.round(),
    notes: notes,
  );
}

/// Objectif de pas selon l'objectif et le mode du jour.
int stepsTarget(Profile p, DayContext? day) {
  if (p.stepsGoal != null && p.stepsGoal! > 0) return p.stepsGoal!;
  var base = switch (p.goal) {
    Goal.perteGras || Goal.seche => 10000,
    Goal.reprise => 6000,
    _ => 8000,
  };
  switch (day?.mode) {
    case DayMode.teletravail:
      base += 2000; // à la maison, on bouge moins naturellement : objectif plus haut
    case DayMode.repos:
      base -= 1000;
    case DayMode.voyage:
      base -= 2000;
    default:
      break;
  }
  if (day?.fasting ?? false) base -= 2000;
  return math.max(base, 5000);
}

/// % de masse grasse, méthode US Navy (mesures en cm). Null si mesures incohérentes.
double? navyBodyFat({required Sex sex, required double heightCm, required double waistCm, required double neckCm, double? hipCm}) {
  double log10(num x) => math.log(x) / math.ln10;
  double bf;
  if (sex == Sex.homme) {
    if (waistCm - neckCm <= 0) return null;
    bf = 495 / (1.0324 - 0.19077 * log10(waistCm - neckCm) + 0.15456 * log10(heightCm)) - 450;
  } else {
    if (hipCm == null || waistCm + hipCm - neckCm <= 0) return null;
    bf = 495 / (1.29579 - 0.35004 * log10(waistCm + hipCm - neckCm) + 0.22100 * log10(heightCm)) - 450;
  }
  if (bf.isNaN || bf < 2 || bf > 70) return null;
  return double.parse(bf.toStringAsFixed(1));
}

/// Structure de repas conseillée selon le profil et la journée.
class MealStructureAdvice {
  MealStructureAdvice(this.structure, this.reason);
  final MealStructure structure;
  final String reason;
}

MealStructureAdvice suggestMealStructure(Profile p, DayContext? day) {
  if (day?.fasting ?? false) {
    return MealStructureAdvice(MealStructure.deuxPlusSnack, tr('Jeûne : ftour, un snack dans la soirée, puis shour.'));
  }
  // Le choix du client passe avant les règles santé : elles deviennent un conseil.
  final health = p.has(Condition.reflux) || p.has(Condition.gastrite)
      ? MealStructureAdvice(MealStructure.cinqPetits, tr('Estomac sensible : petites portions plus fréquentes.'))
      : p.has(Condition.diabete)
          ? MealStructureAdvice(MealStructure.troisPlusDeuxSnacks, tr('Glycémie : repas répartis sur la journée.'))
          : null;
  if (p.mealStructure != null) {
    if (health != null && health.structure != p.mealStructure) {
      return MealStructureAdvice(p.mealStructure!, tr('Ton choix dans le profil. Conseil santé : ${health.structure.label}. ${health.reason}'));
    }
    return MealStructureAdvice(p.mealStructure!, tr('Ton choix dans le profil.'));
  }
  if (health != null) return health;
  if (p.goal == Goal.priseMuscle || p.goal == Goal.prisePoids) {
    return MealStructureAdvice(MealStructure.troisPlusDeuxSnacks, tr('Plus de repas pour atteindre les calories facilement.'));
  }
  if (day?.training ?? false) {
    return MealStructureAdvice(MealStructure.troisPlusSnack, tr('Un snack autour de la séance.'));
  }
  if (day?.mode == DayMode.bureau) {
    return MealStructureAdvice(MealStructure.troisPlusSnack, tr('Bureau : 3 repas et un snack facile à emporter.'));
  }
  return MealStructureAdvice(MealStructure.trois, tr('3 repas équilibrés.'));
}

/// Nombre de repas imposé par le coach, ou null si l'app suit le profil.
/// Un choix du coach IA ne remplace jamais le choix fait par le client dans son profil ;
/// celui du coach humain reste prioritaire. [legacyAi] : ancien réglage sans auteur,
/// écrit en dernier par le coach IA.
(MealStructure, String)? forcedMealStructure(TargetOverrides o, Profile p, {bool legacyAi = false}) {
  final s = o.mealStructure;
  if (s == null) return null;
  final byAi = o.mealStructureBy == 'ai' || (o.mealStructureBy == null && legacyAi);
  if (!byAi) return (s, tr('Choisi par ton coach.'));
  if (p.mealStructure != null) return null;
  return (s, tr('Ajusté par le coach IA.'));
}

/// Créneaux et part des calories pour chaque structure.
List<(Slot, double)> slotsFor(MealStructure s, {bool fasting = false}) {
  if (fasting) {
    return switch (s) {
      MealStructure.deux || MealStructure.trois => [(Slot.ftour, 0.55), (Slot.shour, 0.45)],
      _ => [(Slot.ftour, 0.45), (Slot.snack, 0.15), (Slot.shour, 0.40)],
    };
  }
  return switch (s) {
    MealStructure.deux => [(Slot.dejeuner, 0.5), (Slot.diner, 0.5)],
    MealStructure.deuxPlusSnack => [(Slot.dejeuner, 0.4), (Slot.snack, 0.2), (Slot.diner, 0.4)],
    MealStructure.trois => [(Slot.petitDej, 0.3), (Slot.dejeuner, 0.4), (Slot.diner, 0.3)],
    MealStructure.troisPlusSnack => [(Slot.petitDej, 0.25), (Slot.dejeuner, 0.35), (Slot.snack, 0.15), (Slot.diner, 0.25)],
    MealStructure.troisPlusDeuxSnacks => [
        (Slot.petitDej, 0.2), (Slot.snack, 0.1), (Slot.dejeuner, 0.35), (Slot.snack, 0.1), (Slot.diner, 0.25),
      ],
    MealStructure.cinqPetits => [
        (Slot.petitDej, 0.2), (Slot.snack, 0.2), (Slot.dejeuner, 0.2), (Slot.snack, 0.2), (Slot.diner, 0.2),
      ],
  };
}
