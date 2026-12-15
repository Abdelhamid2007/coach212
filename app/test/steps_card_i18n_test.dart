import 'package:coach212/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => appLang = AppLang.fr);

  test('carte des pas en anglais : « steps » et cible sans doublon', () {
    appLang = AppLang.en;
    expect(tr('4 109 / 10 000 pas'), '4 109 / 10 000 steps');
    expect(tr('Ta cible'), 'Your target');
    expect(tr('Cible fixée pour toi'), 'Target set for you');
  });

  test('distance en anglais', () {
    appLang = AppLang.en;
    expect(tr('2.9 km parcourus'), '2.9 km walked');
    expect(tr('Pas · 2.9 km'), 'Steps · 2.9 km');
  });

  test('calories de Samsung Health en anglais', () {
    appLang = AppLang.en;
    expect(tr("166 kcal d'activité"), '166 kcal of activity');
    expect(tr('801 kcal brûlées au total'), '801 kcal burned in total');
  });

  test('fête de l\'objectif de pas traduite', () {
    appLang = AppLang.en;
    expect(tr('Objectif de pas atteint !'), 'Step goal reached!');
    expect(tr('10 050 pas aujourd\'hui'), '10 050 steps today');
    appLang = AppLang.ar;
    expect(tr('Objectif de pas atteint !'), 'حققت هدف الخطوات!');
  });

  test('fête de fin de séance traduite', () {
    appLang = AppLang.en;
    expect(tr('Séance terminée !'), 'Workout complete!');
    expect(tr('Records battus : 2. Bravo, tu progresses !'), 'Records beaten: 2. Well done, you\'re progressing!');
    appLang = AppLang.ar;
    expect(tr('Bravo, tu as tout donné !'), 'أحسنت، لقد بذلت كل ما لديك!');
  });
}
