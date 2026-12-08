// Génération du plan de repas du jour : filtre santé/allergies puis ajustement des grammages.
import 'package:coach212/l10n/l10n.dart';
import 'food_alternatives.dart';
import 'dishes.dart';
import 'foods.dart';
import 'models.dart';
import 'nutrition.dart';
import 'prices.dart';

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
  PlannedMeal(this.slot, this.dish, this.ingredients, this.targetKcal, {this.targetProteinG = 0, this.additions = const []});
  final Slot slot;
  final Dish dish;
  final List<Ingredient> ingredients;
  final int targetKcal;
  /// Protéines visées pour ce repas (0 = seulement les calories).
  final int targetProteinG;
  /// Ajouts du coach IA placés dans ce repas (gardés si le client change de plat).
  final List<AiAddition> additions;

  /// Le même repas avec un autre plat, ajusté aux mêmes cibles (ajouts du coach IA compris).
  PlannedMeal withDish(Dish d, Profile p) => fitMeal(slot, d, targetKcal.toDouble(), targetProteinG.toDouble(), additions, p);
  Macros get macros => ingredients.fold(Macros.zero, (m, i) => m + macrosOf(i.food, i.grams));

  /// Aliments remplacés par le client dans ce repas.
  List<Ingredient> get replaced => [for (final i in ingredients) if (i.replaces != null) i];

  /// Nom pour le journal : le plat et les alternatives choisies, ex. « Tajine (Dinde au lieu de Blanc de poulet) ».
  /// Gardé en français (le coach le lit aussi) ; traduit à l'affichage.
  String get logName => replaced.isEmpty
      ? dish.nameFr
      : '${dish.nameFr} (${replaced.map((i) => '${i.food.nameFr} au lieu de ${i.replacedFood?.nameFr ?? i.replaces}').join(', ')})';

  PlannedMeal withFoodSwaps(Map<String, String> swaps, Profile p) =>
      swaps.isEmpty ? this : PlannedMeal(slot, dish, applyFoodSwaps(ingredients, swaps, p), targetKcal, targetProteinG: targetProteinG, additions: additions);

  Map<String, dynamic> toJson() => {
        'slot': slot.name, 'dishId': dish.id, 'targetKcal': targetKcal,
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
      };
}

String fmtGrams(double g) => '${g.round()} g';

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

/// Aliment ajouté par le coach IA au plan de repas (plan « targets », champ aiAdditions).
class AiAddition {
  const AiAddition({required this.foodId, required this.grams, required this.slot, this.nutrient = 'proteines', this.reason = ''});
  final String foodId;
  final double grams;
  /// Repas visé : petitDej, dejeuner, diner ou snack.
  final String slot;
  final String nutrient;
  final String reason;

  Food? get food => foodById[foodId];

  static List<AiAddition> listFromJson(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            if (x is Map && x['foodId'] is String && foodById[x['foodId']] != null && x['grams'] is num && (x['grams'] as num) > 0)
              AiAddition(
                foodId: x['foodId'] as String, grams: (x['grams'] as num).toDouble(), slot: '${x['slot'] ?? 'snack'}',
                nutrient: '${x['nutrient'] ?? 'proteines'}', reason: '${x['reason'] ?? ''}',
              ),
      ];

  static const nutrientLabels = {
    'proteines': 'protéines', 'fer': 'fer', 'calcium': 'calcium', 'fibres': 'fibres', 'magnesium': 'magnésium', 'potassium': 'potassium',
    'zinc': 'zinc', 'vitamineD': 'vitamine D', 'vitamineC': 'vitamine C', 'vitamineB12': 'vitamine B12', 'folates': 'folates', 'omega3': 'oméga-3', 'iode': 'iode',
  };
  String get nutrientLabel => tr(nutrientLabels[nutrient] ?? nutrient);

  Ingredient get ingredient => Ingredient(foodId, grams, aiReason: reason.isEmpty ? tr('Pour tes $nutrientLabel') : reason);
}

/// Aliment « riche en protéines » : au moins 30 % de ses calories viennent des protéines.
bool _proteinRich(Food f) => f.kcal > 0 && f.protein * 4 >= 0.3 * f.kcal;

