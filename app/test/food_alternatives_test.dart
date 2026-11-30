import 'package:coach212/core/food_alternatives.dart';
import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/foods.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chaque aliment classé existe dans la base', () {
    for (final id in foodGroups.keys) {
      expect(foodById.containsKey(id), isTrue, reason: id);
    }
  });

  test('poulet ↔ bœuf ↔ poisson : quantités recalculées à protéines égales', () {
    final p = Profile();
    final alts = alternativesFor('poulet_blanc', 150, p);
    final ids = alts.map((a) => a.food.id).toList();
    expect(ids, containsAll(['dinde', 'viande_hachee', 'boeuf_maigre', 'merlan', 'thon_naturel', 'oeuf']));
    expect(ids, isNot(contains('khlii')));
    expect(ids.take(2), containsAll(['dinde', 'poulet_cuisse']));
    for (final a in alts) {
      expect(a.macros.protein, closeTo(macrosOf(foodById['poulet_blanc']!, 150).protein, 3.5), reason: a.food.id);
    }
    // Et dans l'autre sens.
    expect(alternativesFor('merlan', 150, p).map((a) => a.food.id), contains('poulet_blanc'));
    expect(alternativesFor('viande_hachee', 120, p).map((a) => a.food.id), contains('poulet_blanc'));
  });

  test('féculents : riz cru → pomme de terre cuite à glucides égaux', () {
    final pdt = alternativesFor('riz_cru', 60, Profile()).firstWhere((a) => a.food.id == 'pomme_terre');
    expect(pdt.grams, closeTo(60 * 79 / 17, 5));
  });

  test('les alternatives respectent allergies et santé', () {
    final p = Profile(allergies: [Allergen.poisson, Allergen.gluten], conditions: [Condition.diabete, Condition.hypertension]);
    final proteins = alternativesFor('poulet_blanc', 150, p).map((a) => a.food.id);
    expect(proteins, isNot(anyElement(isIn(['merlan', 'sardine', 'dorade', 'thon_naturel']))));
    final starches = alternativesFor('riz_complet_cru', 60, p).map((a) => a.food.id);
    expect(starches, isNot(anyElement(isIn(['pain_complet', 'pates_crues', 'riz_cru', 'pomme_terre']))));
    expect(starches, contains('quinoa_cru'));
    final fats = alternativesFor('huile_olive', 10, p).map((a) => a.food.id);
    expect(fats, isNot(contains('olives')));
    final refused = Profile(refusedFoods: ['dinde']);
    expect(alternativesFor('poulet_blanc', 150, refused).map((a) => a.food.id), isNot(contains('dinde')));
  });

  test('pas d\'alternative pour le sel ou les épices', () {
    expect(alternativesFor('sel', 2, Profile()), isEmpty);
    expect(hasAlternatives('epices'), isFalse);
  });

  test('applyFoodSwaps : remplace, garde l\'origine, annule et ignore un choix incompatible', () {
    const ings = [Ingredient('poulet_blanc', 150), Ingredient('riz_cru', 60)];
    final p = Profile();
    final swapped = applyFoodSwaps(ings, {'poulet_blanc': 'viande_hachee'}, p);
    expect(swapped.first.foodId, 'viande_hachee');
    expect(swapped.first.replaces, 'poulet_blanc');
    expect(swapped.first.grams, closeTo(150 * 31 / 26, 5));
    expect(swapped.last.foodId, 'riz_cru');
    // Un second choix (ce repas) part de l'aliment d'origine, pas du remplaçant.
    final again = applyFoodSwaps(swapped, {'poulet_blanc': 'merlan'}, p);
    expect(again.first.foodId, 'merlan');
    expect(again.first.replaces, 'poulet_blanc');
    final back = applyFoodSwaps(swapped, {'poulet_blanc': 'poulet_blanc'}, p);
    expect(back.first.foodId, 'poulet_blanc');
    expect(back.first.grams, 150);
    expect(back.first.replaces, isNull);
    final allergic = Profile(allergies: [Allergen.poisson]);
    expect(applyFoodSwaps(ings, {'poulet_blanc': 'merlan'}, allergic).first.foodId, 'poulet_blanc');
    expect(applyFoodSwaps(ings, {'poulet_blanc': 'riz_cru'}, p).first.foodId, 'poulet_blanc');
  });

  test('le plan applique les alternatives permanentes et garde les calories proches', () {
    final p = Profile();
    final day = DayContext(mode: DayMode.bureau);
    final t = computeTargets(p, day: day);
    var dayIndex = 0;
    while (!buildDayPlan(profile: p, targets: t, day: day, dishes: starterDishes, dayIndex: dayIndex)
        .meals.expand((m) => m.ingredients).any((i) => i.foodId == 'poulet_blanc')) {
      dayIndex++;
    }
    final plain = buildDayPlan(profile: p, targets: t, day: day, dishes: starterDishes, dayIndex: dayIndex);
    final withSwap = Profile.fromJson({...p.toJson(), 'foodSwaps': {'poulet_blanc': 'dinde'}});
    expect(withSwap.foodSwaps, {'poulet_blanc': 'dinde'});
    final plan = buildDayPlan(profile: withSwap, targets: t, day: day, dishes: starterDishes, dayIndex: dayIndex);
    final ings = plan.meals.expand((m) => m.ingredients);
    expect(ings.any((i) => i.foodId == 'poulet_blanc'), isFalse);
    expect(ings.any((i) => i.foodId == 'dinde' && i.replaces == 'poulet_blanc'), isTrue);
    expect(plan.total.protein, closeTo(plain.total.protein, 4));
    expect(plan.notes.join(), contains('Blanc de poulet (cuit) → Escalope de dinde (cuite)'));
    final meal = plan.meals.firstWhere((m) => m.replaced.isNotEmpty);
    expect(meal.logName, contains('au lieu de Blanc de poulet'));
  });
}
