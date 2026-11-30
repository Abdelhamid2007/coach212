// Génération du plan de repas du jour : filtre santé/allergies puis ajustement des grammages.
import 'package:coach212/l10n/l10n.dart';
import 'food_alternatives.dart';
import 'dishes.dart';
import 'foods.dart';
import 'models.dart';
import 'nutrition.dart';

/// Raisons pour lesquelles un plat ne convient pas au client (liste vide = compatible).
List<String> incompatibilities(Dish d, Profile p) {
  final out = <String>[];
  for (final a in d.allergens) {
    if (p.allergies.contains(a)) out.add(tr('Contient : ${a.label}'));
  }
  if (p.has(Condition.coeliaque) && d.allergens.contains(Allergen.gluten)) out.add(tr('Contient du gluten (maladie cœliaque)'));
  if (p.has(Condition.sii) && d.highFodmap) out.add(tr('Riche en FODMAP (SII)'));
  if ((p.has(Condition.reflux) || p.has(Condition.gastrite)) && d.refluxTrigger) out.add(tr('Aliments irritants (reflux / estomac)'));
  if (p.has(Condition.diabete) && d.highGI) out.add(tr('Index glycémique élevé (diabète)'));
  if ((p.has(Condition.hypertension) || p.has(Condition.retentionEau)) && d.salty) out.add(tr('Trop salé'));
  for (final refused in p.refusedFoods) {
    final r = refused.trim().toLowerCase();
    if (r.isEmpty) continue;
    // Le client peut avoir écrit l'aliment en français ou dans la langue de l'app.
    bool hit(String fr, String shown) => fr.toLowerCase().contains(r) || shown.toLowerCase().contains(r);
    if (d.ingredients.any((i) => hit(i.food.nameFr, i.food.name)) || hit(d.nameFr, d.name)) {
      out.add(tr('Contient « $refused » (aliment refusé)'));
    }
  }
  return out;
}

bool isCompatible(Dish d, Profile p) => incompatibilities(d, p).isEmpty;

class PlannedMeal {
  PlannedMeal(this.slot, this.dish, this.ingredients, this.targetKcal);
  final Slot slot;
  final Dish dish;
  final List<Ingredient> ingredients;
  final int targetKcal;
  Macros get macros => ingredients.fold(Macros.zero, (m, i) => m + macrosOf(i.food, i.grams));

  /// Aliments remplacés par le client dans ce repas.
  List<Ingredient> get replaced => [for (final i in ingredients) if (i.replaces != null) i];

  /// Nom pour le journal : le plat et les alternatives choisies, ex. « Tajine (Dinde au lieu de Blanc de poulet) ».
  /// Gardé en français (le coach le lit aussi) ; traduit à l'affichage.
  String get logName => replaced.isEmpty
      ? dish.nameFr
      : '${dish.nameFr} (${replaced.map((i) => '${i.food.nameFr} au lieu de ${i.replacedFood?.nameFr ?? i.replaces}').join(', ')})';

  PlannedMeal withFoodSwaps(Map<String, String> swaps, Profile p) =>
      swaps.isEmpty ? this : PlannedMeal(slot, dish, applyFoodSwaps(ingredients, swaps, p), targetKcal);

  Map<String, dynamic> toJson() => {
        'slot': slot.name, 'dishId': dish.id, 'targetKcal': targetKcal,
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
      };
}

double _round(double g) => g < 15 ? g.roundToDouble() : (g / 5).round() * 5.0;

/// Adapte les grammages d'un plat à un objectif de calories.
List<Ingredient> scaleDish(Dish d, double targetKcal) {
  final base = d.macros.kcal;
  if (base <= 0) return d.ingredients;
  final k = (targetKcal / base).clamp(0.4, 2.5);
  return [
    for (final i in d.ingredients)
      // On n'augmente jamais le sel ajouté.
      Ingredient(i.foodId, i.foodId == 'sel' || i.foodId == 'bouillon_cube' ? (k < 1 ? _round(i.grams * k) : i.grams) : _round(i.grams * k)),
  ];
}

class DayPlan {
  DayPlan(this.structure, this.meals, this.notes);
  final MealStructure structure;
  final List<PlannedMeal> meals;
  final List<String> notes;
  Macros get total => meals.fold(Macros.zero, (m, e) => m + e.macros);