/// Ajuste les grammages d'un plat aux calories ET aux protéines visées : les aliments riches en
/// protéines montent (ou baissent) et les autres compensent, pour garder les calories.
List<Ingredient> fitDish(Dish d, double targetKcal, double targetProteinG) {
  final base = scaleDish(d, targetKcal);
  if (targetProteinG <= 0) return base;
  double kcalP = 0, protP = 0, kcalO = 0, protO = 0;
  for (final i in base) {
    final m = macrosOf(i.food, i.grams);
    if (_proteinRich(i.food)) {
      kcalP += m.kcal;
      protP += m.protein;
    } else if (!_fixed(i.foodId)) {
      kcalO += m.kcal;
      protO += m.protein;
    }
  }
  final protein = protP + protO;
  // Assez de protéines (la cible est un minimum), ou rien à ajuster : on garde la simple mise à l'échelle.
  if (protein >= targetProteinG * 0.95 || protP <= 0 || kcalO <= 0) return base;
  // Deux inconnues : a (aliments protéinés) et b (le reste), pour viser protéines et calories.
  //   protP·a + protO·b = cible protéines ; kcalP·a + kcalO·b = kcal (hors sel et bouillon)
  final kcal = kcalP + kcalO;
  final det = protP * kcalO - protO * kcalP;
  var a = det.abs() < 1e-6 ? 1.0 : (targetProteinG * kcalO - protO * kcal) / det;
  a = a.clamp(0.6, 1.8);
  final b = ((kcal - kcalP * a) / kcalO).clamp(0.5, 1.5);
  return [
    for (final i in base)
      _fixed(i.foodId) ? i : Ingredient(i.foodId, _round(i.grams * (_proteinRich(i.food) ? a : b))),
  ];
}

bool _fixed(String foodId) => foodId == 'sel' || foodId == 'bouillon_cube';

/// Repas complet : ajouts du coach IA (compatibles avec la santé du client) puis plat ajusté au reste des cibles.
PlannedMeal fitMeal(Slot slot, Dish d, double targetKcal, double targetProteinG, List<AiAddition> additions, Profile p) {
  final adds = [
    for (final a in additions)
      if (a.food != null && foodIncompatibilities(a.food!, p).isEmpty) a,
  ];
  var kcal = targetKcal, protein = targetProteinG;
  for (final a in adds) {
    final m = macrosOf(a.food!, a.grams);
    kcal -= m.kcal;
    protein -= m.protein;
  }
  // Le plat garde au moins 40 % des calories du repas.
  kcal = kcal < targetKcal * 0.4 ? targetKcal * 0.4 : kcal;
  protein = protein < 0 ? 0 : protein;
  final ingredients = [
    ...applyFoodSwaps(fitDish(d, kcal, targetProteinG > 0 ? protein : 0), p.foodSwaps, p),
    ...applyFoodSwaps([for (final a in adds) a.ingredient], p.foodSwaps, p),
  ];
  return PlannedMeal(slot, d, ingredients, targetKcal.round(), targetProteinG: targetProteinG.round(), additions: adds);
}

/// Créneau du plan où placer un ajout du coach IA (pendant le jeûne : shour et ftour).
Slot? _slotFor(AiAddition a, List<Slot> slots, bool fasting) {
  final wanted = Slot.values.where((s) => s.name == a.slot).firstOrNull ?? Slot.snack;
  final options = fasting
      ? switch (wanted) {
          Slot.petitDej => [Slot.shour, Slot.ftour],
          Slot.snack => [Slot.snack, Slot.ftour, Slot.shour],
          _ => [Slot.ftour, Slot.shour],
        }
      : switch (wanted) {
          Slot.snack => [Slot.snack, Slot.petitDej, Slot.dejeuner, Slot.diner],
          Slot.petitDej => [Slot.petitDej, Slot.snack, Slot.dejeuner],
          _ => [wanted, Slot.dejeuner, Slot.diner],
        };
  for (final s in options) {
    if (slots.contains(s)) return s;
  }
  return slots.isEmpty ? null : slots.first;
}

