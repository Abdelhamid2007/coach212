import 'package:coach212/core/lifestyle.dart';
import 'package:coach212/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hygiène de vie : aller-retour JSON dans le profil', () {
    final p = Profile()..lifestyle = Lifestyle(sleepActual: 5.5, fatigue: 2, stress: 4, workType: WorkType.physique, signs: [LifeSign.crampes]);
    final back = Profile.fromJson(p.toJson()).lifestyle!;
    expect(back.sleepActual, 5.5);
    expect(back.fatigue, 2);
    expect(back.stress, 4);
    expect(back.workType, WorkType.physique);
    expect(back.signs, [LifeSign.crampes]);
    expect(Profile.fromJson(Profile().toJson()).lifestyle, isNull);
  });

  test('niveau d\'activité selon le travail et les séances', () {
    expect(activityFor(Lifestyle(workType: WorkType.assis), 1), ActivityLevel.sedentaire);
    expect(activityFor(Lifestyle(workType: WorkType.assis), 3), ActivityLevel.leger);
    expect(activityFor(Lifestyle(workType: WorkType.debout), 4), ActivityLevel.modere);
    expect(activityFor(Lifestyle(workType: WorkType.physique), 6), ActivityLevel.extreme);
  });

  test('sommeil visé plus long si fatigue ou nuits courtes', () {
    expect(sleepGoalFor(Lifestyle(sleepActual: 8, fatigue: 0, sleepQuality: 4)), 7.5);
    expect(sleepGoalFor(Lifestyle(sleepActual: 5.5)), 8);
    expect(sleepGoalFor(Lifestyle(sleepActual: 8, fatigue: 3)), 8);
  });

  test('conseils et score', () {
    final good = Lifestyle(sleepActual: 8, sleepQuality: 5, fatigue: 0, stress: 1, waterGlasses: 8, workHours: 8, workType: WorkType.debout);
    expect(lifestyleInsights(good, Profile()), isEmpty);
    expect(lifestyleScore(good), 100);
    final tired = Lifestyle(sleepActual: 5, sleepQuality: 2, fatigue: 3, stress: 5, waterGlasses: 3, signs: [LifeSign.crampes, LifeSign.essouffle, LifeSign.soleil]);
    final kinds = lifestyleInsights(tired, Profile()).map((i) => i.kind).toSet();
    expect(kinds, containsAll([InsightKind.sommeil, InsightKind.energie, InsightKind.stress, InsightKind.eau, InsightKind.nutrition, InsightKind.medecin]));
    expect(lifestyleScore(tired), lessThan(45));
  });
}
