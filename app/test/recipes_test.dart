import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/foods.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/planner.dart';
import 'package:coach212/core/prices.dart';
import 'package:coach212/core/recipes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('chaque aliment a un prix, chaque plat une recette et un coût raisonnable', () {
    for (final f in foods) {
      expect(pricePerKgDh.containsKey(f.id), isTrue, reason: f.id);
    }
    for (final d in starterDishes) {
      final r = recipeFor(d);
      expect(r.stepsFr, isNotEmpty, reason: d.id);
      final cost = mealCostDh(d.ingredients);
      expect(cost, inInclusiveRange(1, 60), reason: '${d.id} : $cost DH');
    }
  });

  test('petit budget : le plan de la semaine coûte moins cher', () {
    final p = Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32;
    double week(Profile p) {
      var s = 0.0;
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        s += plan.meals.fold(0.0, (a, m) => a + mealCostDh(m.ingredients));
      }
      return s;
    }
    final normal = week(p);
    final cheap = week(Profile.fromJson({...p.toJson(), 'budget': true}));
    expect(cheap, lessThan(normal * 0.9));
  });

  group('budget repas par jour', () {
    double dayCost(Profile p, int day) {
      final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
      return plan.meals.fold(0.0, (a, m) => a + mealCostInCity(m.ingredients, p.city));
    }

    Profile client({int? budget, String city = 'Casablanca'}) => Profile()
      ..sex = Sex.homme
      ..weightKg = 85
      ..heightCm = 178
      ..age = 32
      ..city = city
      ..foodBudgetDh = budget;

    test('le plan reste dans le budget choisi (prix de la ville)', () {
      for (final budget in [30, 50, 80]) {
        for (var day = 0; day < 7; day++) {
          expect(dayCost(client(budget: budget), day), lessThanOrEqualTo(budget * 1.1), reason: '$budget DH, jour $day');
        }
      }
    });

    test('un budget plus petit donne un plan moins cher, sans changer les calories', () {
      var small = 0.0, free = 0.0;
      for (var day = 0; day < 7; day++) {
        small += dayCost(client(budget: 30), day);
        free += dayCost(client(budget: 0), day);
        final p = client(budget: 30);
        final kcal = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day).total.kcal;
        expect(kcal, closeTo(computeTargets(p).kcal, computeTargets(p).kcal * 0.15));
      }
      expect(small, lessThan(free * 0.7));
    });

    test('pas de limite ou pas renseigné : même plan qu\'avant', () {
      for (var day = 0; day < 7; day++) {
        expect(dayCost(client(budget: 0), day), dayCost(client(), day));
      }
    });

    test('reflux, sans lactose, beaucoup de protéines : protéines moins chères, mêmes protéines et calories', () {
      final p = client(budget: 30)
        ..goal = Goal.priseMuscle
        ..weightKg = 80
        ..heightCm = 180
        ..age = 35
        ..conditions = [Condition.reflux]
        ..allergies = [Allergen.lactose];
      final free = Profile.fromJson({...p.toJson(), 'foodBudgetDh': 0});
      final t = computeTargets(p);
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: t, day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        final cost = plan.meals.fold(0.0, (a, m) => a + mealCostInCity(m.ingredients, p.city));
        expect(cost, lessThanOrEqualTo(30 * 1.1), reason: 'jour $day : $cost DH');
        expect(cost, lessThan(dayCost(free, day)));
        expect(plan.total.protein, greaterThanOrEqualTo(t.proteinG * 0.9), reason: 'jour $day');
        expect(plan.total.kcal, closeTo(t.kcal, t.kcal * 0.1), reason: 'jour $day');
        expect(plan.notes.any((n) => n.startsWith('Pour ton budget')), isTrue);
      }
    });

    test('budget impossible : plats les moins chers et note', () {
      final p = client(budget: 5);
      final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes);
      expect(plan.notes.any((n) => n.startsWith('Budget serré')), isTrue);
    });

    test('prix selon la ville et sauvegarde du profil', () {
      expect(cityPriceFactor('Casablanca'), greaterThan(cityPriceFactor('Béni Mellal')));
      expect(cityPriceFactor('Paris'), greaterThan(2));
      expect(cityPriceFactor('Ville inconnue'), 1);
      expect(Profile.fromJson(client(budget: 45).toJson()).foodBudgetDh, 45);
      expect(Profile.fromJson(client(budget: 0).toJson()).dailyFoodBudget, isNull);
      expect(Profile.fromJson(client().toJson()).foodBudgetDh, isNull);
    });
  });

  test('affichage des prix', () {
    expect(fmtDh(4.5), '4,5 DH');
    expect(fmtDh(5), '5 DH');
    expect(fmtDh(23.4), '23 DH');
  });

  testWidgets('budget repas depuis l\'onglet Repas, puis recette pas à pas', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    final tile = find.byKey(const Key('budget-tile'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-budget-50')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-budget-save')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['foodBudgetDh'], 50);
    expect(find.textContaining('sur 50 DH par jour'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('plate-idea')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plate-idea')));
    await tester.pumpAndSettle();
    final btn = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('recipe_')).first;
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(find.text('Étapes'), findsOneWidget);
    expect(find.byKey(const Key('recipe-cost')), findsOneWidget);
  });

  testWidgets('client déjà inscrit : carte « budget repas » sur Jour, sans bloquer', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    final card = find.byKey(const Key('food-budget-ask'));
    await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    expect(card, findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('food-budget-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('food-budget-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-budget-custom')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('food-budget-amount')), '65');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('food-budget-save')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['foodBudgetDh'], 65);
    expect(find.byKey(const Key('food-budget-ask')), findsNothing);
  });
}
