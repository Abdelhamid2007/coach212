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

  test('affichage des prix', () {
    expect(fmtDh(4.5), '4,5 DH');
    expect(fmtDh(5), '5 DH');
    expect(fmtDh(23.4), '23 DH');
  });

  testWidgets('recette pas à pas et petit budget depuis l\'onglet Repas', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    final sw = find.byKey(const Key('budget-switch'));
    await tester.ensureVisible(sw);
    await tester.pumpAndSettle();
    await tester.tap(sw);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['budget'], true);

    final btn = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('recipe_')).first;
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(find.text('Étapes'), findsOneWidget);
    expect(find.byKey(const Key('recipe-cost')), findsOneWidget);
  });
}
