import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  group('calories de maintien, déficit et prise', () {
    test('maintien = dépense totale, déficit 20 %, prise 10 %', () {
      final p = Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 80, activity: ActivityLevel.modere);
      final l = calorieLevels(p);
      // Mifflin : 10×80 + 6,25×180 − 5×30 + 5 = 1780 ; × 1,55 = 2759.
      expect(l.maintenance, 2760);
      expect(l.deficit, 2210);
      expect(l.surplus, 3030);
      expect(l.weeklyLossKg, closeTo(0.5, 0.01));
    });

    test('suit la dernière pesée sans toucher au profil', () {
      final p = Profile(sex: Sex.femme, age: 35, heightCm: 165, weightKg: 70, activity: ActivityLevel.leger);
      final before = calorieLevels(p);
      final after = calorieLevels(p, weightKg: 66);
      expect(after.maintenance, lessThan(before.maintenance));
      expect(after.weightKg, 66);
      expect(p.weightKg, 70);
    });

    test('déficit jamais sous le minimum de sécurité', () {
      final p = Profile(sex: Sex.femme, age: 60, heightCm: 150, weightKg: 45, activity: ActivityLevel.sedentaire);
      final l = calorieLevels(p);
      expect(l.deficit, l.maintenance < 1200 ? l.maintenance : greaterThanOrEqualTo(1200));
      final q = Profile(sex: Sex.femme, age: 40, heightCm: 160, weightKg: 55, activity: ActivityLevel.sedentaire);
      expect(calorieLevels(q).deficit, 1200);
    });

    test('niveau mis en avant selon l\'objectif', () {
      expect(levelForGoal(Goal.perteGras), CalorieLevel.deficit);
      expect(levelForGoal(Goal.maintien), CalorieLevel.maintenance);
      expect(levelForGoal(Goal.prisePoids), CalorieLevel.surplus);
    });
  });

  testWidgets('onglet Jour : carte « Mes calories » à jour avec la dernière pesée', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    final p = Profile(weightKg: 80);
    fake.profiles['client1'] = p.toJson();
    fake.records['client1/measurement'] = {
      '2026-12-01': {'date': '2026-12-01', 'data': {'weight': 76.0}},
    };
    await startAs(tester, fake, 'client1');
    expect(find.byKey(const Key('calorie-levels')), findsOneWidget);
    final l = calorieLevels(p, weightKg: 76);
    expect(find.text('${l.maintenance}'), findsOneWidget);
    expect(find.textContaining('01/12 : 76,0 kg'), findsOneWidget);
  });
}
