import 'dart:typed_data';

import 'package:coach212/core/food_photo.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/food_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

final assiette = {
  'isFood': true,
  'dish': 'Poulet grillé, riz et salade',
  'items': [
    {'name': 'Blanc de poulet grillé', 'grams': 150, 'isDrink': false, 'kcal': 248, 'proteinG': 46.5, 'carbsG': 0, 'fatG': 5.4, 'confidence': 'moyenne'},
    {'name': 'Riz blanc cuit', 'grams': 180, 'isDrink': false, 'kcal': 234, 'proteinG': 4.9, 'carbsG': 50.4, 'fatG': 0.5, 'confidence': 'moyenne'},
    {'name': 'Jus d\'orange', 'grams': 250, 'isDrink': true, 'kcal': 110, 'proteinG': 1.7, 'carbsG': 26, 'fatG': 0.5, 'confidence': 'faible'},
  ],
  'note': 'L\'huile de cuisson n\'est pas visible.',
};

void main() {
  test('changer la quantité recalcule les calories à proportion', () {
    final a = PhotoAnalysis.fromJson(assiette);
    expect(a.total.kcal.round(), 592);
    a.items[0].grams = 300;
    expect(a.items[0].macros.kcal, 496);
    expect(a.items[0].macros.protein, 93);
    a.items[2].included = false;
    expect(a.total.kcal.round(), 496 + 234);
    expect(a.items[2].unit, 'ml');
  });

  testWidgets('photo : estimation, correction puis ajout au journal', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()
      ..addUser('client1', 'client')
      ..foodPhoto = assiette;
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil'))));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => FoodPhotoPage(client: client, date: DateTime(2026, 11, 30), bytes: Uint8List.fromList([0xff, 0xd8, 0xff]))));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Estimation à vérifier'), findsOneWidget);
    expect(find.textContaining('L\'huile de cuisson'), findsOneWidget);
    expect(find.text('Ajouter au journal · ~592 kcal'), findsOneWidget);

    // Le client pèse son poulet (300 g) et ne garde pas le jus.
    await tester.enterText(find.byKey(const ValueKey('photo-grams-0')), '300');
    await tester.pump();
    expect(find.text('Ajouter au journal · ~840 kcal'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    expect(find.text('Ajouter au journal · ~730 kcal'), findsOneWidget);

    await tester.tap(find.text('Ajouter au journal · ~730 kcal'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final saved = fake.records['client1/food']!.values.map((r) => r['data'] as Map).toList();
    expect(saved, hasLength(2));
    expect(saved[0]['name'], 'Blanc de poulet grillé');
    expect(saved[0]['grams'], 300);
    expect(saved[0]['kcal'], 496);
    expect(saved[0]['photo'], {'unit': 'g', 'confidence': 'moyenne', 'estimated': true});
    expect(find.text('Accueil'), findsOneWidget);
  });

  testWidgets('photo sans aliment : conseil et reprise', (tester) async {
    final fake = FakeBackend()
      ..addUser('client1', 'client')
      ..foodPhoto = {'isFood': false, 'dish': '', 'items': [], 'note': 'Photographie ton assiette de haut.'};
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    await tester.pumpWidget(MaterialApp(home: FoodPhotoPage(client: client, date: DateTime(2026, 11, 30), bytes: Uint8List.fromList([0xff, 0xd8, 0xff]))));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Aucun aliment reconnu sur cette photo.'), findsOneWidget);
    expect(find.text('Photographie ton assiette de haut.'), findsOneWidget);
    expect(find.text('Reprendre une photo'), findsOneWidget);
    expect(find.textContaining('Ajouter au journal'), findsNothing);
  });
}
