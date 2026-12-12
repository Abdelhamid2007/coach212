import 'dart:io';

import 'package:coach212/core/foods.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/plate.dart';
import 'package:coach212/core/prices.dart';
import 'package:coach212/core/supplements.dart';
import 'package:coach212/ui/client/plate_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chaque aliment a son image, son rayon et ses micronutriments', () {
    for (final f in foods) {
      expect(foodLooks.containsKey(f.id), isTrue, reason: f.id);
      expect(File(foodImageAsset(f.id)).existsSync(), isTrue, reason: f.id);
      final m = microsOf(f.id, 100);
      expect(m.length, Micro.values.length);
    }
    // Valeurs repères : épinards riches en magnésium, kiwi en vitamine C, sardines en vitamine D.
    expect(microsOf('epinards', 100)[Micro.magnesium], greaterThan(50));
    expect(microsOf('kiwi', 100)[Micro.vitC], greaterThan(80));
    expect(microsOf('sardine', 100)[Micro.vitD], greaterThan(3));
    expect(microsOf('lentilles_crues', 50)[Micro.fibres], closeTo(5.5, 0.01));
  });

  test('repères de micronutriments selon le profil', () {
    final man = Profile()..sex = Sex.homme..age = 30;
    final woman = Profile()..sex = Sex.femme..age = 30;
    expect(microTargets(man)[Micro.fer], 11);
    expect(microTargets(woman)[Micro.fer], 16);
    expect(microTargets(man)[Micro.magnesium], 420);
    expect(microTargets(woman)[Micro.magnesium], 360);
  });

  test('assiettes : lecture, écriture, totaux et nom pour le journal', () {
    final raw = writePlates({0: const [PlateItem('poulet_blanc', 150), PlateItem('riz_cru', 70)], 1: const []});
    expect(raw.keys, ['0']);
    final back = readPlates({...raw, '2': [{'f': 'inconnu', 'g': 10}, {'f': 'tomate', 'g': -1}], 'x': []});
    expect(back[0]!.map((i) => i.foodId), ['poulet_blanc', 'riz_cru']);
    expect(back[2], isEmpty);
    final m = plateMacros(back[0]!);
    expect(m.protein, closeTo(31 * 1.5 + 7 * 0.7, 0.01));
    expect(plateLogName(back[0]!), 'Mon assiette : Riz blanc, Blanc de poulet');
    expect(plateCostDh(back[0]!, 'Casablanca'), closeTo((95 * 0.15 + 16 * 0.07) * 1.1, 0.01));
  });

  test('objectifs par repas : part des objectifs du jour et du budget', () {
    final t = Targets(kcal: 2000, proteinG: 150, fatG: 60, carbsG: 215, waterMl: 2500, saltG: 5, steps: 8000, tdee: 2400, notes: const []);
    final goals = mealGoals(t, [(Slot.petitDej, 0.25), (Slot.dejeuner, 0.5), (Slot.diner, 0.25)], dailyBudgetDh: 40);
    expect(goals[1].kcal, 1000);
    expect(goals[1].protein, 75);
    expect(goals[1].budgetDh, 20);
    expect(goals.fold(0.0, (s, g) => s + g.kcal), 2000);
  });

  test('idées pour compléter : protéines pas chères avec un budget, légumes, rien quand c\'est plein', () {
    const goal = MealGoal(Slot.dejeuner, 0.4, 800, 50, 80, 25, 20);
    final p = Profile()..foodBudgetDh = 50;
    final ideas = plateIdeas(const [PlateItem('riz_cru', 70)], goal, p);
    expect(ideas, isNotEmpty);
    final first = foodById[ideas.first.foodId]!;
    expect(first.protein * 4, greaterThanOrEqualTo(0.3 * first.kcal));
    // La protéine proposée en premier est parmi les moins chères par gramme de protéines.
    expect((pricePerKgDh[first.id] ?? 50) / first.protein, lessThan(2));
    expect(ideas.any((i) => lookOf(i.foodId).pantry == Pantry.legumes), isTrue);
    // Allergie : jamais proposé.
    final allergic = Profile()..allergies = [Allergen.oeuf, Allergen.poisson];
    for (final i in plateIdeas(const [], goal, allergic)) {
      expect(foodById[i.foodId]!.allergens.intersection({Allergen.oeuf, Allergen.poisson}), isEmpty);
    }
    // Assiette pleine : plus d'idées.
    expect(plateIdeas(const [PlateItem('poulet_blanc', 150), PlateItem('riz_cru', 120), PlateItem('huile_olive', 15), PlateItem('courgette', 150)], goal, p), isEmpty);
    // Snack : pas de viande ni de légumineuses proposées.
    const snack = MealGoal(Slot.snack, 0.15, 300, 25, 30, 10, null);
    for (final i in plateIdeas(const [], snack, Profile())) {
      expect([Pantry.legumineuses, Pantry.legumes].contains(lookOf(i.foodId).pantry), isFalse, reason: i.foodId);
    }
  });

  test('verdict de l\'assiette', () {
    const goal = MealGoal(Slot.dejeuner, 0.4, 700, 45, 80, 22, null);
    expect(MealGauges.verdict(const [], goal).$1, startsWith('Objectif : 700 kcal'));
    expect(MealGauges.verdict(const [PlateItem('riz_cru', 70)], goal).$1, startsWith('Encore'));
    expect(MealGauges.verdict(const [PlateItem('riz_cru', 300)], goal).$1, contains('de trop'));
    final ok = MealGauges.verdict(const [PlateItem('poulet_blanc', 125), PlateItem('riz_cru', 95), PlateItem('huile_olive', 15), PlateItem('courgette', 150)], goal);
    expect(ok.$2, isTrue, reason: ok.$1);
  });

  test('résumé des repas pour l\'onglet Jour et le widget', () {
    final s = dayMealsSummary([(Slot.dejeuner, 700), (Slot.diner, 500)], {'0': [{'f': 'poulet_blanc', 'g': 100}]});
    expect(s[0].$2, 'Blanc de poulet');
    expect(s[0].$3, 165);
    expect(s[1], (Slot.diner, 'à composer', 500));
  });

  test('compléments alimentaires : image, rayon et apports par dose', () {
    for (final s in supplements) {
      expect(foods.any((f) => f.id == s.id), isFalse, reason: '${s.id} : pas dans la base des plats');
      expect(foodById[s.id], isNotNull, reason: s.id);
      expect(lookOf(s.id).pantry, Pantry.complements, reason: s.id);
      expect(lookOf(s.id).portion, s.doseG, reason: s.id);
      expect(File(foodImageAsset(s.id)).existsSync(), isTrue, reason: s.id);
      for (final k in s.micros.keys) {
        expect(Micro.values.map((m) => m.name), contains(k), reason: '${s.id} : $k');
      }
    }
    // Whey : 2 dosettes de 30 g = 48 g de protéines et 236 kcal.
    final whey = plateMacros(const [PlateItem('whey', 60)]);
    expect(whey.protein, closeTo(48, 0.01));
    expect(whey.kcal, closeTo(236, 0.5));
    // Gélules et comprimés : comptés à l'unité, vitamines et minéraux par dose.
    expect(plateAmount('omega3', 2), '2 capsules');
    expect(plateAmount('multivitamines', 1.5), '1 comprimé');
    expect(plateAmount('whey', 30), '30 g');
    expect(plateAmount('riz_cru', 70), '70 g');
    expect(microsOf('vitamine_c', 1)[Micro.vitC], 500);
    expect(microsOf('omega3', 2)[Micro.omega3], 600);
    expect(microsOf('multivitamines', 1.5)[Micro.fer], 14);
    expect(microsOf('psyllium', 5)[Micro.fibres], closeTo(4, 0.01));
    // Les poissons gras apportent aussi des oméga 3.
    expect(microsOf('sardine', 100)[Micro.omega3], greaterThan(1000));
    // Totaux de l'assiette : aliments + compléments.
    final day = plateMicros(const [PlateItem('orange', 150), PlateItem('vitamine_c', 1)]);
    expect(day[Micro.vitC], closeTo(53 * 1.5 + 500, 0.01));
    // Prix par dose et alerte au-delà de la dose conseillée.
    expect(ingredientCostDh('whey', 30), closeTo(10, 0.01));
    expect(supplementById['multivitamines']!.warning(1.5), isNull);
    expect(supplementById['multivitamines']!.warning(3), contains('1 comprimé par jour'));
    // Allergies : whey (lactose), oméga 3 (poisson).
    expect(foodAllowed('whey', Profile()..allergies = [Allergen.lactose]), isFalse);
    expect(foodAllowed('omega3', Profile()..allergies = [Allergen.poisson]), isFalse);
    // Jamais proposés dans les idées pour compléter.
    const goal = MealGoal(Slot.dejeuner, 0.4, 800, 50, 80, 25, null);
    expect(plateIdeas(const [], goal, Profile()).any((i) => isSupplement(i.foodId)), isFalse);
  });
}
