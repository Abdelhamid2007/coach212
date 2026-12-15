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
}
