import 'package:coach212/core/exercise_anim.dart';
import 'package:coach212/core/training.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('chaque exercice est classé, avec ou sans animation', () {
    for (final e in exercises) {
      expect(hasAnimation(e.id) || exercisesWithoutAnimation.contains(e.id), isTrue, reason: e.id);
    }
    expect(exercisesWithAnimation.intersection(exercisesWithoutAnimation), isEmpty);
  });

  test('les images de chaque animation sont dans les assets', () async {
    for (final id in exercisesWithAnimation) {
      for (final f in [animationVideo(id), animationPoster(id)]) {
        final data = await rootBundle.load(f);
        expect(data.lengthInBytes, greaterThan(1000), reason: f);
      }
    }
  });
}
