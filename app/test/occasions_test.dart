import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/occasions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  final p = Profile()..sex = Sex.femme..weightKg = 70..heightCm = 165..age = 30;
  final base = computeTargets(p, day: DayContext(mode: DayMode.bureau));

  test('jour de fête : plus de calories sur la journée, repas du plan allégés, protéines gardées', () {
    final day = occasionDayTargets(base, p, today: Occasion.mariage);
    expect(day.kcal, base.kcal + 450);
    expect(day.proteinG, base.proteinG);
    final plan = occasionPlanTargets(day, Occasion.mariage, p);
    expect(plan.kcal, day.kcal - 900);
    expect(plan.proteinG, base.proteinG);
  });

  test('lendemain : 200 kcal de moins, jamais sous le plancher', () {
    expect(occasionDayTargets(base, p, yesterday: Occasion.aid).kcal, base.kcal - occasionNextDayCut);
    final low = Targets(kcal: 1250, proteinG: 100, fatG: 40, carbsG: 120, waterMl: 2000, saltG: 5, steps: 8000, tdee: 1800, notes: const []);
    expect(occasionDayTargets(low, p, yesterday: Occasion.aid).kcal, 1200);
    expect(occasionDayTargets(base, p).kcal, base.kcal);
  });

  test('Aïd al-Adha : conseils viande et abats, adaptés à la santé', () {
    expect(occasionTips(Occasion.mariage, p), isEmpty);
    final tips = occasionTips(Occasion.aidAdha, p);
    expect(tips.any((t) => t.contains('Boulfaf')), isTrue);
    expect(tips.any((t) => t.startsWith('Cholestérol')), isFalse);
    final chol = Profile.fromJson(p.toJson())..conditions = [Condition.cholesterol, Condition.grossesse];
    final tipsChol = occasionTips(Occasion.aidAdha, chol);
    expect(tipsChol.any((t) => t.startsWith('Cholestérol')), isTrue);
    expect(tipsChol.any((t) => t.startsWith('Grossesse')), isTrue);
    expect(Occasion.parse('aid'), Occasion.aid);
  });

  testWidgets('Aïd al-Adha : la carte du jour affiche les conseils', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = p.toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Une occasion aujourd\'hui ?');
    await tester.tap(find.byKey(const ValueKey('occasion_aidAdha')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(find.text('Aïd al-Adha : profite !'), findsOneWidget);
    expect(find.textContaining('Boulfaf (foie)'), findsOneWidget);
  });

  testWidgets('le client prévient d\'un mariage : objectif et repas s\'adaptent', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = p.toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Une occasion aujourd\'hui ?');
    await tester.tap(find.byKey(const ValueKey('occasion_mariage')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    final today = isoDate(DateTime.now());
    expect(fake.records['client1/daylog']![today]!['data']['occasion'], 'mariage');
    expect(find.text('Mariage : profite !'), findsOneWidget);
    // Le bouton peut se trouver sous la barre d'onglets selon les cartes du jour : on le fait défiler à l'écran.
    await tester.ensureVisible(find.byTooltip('Retirer l\'occasion'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retirer l\'occasion'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.records['client1/daylog']![today]!['data']['occasion'], isNull);
  });
}
