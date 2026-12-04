import 'package:coach212/core/home_widget.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => appLang = AppLang.fr);

  const meals = [WidgetMeal(Slot.petitDej, 'Msemen et œufs'), WidgetMeal(Slot.dejeuner, 'Tajine poulet'), WidgetMeal(Slot.diner, 'Soupe')];

  test('séance à venir, eau et prochain repas', () {
    final s = buildWidgetSnapshot(
      date: '2026-12-04',
      workoutName: 'Push',
      workoutTime: '18:30',
      workoutDone: false,
      waterMl: 1250,
      waterTargetMl: 2500,
      meals: meals,
      eaten: [0],
    );
    expect(s.workoutTitle, 'Push');
    expect(s.workoutDetail, 'Séance à 18:30');
    expect(s.mealsTitle, '1 / 3 repas pris');
    expect(s.mealsDetail, 'Ensuite : Déjeuner, Tajine poulet');
    final m = s.toMap();
    expect(m['signedIn'], true);
    expect(m['waterMl'], 1250);
    expect(m['waterTargetMl'], 2500);
    expect(m['labelAddGlass'], '+1 verre');
  });

  test('séance faite, repos et repas tous pris', () {
    final done = buildWidgetSnapshot(date: 'd', workoutName: 'Pull', workoutTime: '07:00', workoutDone: true, waterMl: 0, waterTargetMl: 2000, meals: meals, eaten: [0, 1, 2]);
    expect(done.workoutTitle, 'Séance faite ✓');
    expect(done.workoutDetail, 'Pull');
    expect(done.mealsTitle, '3 / 3 repas pris');
    expect(done.mealsDetail, 'Tous tes repas sont pris, bravo !');

    final rest = buildWidgetSnapshot(date: 'd', workoutName: null, workoutTime: null, workoutDone: false, waterMl: 0, waterTargetMl: 2000, meals: const [], eaten: const []);
    expect(rest.workoutTitle, 'Repos aujourd\'hui');
    expect(rest.mealsTitle, 'Pas de plan de repas');
  });

  test('textes traduits dans la langue de l\'app', () {
    appLang = AppLang.en;
    final s = buildWidgetSnapshot(date: 'd', workoutName: 'Push', workoutTime: '18:30', workoutDone: false, waterMl: 0, waterTargetMl: 2000, meals: meals, eaten: const []);
    expect(s.mealsTitle, '0 / 3 meals eaten');
    expect(s.mealsDetail, startsWith('Next: '));
    expect(s.labels['labelAddGlass'], '+1 glass');
    appLang = AppLang.ar;
    expect(widgetLabels()['labelAddGlass'], '+1 كوب');
  });
}