class DayPlan {
  DayPlan(this.structure, this.meals, this.notes, {this.structureReason = ''});
  final MealStructure structure;
  /// D'où vient le nombre de repas (choix du client, du coach, conseil…).
  final String structureReason;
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
  /// Raison affichée quand la structure est imposée (par défaut : le coach).
  String? forcedReason,
  /// Plats imposés par le coach pour certains créneaux.
  Map<Slot, List<String>> pinned = const {},
  /// Ajouts du coach IA (protéines, micronutriments).
  List<AiAddition> additions = const [],
}) {
  final notes = <String>[];
  final advice = suggestMealStructure(profile, day);
  final structure = forcedStructure ?? advice.structure;
  final structureReason = forcedStructure == null ? advice.reason : (forcedReason ?? tr('Choisi par ton coach.'));
  final slots = slotsFor(structure, fasting: day.fasting);
  final compatible = dishes.where((d) => isCompatible(d, profile)).toList();
  final used = <String>{};
  final meals = <PlannedMeal>[];

  // Budget repas du jour (prix du souk de la ville) : réparti entre les repas comme les calories,
  // ce qui n'est pas dépensé sur un repas reste disponible pour les suivants.
  final limit = profile.dailyFoodBudget?.toDouble();
  final cityFactor = cityPriceFactor(profile.city);
  // Coût du plat déjà ajusté aux calories et aux protéines du repas (les protéines coûtent le plus cher).
  final proteinPerKcal = targets.kcal > 0 ? targets.proteinG / targets.kcal : 0.0;
  double estCost(Dish d, double kcal) => mealCostDh(fitDish(d, kcal, kcal * proteinPerKcal)) * cityFactor;
  var budgetLeft = limit ?? 0.0;
  var shareLeft = slots.fold(0.0, (a, s) => a + s.$2);

  // Un snack ne dépasse pas 1,6 fois sa portion de base : le surplus va aux repas principaux.
  final chosen = <(Slot, Dish, double)>[];
  // Plats possibles pour chaque repas choisi (vide si le coach l'impose), pour tenir le budget.
  final pools = <List<Dish>>[];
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
    final kcal = targets.kcal * share;
    final pinnedSlot = pins != null && pins.isNotEmpty;
    final pool = pinnedSlot ? const <Dish>[] : List<Dish>.of(candidates);
    if (limit != null && !pinnedSlot) {
      // Budget en DH : seulement les plats dont le coût tient dans la part de ce repas
      // (marge de 10 % : les protéines reprises d'un repas à l'autre font monter le coût) ;
      // si aucun ne tient, les deux moins chers.
      final slotBudget = shareLeft > 0 ? budgetLeft * share / shareLeft * 0.9 : 0.0;
      final affordable = candidates.where((d) => estCost(d, kcal) <= slotBudget).toList();
      if (affordable.isNotEmpty) {
        candidates = affordable;
      } else {
        candidates.sort((a, b) => estCost(a, kcal).compareTo(estCost(b, kcal)));
        candidates = candidates.take(2).toList();
      }
    } else if (profile.budget && candidates.length > 2 && !pinnedSlot) {
      // Ancien réglage « Petit budget » : on garde la moitié la moins chère (à calories égales), plats du coach compris.
      candidates.sort((a, b) => dishCostPer500Kcal(a).compareTo(dishCostPer500Kcal(b)));
      candidates = candidates.take((candidates.length / 2).ceil().clamp(2, candidates.length)).toList();
    }
    final dish = candidates[(dayIndex * 3 + n * 7) % candidates.length];
    used.add(dish.id);
    chosen.add((slot, dish, kcal));
    pools.add(pool);
    budgetLeft -= estCost(dish, kcal);
    shareLeft -= share;
  }
  // Grammages de chaque repas : calories (snacks plafonnés), protéines et ajouts du coach IA.
  List<PlannedMeal> fitAll() {
    var surplus = 0.0;
    final capped = <double>[];
    for (final (slot, dish, kcal) in chosen) {
      final max = slot == Slot.snack ? dish.macros.kcal * 1.6 : double.infinity;
      capped.add(kcal > max ? max : kcal);
      surplus += kcal > max ? kcal - max : 0;
    }
    final mainTotal = [for (var i = 0; i < chosen.length; i++) if (chosen[i].$1 != Slot.snack) capped[i]].fold(0.0, (a, b) => a + b);
    final kcals = <double>[];
    for (var i = 0; i < chosen.length; i++) {
      var kcal = capped[i];
      if (chosen[i].$1 != Slot.snack && mainTotal > 0) kcal += surplus * kcal / mainTotal;
      kcals.add(kcal);
    }
    // Ajouts du coach IA : chacun dans son repas (le premier des repas possibles s'il en manque un).
    final chosenSlots = [for (final c in chosen) c.$1];
    final addsBySlot = <Slot, List<AiAddition>>{};
    for (final a in additions) {
      final s = _slotFor(a, chosenSlots, day.fasting);
      if (s != null) (addsBySlot[s] ??= []).add(a);
    }
    // Les protéines du jour sont réparties comme les calories.
    final totalKcal = kcals.fold(0.0, (a, b) => a + b);
    final proteins = [for (final k in kcals) totalKcal > 0 ? targets.proteinG * k / totalKcal : 0.0];
    List<AiAddition> addsAt(int i) => chosenSlots.indexOf(chosen[i].$1) == i ? addsBySlot[chosen[i].$1] ?? const <AiAddition>[] : const <AiAddition>[];
    final fitted = [for (var i = 0; i < chosen.length; i++) fitMeal(chosen[i].$1, chosen[i].$2, kcals[i], proteins[i], addsAt(i), profile)];
    // Un repas sans aliment protéiné (ex. fruit et noix) n'atteint pas sa part : les repas qui le peuvent la reprennent.
    for (var round = 0; round < 2; round++) {
      var missing = 0.0;
      final receivers = <int>[];
      for (var i = 0; i < fitted.length; i++) {
        final got = fitted[i].macros.protein;
        if (got < proteins[i] * 0.9) {
          missing += proteins[i] - got;
          proteins[i] = got;
        } else if (chosen[i].$1 != Slot.snack) {
          receivers.add(i);
        }
      }
      if (missing < 5 || receivers.isEmpty) break;
      final room = receivers.fold(0.0, (a, i) => a + kcals[i]);
      for (final i in receivers) {
        proteins[i] += missing * kcals[i] / room;
        fitted[i] = fitMeal(chosen[i].$1, chosen[i].$2, kcals[i], proteins[i], addsAt(i), profile);
      }
    }
    return fitted;
  }

  var fitted = fitAll();
  // Budget dépassé après l'ajustement des protéines : le repas le plus cher passe à un plat moins cher.
  if (limit != null) {
    final tried = <int>{};
    for (var round = 0; round < 4; round++) {
      final costs = [for (final m in fitted) mealCostInCity(m.ingredients, profile.city)];
      if (costs.fold(0.0, (a, b) => a + b) <= limit * 1.03) break;
      var worst = -1;
      for (var i = 0; i < costs.length; i++) {
        if (!tried.contains(i) && pools[i].isNotEmpty && (worst < 0 || costs[i] > costs[worst])) worst = i;
      }
      if (worst < 0) break;
      tried.add(worst);
      final (slot, dish, kcal) = chosen[worst];
      final options = pools[worst].where((d) => d.id == dish.id || !used.contains(d.id)).toList()
        ..sort((a, b) => estCost(a, kcal).compareTo(estCost(b, kcal)));
      if (options.isEmpty || options.first.id == dish.id) continue;
      used
        ..remove(dish.id)
        ..add(options.first.id);
      chosen[worst] = (slot, options.first, kcal);
      fitted = fitAll();
    }
    fitted = cheaperIngredients(fitted, limit, profile, notes);
  }
  meals.addAll(fitted);
  if (additions.isNotEmpty) {
    notes.add(tr('Ajouts du coach IA : ${additions.map((a) => '${fmtGrams(a.grams)} ${a.food?.name ?? a.foodId} (${a.nutrientLabel})').join(', ')}.'));
  }
  final active = [
    for (final e in profile.foodSwaps.entries)
      if (e.key != e.value && foodById[e.key] != null && foodById[e.value] != null) '${foodById[e.key]!.name} → ${foodById[e.value]!.name}',
  ];
  if (active.isNotEmpty) notes.add(tr('Alternatives choisies : ${active.join(', ')}.'));

  if (limit != null) {
    final cost = meals.fold(0.0, (a, m) => a + mealCostInCity(m.ingredients, profile.city));
    if (cost > limit * 1.1) {
      notes.add(tr('Budget serré : en gardant tes protéines, le plan le moins cher coûte environ ${fmtDh(cost)} à ${profile.city} (ton budget : ${fmtDh(limit)}).'));
    }
  }
  if (profile.has(Condition.reflux)) notes.add(tr('Reflux : dîner léger, au moins 3 h avant le coucher.'));
  if (day.fasting) notes.add(tr('Jeûne : boire régulièrement entre le ftour et le shour.'));
  final total = meals.fold(Macros.zero, (m, e) => m + e.macros);
  if (total.saltG > targets.saltG) {
    notes.add(tr('Sel estimé ${total.saltG.toStringAsFixed(1)} g : au-dessus de l\'objectif (${targets.saltG} g). Saler moins à la cuisson.'));
  }
  return DayPlan(structure, meals, notes, structureReason: structureReason);
}

