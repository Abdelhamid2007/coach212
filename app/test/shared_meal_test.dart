import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/shared_meals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('portion et pain changent l\'estimation', () {
    final tajine = sharedMeals.firstWhere((m) => m.id == 'tajine_poulet');
    expect(sharedMealMacros(tajine, PortionSize.medium, 0).kcal, tajine.macros.kcal);
    expect(sharedMealMacros(tajine, PortionSize.medium, 2).kcal, tajine.macros.kcal + 2 * breadPiece.kcal);
    expect(sharedMealMacros(tajine, PortionSize.large, 0).kcal, closeTo(tajine.macros.kcal * 1.4, 0.01));
    // Chaque plat a des macros cohérentes avec ses calories (4/4/9, à 20 % près).
    for (final m in sharedMeals) {
      final Macros x = m.macros;
      final fromMacros = x.protein * 4 + x.carbs * 4 + x.fat * 9;
      expect((fromMacros - x.kcal).abs() / x.kcal, lessThan(0.2), reason: m.id);
    }
  });

  testWidgets('le client note un tajine en famille avec 2 morceaux de pain', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await tester.scrollUntilVisible(find.text('Plat partagé ou dehors'), 300, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Plat partagé ou dehors');
    await tester.tap(find.byKey(const ValueKey('shared_tajine_poulet')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Plus de pain'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byTooltip('Plus de pain'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('bread-count'))).data, '2');
    await tester.scrollUntilVisible(find.text('Ajouter au journal'), 200, scrollable: find.byType(Scrollable).last);
    await tapText(tester, 'Ajouter au journal');
    final entry = fake.records['client1/food']!.values.single['data'] as Map;
    expect(entry['kcal'], 430 + 2 * 160);
    expect(entry['name'], contains('+ 2 pain'));
    expect((entry['photo'] as Map)['shared'], 'tajine_poulet');
  });
}
