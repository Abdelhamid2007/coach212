import 'dart:async';

import 'package:clock/clock.dart';
import 'package:coach212/core/activity.dart';
import 'package:coach212/core/energy.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/services/step_counter.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 175, weightKg: 80, activity: ActivityLevel.modere, goal: Goal.perteGras);

class FakeSteps implements LiveStepCounter {
  FakeSteps({this.available = true});
  final bool available;
  final _c = StreamController<int>.broadcast();
  @override
  Stream<int> get steps => _c.stream;
  @override
  Future<bool> start() async => available;
  @override
  void stop() {}
  void emit(int v) => _c.add(v);
}

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;
  final course = activityById('course')!, marche = activityById('marche')!, velo = activityById('velo')!;

  group('calories selon l\'activité', () {
    test('marche : allure tirée des pas, ~3 MET à 100 pas/min, plus à 125', () {
      expect(speedKmh(marche, 100, 175), closeTo(4.4, 0.1));
      final normal = activityMet(marche, ActivityIntensity.moderate, cadence: 100, heightCm: 175);
      expect(normal, closeTo(3.1, 0.2));
      expect(activityMet(marche, ActivityIntensity.moderate, cadence: 125, heightCm: 175), greaterThan(normal));
    });

    test('course : ~11 km/h à 165 pas/min, ~11 MET ; cadence de marche ignorée', () {
      expect(speedKmh(course, 165, 175), closeTo(11.3, 0.2));
      expect(activityMet(course, ActivityIntensity.moderate, cadence: 165, heightCm: 175), closeTo(11.7, 0.3));
      expect(activityMet(course, ActivityIntensity.moderate, cadence: 90, heightCm: 175), course.met(ActivityIntensity.moderate));
    });

    test('vélo : MET selon l\'intensité choisie, pas de pas', () {
      final r = buildActivity(kind: velo, intensity: ActivityIntensity.hard, start: DateTime(2026, 12, 10), seconds: 3600, weightKg: 80, heightCm: 175);
      expect(r.met, 10.0);
      expect(r.kcal, closeTo(9 * 80, 0.1)); // en plus du repos
      expect(r.steps, 0);
    });

    test('sans podomètre : pas estimés avec la cadence habituelle', () {
      final r = buildActivity(kind: marche, intensity: ActivityIntensity.moderate, start: DateTime(2026, 12, 10), seconds: 1800, weightKg: 80, heightCm: 175);
      expect(r.steps, 3000);
      expect(r.stepsMeasured, isFalse);
      expect(r.met, 3.5);
      final back = ActivityRecord.fromJson(r.toJson())!;
      expect(back.kind, 'marche');
      expect(back.seconds, 1800);
    });

    test('journée : les pas de l\'activité ne sont pas comptés deux fois', () {
      final p = homme();
      final r = buildActivity(kind: course, intensity: ActivityIntensity.moderate, start: DateTime(2026, 12, 10), seconds: 1800, weightKg: 80, heightCm: 175, measuredSteps: 4950);
      final log = {'steps': 8000, 'activities': [r.toJson()]};
      final b = dayBurn(p, log, [])!;
      expect(b.activityKcal, closeTo(r.kcal - stepsKcal(4950, 80), 0.5));
      expect(b.total, closeTo(bmr(p) * 1.1 + stepsKcal(8000, 80) + b.activityKcal, 0.5));
      // Avec la montre qui a la séance : rien en plus.
      expect(dayBurn(p, {...log, 'totalKcal': 2600, 'watchWorkouts': [{'type': 'RUNNING'}]}, [])!.total, 2600);
    });
  });

  testWidgets('choisir la course, suivre temps et pas, pause, puis enregistrer', (tester) async {
    // L'écran Jour s'ouvre sur la vraie date du jour : l'horloge simulée part du même jour.
    final today = DateTime.now();
    var now = DateTime(today.year, today.month, today.day, 8);
    final steps = FakeSteps();
    LiveStepCounter.create = () => steps;
    addTearDown(() => LiveStepCounter.create = PhoneStepCounter.new);
    await withClock(Clock(() => now), () async {
      final fake = FakeBackend()..addUser('client1', 'client');
      fake.profiles['client1'] = homme().toJson();
      final s = await startAs(tester, fake, 'client1');

      final tile = find.byKey(const Key('move-tile'));
      await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Qu\'est-ce que tu fais ?'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('activity-course')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('activity-start')));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Pas comptés par le téléphone'), findsOneWidget);

      steps.emit(0);
      now = now.add(const Duration(minutes: 10));
      steps.emit(1650);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('1 650'), findsOneWidget);

      // Pause : ni le temps ni les pas ne comptent.
      await tester.tap(find.byKey(const Key('activity-pause')));
      await tester.pump(const Duration(milliseconds: 100));
      now = now.add(const Duration(minutes: 5));
      steps.emit(2000);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('activity-pause')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('1 650'), findsOneWidget);

      await tester.tap(find.byKey(const Key('activity-finish')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(const Key('activity-save')));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final log = s.client!.dayLog(isoDate(today));
      final saved = dayActivities(log).single;
      expect(saved.kind, 'course');
      expect(saved.seconds, 600);
      expect(saved.steps, 1650);
      expect(saved.stepsMeasured, isTrue);
      expect(saved.kcal, greaterThan(100)); // ~11 MET, 80 kg, 10 min
      expect(log['steps'], 1650); // pas ajoutés au jour (pas de synchro Health Connect)
      expect(find.text('Course'), findsWidgets); // liste « Aujourd'hui »
      expect(tester.takeException(), isNull);
    });
  });
}
