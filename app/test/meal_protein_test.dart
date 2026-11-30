import 'package:coach212/core/ai_coach.dart';
import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/planner.dart';
import 'package:flutter_test/flutter_test.dart';

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 85, activity: ActivityLevel.modere, goal: Goal.perteGras);

void main() {
  group('repas ajustés aux protéines', () {
    test('un plat suit les protéines visées sans changer les calories', () {
      final d = starterDishes.firstWhere((d) => d.ingredients.any((i) => i.foodId == 'poulet_blanc'));
      final kcal = 700.0;
      final plain = scaleDish(d, kcal).fold(Macros.zero, (m, i) => m + macrosOf(i.food, i.grams));
      final more = fitDish(d, kcal, plain.protein * 1.3).fold(Macros.zero, (m, i) => m + macrosOf(i.food, i.grams));
      expect(more.protein, greaterThan(plain.protein * 1.15));
      expect(more.kcal, closeTo(kcal, kcal * 0.08));
    });

    test('le plan du jour se rapproche des protéines du coach IA', () {
      final p = homme();
      // Cible relevée par le coach IA : 200 g de protéines.
      final t = computeTargets(p, overrides: TargetOverrides(kcal: 2300, proteinG: 200));
      var gapPlain = 0.0, gapFit = 0.0;
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: t, day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        final plainProtein = plan.meals.fold(0.0, (s, m) => s + scaleDish(m.dish, m.targetKcal.toDouble()).fold(0.0, (x, i) => x + macrosOf(i.food, i.grams).protein));
        gapPlain += (plainProtein - 200).abs();
        gapFit += (plan.total.protein - 200).abs();
        expect(plan.total.kcal, closeTo(2300, 2300 * 0.1), reason: 'jour $day');
      }
      expect(gapFit, lessThan(gapPlain * 0.6));
    });
  });

  group('ajouts du coach IA', () {
    const yaourt = AiAddition(foodId: 'yaourt_grec', grams: 200, slot: 'snack', nutrient: 'proteines', reason: 'Protéines du soir');
    const orange = AiAddition(foodId: 'orange', grams: 150, slot: 'petitDej', nutrient: 'vitamineC', reason: '');

    test('placés dans leur repas, calories du repas gardées', () {
      final p = homme();
      final t = computeTargets(p);
      final plan = buildDayPlan(profile: p, targets: t, day: DayContext(mode: DayMode.bureau), dishes: starterDishes, additions: [yaourt, orange]);
      final snack = plan.meals.firstWhere((m) => m.slot == Slot.snack);
      final added = snack.ingredients.where((i) => i.aiReason != null).single;
      expect([added.foodId, added.grams, added.aiReason], ['yaourt_grec', 200, 'Protéines du soir']);
      expect(snack.macros.kcal, closeTo(snack.targetKcal, snack.targetKcal * 0.15));
      final bf = plan.meals.firstWhere((m) => m.slot == Slot.petitDej);
      expect(bf.ingredients.where((i) => i.aiReason != null).single.aiReason, 'Pour tes vitamine C');
      expect(plan.total.kcal, closeTo(t.kcal, t.kcal * 0.1));
      expect(plan.notes.any((n) => n.contains('Ajouts du coach IA : 200 g Yaourt')), isTrue);
      // Changer de plat garde l'ajout.
      final other = starterDishes.firstWhere((d) => d.slots.contains(Slot.snack) && d.id != snack.dish.id);
      expect(snack.withDish(other, p).ingredients.any((i) => i.foodId == 'yaourt_grec' && i.aiReason != null), isTrue);
    });

    test('jamais un aliment incompatible ; pendant le jeûne, au ftour ou au shour', () {
      final p = homme()..allergies = [Allergen.lactose];
      final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, additions: [yaourt, orange]);
      expect(plan.meals.expand((m) => m.ingredients).where((i) => i.aiReason != null).map((i) => i.foodId), ['orange']);
      final fasting = DayContext(mode: DayMode.bureau, fasting: true);
      final f = buildDayPlan(profile: homme(), targets: computeTargets(homme(), day: fasting), day: fasting, dishes: starterDishes, additions: [orange]);
      expect(f.meals.firstWhere((m) => m.ingredients.any((i) => i.aiReason != null)).slot, Slot.shour);
    });

    test('l\'historique du coach IA décrit les ajouts', () {
      final b = AiTargets.fromJson({'kcal': 2300, 'proteinG': 170, 'fatG': 70, 'carbsG': 245, 'additions': [
        {'foodId': 'orange', 'grams': 150, 'slot': 'petitDej', 'nutrient': 'vitamineC'},
      ]});
      final a = AiTargets.fromJson({'kcal': 2300, 'proteinG': 185, 'fatG': 70, 'carbsG': 230, 'additions': [
        {'foodId': 'yaourt_grec', 'grams': 200, 'slot': 'snack', 'nutrient': 'proteines'},
      ]});
      expect(aiChanges(b, a), [
        'Protéines : 170 → 185 g (+15)',
        'Glucides : 245 → 230 g (−15)',
        'Ajout : 200 g Yaourt type grec / skyr (snack, protéines)',
        'Retiré : 150 g Orange (petit-déjeuner, vitamine C)',
      ]);
    });
  });
}