  /// Liste de courses : quantités totales par aliment (grammes).
  Map<String, double> shoppingList() {
    final out = <String, double>{};
    for (final m in meals) {
      for (final i in m.ingredients) {
        out[i.food.name] = (out[i.food.name] ?? 0) + i.grams;
      }
    }
    return out;
  }
}

DayPlan buildDayPlan({
  required Profile profile,
  required Targets targets,
  required DayContext day,
  required List<Dish> dishes,
  int dayIndex = 0,
  MealStructure? forcedStructure,
  /// Plats imposés par le coach pour certains créneaux.
  Map<Slot, List<String>> pinned = const {},
}) {
  final notes = <String>[];
  final advice = suggestMealStructure(profile, day);
  final structure = forcedStructure ?? advice.structure;
  final slots = slotsFor(structure, fasting: day.fasting);
  final compatible = dishes.where((d) => isCompatible(d, profile)).toList();
  final used = <String>{};
  final meals = <PlannedMeal>[];

  // Un snack ne dépasse pas 1,6 fois sa portion de base : le surplus va aux repas principaux.
  final chosen = <(Slot, Dish, double)>[];
  for (var n = 0; n < slots.length; n++) {
    final (slot, share) = slots[n];
    var candidates = compatible.where((d) => d.slots.contains(slot) && !used.contains(d.id)).toList();
    final pins = pinned[slot];
    if (pins != null && pins.isNotEmpty) {
      final pinnedDishes = compatible.where((d) => pins.contains(d.id) && !used.contains(d.id)).toList();
      if (pinnedDishes.isNotEmpty) candidates = pinnedDishes;
    }
    // Au shour on accepte les plats de petit-déjeuner, au ftour les plats principaux.
    if (candidates.isEmpty && slot == Slot.shour) {
      candidates = compatible.where((d) => d.slots.contains(Slot.petitDej) && !used.contains(d.id)).toList();
    }
    if (candidates.isEmpty && slot == Slot.ftour) {
      candidates = compatible.where((d) => d.slots.contains(Slot.dejeuner) && !used.contains(d.id)).toList();
    }
    if (candidates.isEmpty) {
      notes.add(tr('Aucun plat compatible pour : ${slot.label}. Le coach doit en ajouter un.'));
      continue;
    }
    // Les plats du coach passent en premier, puis rotation selon le jour.
    candidates.sort((a, b) => (b.custom ? 1 : 0) - (a.custom ? 1 : 0));
    final dish = candidates[(dayIndex * 3 + n * 7) % candidates.length];
    used.add(dish.id);
    chosen.add((slot, dish, targets.kcal * share));
  }
  var surplus = 0.0;
  final capped = <double>[];
  for (final (slot, dish, kcal) in chosen) {
    final max = slot == Slot.snack ? dish.macros.kcal * 1.6 : double.infinity;
    capped.add(kcal > max ? max : kcal);
    surplus += kcal > max ? kcal - max : 0;
  }
  final mainTotal = [for (var i = 0; i < chosen.length; i++) if (chosen[i].$1 != Slot.snack) capped[i]].fold(0.0, (a, b) => a + b);
  for (var i = 0; i < chosen.length; i++) {
    final (slot, dish, _) = chosen[i];
    var kcal = capped[i];
    if (slot != Slot.snack && mainTotal > 0) kcal += surplus * kcal / mainTotal;
    meals.add(PlannedMeal(slot, dish, applyFoodSwaps(scaleDish(dish, kcal), profile.foodSwaps, profile), kcal.round()));
  }
  final active = [
    for (final e in profile.foodSwaps.entries)
      if (e.key != e.value && foodById[e.key] != null && foodById[e.value] != null) '${foodById[e.key]!.name} → ${foodById[e.value]!.name}',
  ];
  if (active.isNotEmpty) notes.add(tr('Alternatives choisies : ${active.join(', ')}.'));

  if (profile.has(Condition.reflux)) notes.add(tr('Reflux : dîner léger, au moins 3 h avant le coucher.'));
  if (day.fasting) notes.add(tr('Jeûne : boire régulièrement entre le ftour et le shour.'));
  final total = meals.fold(Macros.zero, (m, e) => m + e.macros);
  if (total.saltG > targets.saltG) {
    notes.add(tr('Sel estimé ${total.saltG.toStringAsFixed(1)} g : au-dessus de l\'objectif (${targets.saltG} g). Saler moins à la cuisson.'));
  }
  return DayPlan(structure, meals, notes);
}
