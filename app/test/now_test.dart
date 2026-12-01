import 'package:coach212/core/models.dart';
import 'package:coach212/core/now.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const meals = [
    NowMeal(Slot.petitDej, 'Porridge', 478),
    NowMeal(Slot.snack, 'Œufs durs', 274),
    NowMeal(Slot.dejeuner, 'Dorade et riz', 472),
    NowMeal(Slot.diner, 'Soupe et poulet', 500),
  ];
  NowAction at(int h, {List<int> eaten = const [], String? time, bool done = false, double water = 0}) => nextAction(
        now: DateTime(2026, 12, 1, h),
        meals: meals,
        eaten: eaten,
        workoutName: time == null ? null : 'Bas du corps A',
        workoutTime: time,
        workoutDone: done,
        waterMl: water,
        waterTargetMl: 2500,
      );

  test('le matin : petit-déjeuner, puis le repas suivant une fois mangé', () {
    expect(at(8).kind, NowKind.meal);
    expect(at(8).title, contains('Porridge'));
    expect(at(8, eaten: [0]).title, contains('Œufs durs'));
  });

  test('un repas dont l\'heure est passée est sauté', () {
    // À 17 h, le petit-déjeuner, le snack et le déjeuner sont passés : place au dîner.
    expect(at(17).title, contains('Soupe et poulet'));
  });

  test('la séance qui approche passe avant le repas, sauf si elle est faite', () {
    expect(at(17, time: '18:00').kind, NowKind.workout);
    expect(at(17, time: '18:00', done: true).kind, NowKind.meal);
    expect(at(12, time: '18:00').kind, NowKind.meal);
  });

  test('tout mangé : l\'eau, puis journée bouclée', () {
    expect(at(21, eaten: [0, 1, 2, 3]).kind, NowKind.water);
    expect(at(21, eaten: [0, 1, 2, 3], water: 2500).kind, NowKind.done);
  });
}
