import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/foods.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/planner.dart';
import 'package:coach212/core/shopping.dart';
import 'package:coach212/ui/client/shopping_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('quantités cumulées, poids cru, unités d\'achat et rayons', () {
    final list = buildShoppingList([
      [const Ingredient('poulet_blanc', 150), const Ingredient('oeuf', 110), const Ingredient('tomate', 200), const Ingredient('sel', 2)],
      [const Ingredient('poulet_blanc', 150), const Ingredient('oeuf', 55), const Ingredient('yaourt_nature', 220), const Ingredient('lait_demi', 1200)],
    ], days: 2);
    final byId = {for (final i in list.items) i.food.id: i};
    expect(byId.containsKey('sel'), isFalse);
    expect(list.pantry.map((f) => f.id), ['sel']);
    expect(list.mealCount, 2);

    final poulet = byId['poulet_blanc']!;
    expect(poulet.grams, 300);
    expect(poulet.meals, 2);
    expect(poulet.raw, isTrue);
    expect(poulet.quantity, '450 g'); // 300 g cuit ≈ 405 g cru, arrondi à 50 g.
    expect(poulet.aisle, Aisle.viandes);

    expect(byId['oeuf']!.quantity, '3 œufs');
    expect(byId['yaourt_nature']!.quantity, '2 pots');
    expect(byId['lait_demi']!.quantity, '1,2 L');
    expect(byId['tomate']!.quantity, '200 g');
    expect(byId['tomate']!.aisle, Aisle.legumes);

    // Rayons dans l'ordre du marché.
    expect(list.byAisle.keys.toList(), [Aisle.legumes, Aisle.viandes, Aisle.oeufsLaitages]);
  });

  test('arrondis des poids', () {
    expect(fmtBuyWeight(42), '50 g');
    expect(fmtBuyWeight(120), '150 g');
    expect(fmtBuyWeight(1440), '1,5 kg');
    expect(fmtBuyWeight(2000), '2 kg');
    expect(fmtBuyWeight(300, liquid: true), '300 ml');
  });

  test('le supermarché coûte plus cher pour le frais, pas pour l\'épicerie', () {
    final list = buildShoppingList([
      [const Ingredient('tomate', 1000), const Ingredient('riz_cru', 1000)],
    ]);
    final tomate = list.items.firstWhere((i) => i.food.id == 'tomate');
    final riz = list.items.firstWhere((i) => i.food.id == 'riz_cru');
    expect(tomate.cost(ShopPlace.supermarche), greaterThan(tomate.cost(ShopPlace.souk)));
    expect(riz.cost(ShopPlace.supermarche), riz.cost(ShopPlace.souk));
    expect(list.total(ShopPlace.souk, skip: {'tomate'}), riz.cost(ShopPlace.souk));
  });

  test('texte à partager : rayons, articles non cochés et budget', () {
    final list = buildShoppingList([
      [const Ingredient('tomate', 500), const Ingredient('oeuf', 330)],
    ], days: 3);
    final text = list.shareText(ShopPlace.souk, skip: {'tomate'});
    expect(text, contains('Liste de courses Coach212 (3 jours)'));
    expect(text, contains('- Œuf entier : 6 œufs'));
    expect(text, isNot(contains('Tomate')));
    expect(text, contains('Budget estimé (Souk et hanout)'));
  });

  test('chaque aliment de la base a un rayon cohérent et une quantité lisible', () {
    for (final f in foods) {
      if (pantryFoods.contains(f.id)) continue;
      final item = buildShoppingList([
        [Ingredient(f.id, 180)],
      ]).items.single;
      expect(item.quantity, isNotEmpty, reason: f.id);
    }
  });

  test('période : jusqu\'à dimanche compte le jour même', () {
    expect(ShoppingPeriod.untilSunday.daysFrom(DateTime(2026, 12, 4)), 3); // vendredi → dimanche
    expect(ShoppingPeriod.untilSunday.daysFrom(DateTime(2026, 12, 6)), 1);
    expect(ShoppingPeriod.untilSunday.daysFrom(DateTime(2026, 11, 30)), 7);
  });

  test('une semaine de plan donne une liste réaliste', () {
    final p = Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32;
    final meals = <List<Ingredient>>[
      for (var day = 0; day < 7; day++)
        for (final m in buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day).meals)
          m.ingredients,
    ];
    final list = buildShoppingList(meals);
    expect(list.items.length, greaterThan(10));
    expect(list.total(ShopPlace.souk), inInclusiveRange(150, 1500));
  });

  testWidgets('écran liste de courses : période, cocher, souk / supermarché', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await tester.tap(find.byTooltip('Liste de courses'));
    await tester.pumpAndSettle();
    expect(find.byType(ShoppingPage), findsOneWidget);
    expect(find.textContaining('Budget estimé'), findsOneWidget);
    expect(find.textContaining('sur 7 jours'), findsOneWidget);

    await tester.tap(find.text('3 jours'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sur 3 jours'), findsOneWidget);

    final first = find.byType(CheckboxListTile).first;
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Reste à acheter'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.startsWith('coach212_courses_2')), isNotEmpty);

    await tester.tap(find.text('Supermarché'));
    await tester.pumpAndSettle();
    expect(prefs.getString(kShopPlacePref), 'supermarche');
    expect(tester.takeException(), isNull);
  });
}