/// Budget encore dépassé avec les plats les moins chers : les sources de protéines chères passent à un
/// équivalent moins cher (blanc de poulet → cuisse, sardine, œufs…) à protéines égales. Si le remplaçant
/// apporte plus de calories, les féculents et matières grasses du repas baissent d'autant : calories et
/// protéines du jour restent les mêmes. Les choix du client et les ajouts du coach IA sont gardés.
List<PlannedMeal> cheaperIngredients(List<PlannedMeal> meals, double limit, Profile profile, List<String> notes) {
  final factor = cityPriceFactor(profile.city);
  final out = [...meals];
  final done = <String>[];
  double total() => out.fold(0.0, (a, m) => a + mealCostDh(m.ingredients) * factor);
  // Seuls les féculents et les matières grasses baissent pour compenser (les légumes restent).
  bool flexible(Ingredient i) =>
      i.aiReason == null && i.replaces == null && const {FoodGroup.feculents, FoodGroup.grasses}.contains(foodGroups[i.foodId]);

  /// Le repas avec l'aliment n° [ii] remplacé, calories ramenées à celles d'avant (null si impossible).
  List<Ingredient>? swapped(List<Ingredient> ings, int ii, FoodAlternative a) {
    final rest = [for (var k = 0; k < ings.length; k++) if (k != ii && flexible(ings[k])) macrosOf(ings[k].food, ings[k].grams).kcal].fold(0.0, (x, y) => x + y);
    final extra = a.kcalDelta;
    // Au plus la moitié des féculents et matières grasses enlevée ; une baisse de calories reste telle quelle.
    if (extra > 0 && (rest <= 0 || extra > rest * 0.5)) return null;
    final k = extra > 0 ? (rest - extra) / rest : 1.0;
    return [
      for (var n = 0; n < ings.length; n++)
        n == ii
            ? Ingredient(a.food.id, a.grams, replaces: ings[n].foodId, originalGrams: ings[n].grams)
            : flexible(ings[n]) && k < 1
                ? Ingredient(ings[n].foodId, _round(ings[n].grams * k))
                : ings[n],
    ];
  }

  for (var round = 0; round < 20 && total() > limit * 1.03; round++) {
    // Le remplacement qui fait gagner le plus.
    var best = 0.0;
    (int, List<Ingredient>, Ingredient)? pick;
    for (var mi = 0; mi < out.length; mi++) {
      final ings = out[mi].ingredients;
      final before = mealCostDh(ings);
      for (var ii = 0; ii < ings.length; ii++) {
        final i = ings[ii];
        // Seules les sources de protéines (le poste le plus cher) changent : le plat garde sa base.
        if (i.replaces != null || i.aiReason != null || foodGroups[i.foodId] != FoodGroup.proteines) continue;
        for (final a in alternativesFor(i.foodId, i.grams, profile)) {
          if (!a.sameGroup || a.key != KeyNutrient.proteines) continue;
          final next = swapped(ings, ii, a);
          if (next == null) continue;
          final saving = before - mealCostDh(next);
          if (saving > best && saving >= ingredientCostDh(i.foodId, i.grams) * 0.08) {
            best = saving;
            pick = (mi, next, next[ii]);
          }
        }
      }
    }
    if (pick == null) break;
    final (mi, next, ing) = pick;
    final m = out[mi];
    out[mi] = PlannedMeal(m.slot, m.dish, next, m.targetKcal, targetProteinG: m.targetProteinG, additions: m.additions);
    done.add('${ing.replacedFood!.name} → ${ing.food.name}');
  }
  if (done.isNotEmpty) notes.add(tr('Pour ton budget : ${done.toSet().join(', ')}.'));
  return out;
}
