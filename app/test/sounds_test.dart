import 'package:coach212/services/sounds.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('les sons sont activés par défaut et se coupent', () async {
    SharedPreferences.setMockInitialValues({});
    await Sounds.load();
    expect(Sounds.enabled, isTrue);
    Sounds.play(Sfx.check);
    expect(Sounds.last, Sfx.check);
    await Sounds.setEnabled(false);
    expect((await SharedPreferences.getInstance()).getBool('coach212_sounds'), isFalse);
    await Sounds.load();
    expect(Sounds.enabled, isFalse);
    await Sounds.setEnabled(true);
  });

  test('chaque son a son fichier déclaré', () async {
    for (final s in Sfx.values) {
      final data = await rootBundle.load('assets/sounds/${s.name}.wav');
      expect(data.lengthInBytes, greaterThan(1000), reason: s.name);
    }
  });
}
