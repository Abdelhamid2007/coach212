import 'package:coach212/core/models.dart';
import 'package:coach212/core/recovery.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  group('Récupération', () {
    test('rien de noté : séance normale', () {
      final r = assessRecovery(targetHours: 8);
      expect(r.known, isFalse);
      expect(r.level, RecoveryLevel.normal);
    });

    test('nuit complète et bonne : normale ; nuit courte : allégée ; mauvaise nuit : récupération', () {
      expect(assessRecovery(night: const SleepNight(hours: 8, quality: 4), targetHours: 8).level, RecoveryLevel.normal);
      expect(assessRecovery(night: const SleepNight(hours: 7.5), targetHours: 8).level, RecoveryLevel.normal);
      final short = assessRecovery(night: const SleepNight(hours: 6), targetHours: 8);
      expect(short.level, RecoveryLevel.light);
      expect(short.loadFactor, 0.9);
      expect(short.reasons.single, '6 h de sommeil pour 8 h visées');
      final bad = assessRecovery(night: const SleepNight(hours: 5, quality: 2), targetHours: 8);
      expect(bad.level, RecoveryLevel.recovery);
      expect(bad.loadFactor, 0.8);
      // Assez d'heures mais très mauvaise nuit ressentie.
      expect(assessRecovery(night: const SleepNight(hours: 8, quality: 1), targetHours: 8).level, RecoveryLevel.light);
    });

    test('dette de sommeil et « mal dormi » signalé', () {
      final debt = assessRecovery(
        night: const SleepNight(hours: 6.5),
        previous: const [SleepNight(hours: 6), SleepNight(hours: 6.5), SleepNight(hours: 7)],
        targetHours: 8,
      );
      expect(debt.reasons.last, contains('Dette de sommeil : 4,5 h'));
      expect(debt.level, RecoveryLevel.light);
      final reported = assessRecovery(targetHours: 8, reportedBadSleep: true);
      expect(reported.known, isTrue);
      expect(reported.level, RecoveryLevel.light);
    });

    test('qualité estimée d\'après les phases de la montre si le client ne l\'a pas notée', () {
      const restless = SleepNight(hours: 7, deepMin: 30, remMin: 60, lightMin: 330, awakeMin: 90);
      expect(restless.quality, isNull);
      expect(restless.effectiveQuality, 1);
      const deep = SleepNight(hours: 8, deepMin: 100, remMin: 100, lightMin: 260, awakeMin: 10);
      expect(deep.effectiveQuality, 5);
      // Le ressenti du client passe avant la montre.
      expect(const SleepNight(hours: 8, quality: 4, deepMin: 30, lightMin: 330, awakeMin: 90).effectiveQuality, 4);
    });

    test('modèle lu dans le journal du jour (saisie ou Health Connect)', () {
      final n = SleepNight.fromLog({
        'sleepHours': 6.4, 'sleepSource': 'health', 'sleepStart': '2026-12-03T23:40:00', 'sleepEnd': '2026-12-04T06:05:00',
        'sleepDeepMin': 70, 'sleepRemMin': 80, 'sleepLightMin': 220, 'sleepAwakeMin': 15,
      })!;
      expect(n.fromHealth, isTrue);
      expect(n.hours, 6.4);
      expect(n.end, DateTime(2026, 12, 4, 6, 5));
      expect(n.hasStages, isTrue);
      expect(SleepNight.fromLog({'waterMl': 500}), isNull);
    });

    test('séance adaptée : séries, répétitions lourdes, repos et fractionné', () {
      final w = Workout('Jambes', [
        ProgramExercise('squat', 4, '3-5', 120),
        ProgramExercise('gainage', 2, '30-45 s', 30),
        ProgramExercise('squat', 8, '30 s', 60),
      ]);
      final light = adaptWorkoutForRecovery(w, assessRecovery(night: const SleepNight(hours: 6), targetHours: 8));
      expect(light.name, 'Jambes (allégée sommeil)');
      expect(light.exercises[0].sets, 4);
      expect(light.exercises[0].reps, '6-8');
      expect(light.exercises[0].restSec, 150);
      final hard = adaptWorkoutForRecovery(w, assessRecovery(night: const SleepNight(hours: 4.5, quality: 1), targetHours: 8));
      expect(hard.exercises[0].sets, 3);
      expect(hard.exercises[0].reps, '8-10');
      expect(hard.exercises[1].sets, 2);
      expect(hard.exercises[2].sets, 4); // fractionné réduit de moitié
      expect(hard.exercises[0].note, contains('Mauvaise nuit'));
      expect(identical(adaptWorkoutForRecovery(w, assessRecovery(targetHours: 8)), w), isTrue);
      expect(lightenLoad(62.5, 0.8), 50);
      expect(lightenLoad(0, 0.8), 0);
    });
  });

  group('Séance du jour et sommeil', () {
    Future<ClientData> client({Map<String, dynamic> rules = const {}}) async {
      SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
      final fake = FakeBackend()..addUser('client1', 'client');
      fake.currentUser = 'client1';
      final data = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
        ..profile = (Profile()..sleepHours = 8)
        ..coachRules = {...rules};
      return data;
    }

    final day = DateTime(2026, 12, 4);
    final training = DayContext(mode: DayMode.bureau, place: TrainingPlace.salle).toJson();

    test('mauvaise nuit : séance allégée, le client peut la garder normale', () async {
      final data = await client();
      await data.updateDayLog(day, {'context': training});
      await data.saveSleep(day, hours: 5, quality: 2);
      expect(data.dayLog(isoDate(day))['sleepSource'], 'manual');
      expect(data.workoutFor(day)!.name, endsWith('(allégée sommeil)'));
      expect(data.appliedRecovery(day)!.level, RecoveryLevel.recovery);

      await data.updateDayLog(day, {'sleepAdjust': 'off'});
      expect(data.appliedRecovery(day), isNull);
      expect(data.workoutFor(day)!.name, isNot(contains('sommeil')));
    });

    test('règle du coach coupée : séance normale', () async {
      final data = await client(rules: {'sleepLight': false});
      await data.updateDayLog(day, {'context': training, 'sleepHours': 4.0});
      expect(data.appliedRecovery(day), isNull);
    });

    test('ressenti seul : les heures importées gardent leur source', () async {
      final data = await client();
      await data.updateDayLog(day, {'sleepHours': 7.0, 'sleepSource': 'health'});
      await data.saveSleep(day, hours: 7.0, quality: 3);
      expect(data.dayLog(isoDate(day))['sleepSource'], 'health');
      expect(data.dayLog(isoDate(day))['sleepQuality'], 3);
    });

    test('séance allégée au sommeil reconnue dans la rotation', () async {
      final data = await client();
      data.program = generateProgram(Profile()..trainingDaysPerWeek = 3, split: TrainingSplit.ppl);
      final second = data.activeProgram.workouts[1].name;
      data.sessions.add({'id': 'a', 'date': '2026-12-01', 'data': {'workout': '$second (adaptée jeûne) (allégée sommeil)'}});
      expect(data.plannedWorkoutIndex(DateTime(2026, 12, 2)), 2);
    });
  });

  testWidgets('client : note sa nuit depuis la séance, séance allégée puis gardée normale', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sleepHours = 8).toJson();
    final today = isoDate(DateTime.now());
    fake.records['client1/daylog'] = {
      today: {'date': today, 'data': {'context': DayContext(mode: DayMode.bureau, place: TrainingPlace.salle).toJson()}},
    };
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Séance');
    expect(find.text('Comment as-tu dormi ?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recovery_log_sleep')));
    await tester.pumpAndSettle();
    expect(find.text('Ma nuit'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byKey(const ValueKey('sleep_minus')));
    }
    await tester.pump();
    expect(find.text('5 h'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sleep_q_2')));
    await tester.pump();
    expect(find.textContaining('Séance de récupération'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('sleep_save')));
    await tester.tap(find.byKey(const ValueKey('sleep_save')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();

    final log = fake.records['client1/daylog']![today]!['data'] as Map;
    expect(log['sleepHours'], 5.0);
    expect(log['sleepQuality'], 2);
    expect(log['sleepSource'], 'manual');
    expect(find.text('Séance de récupération : mauvaise nuit'), findsOneWidget);
    expect(find.textContaining('(allégée sommeil)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recovery_keep_normal')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect((fake.records['client1/daylog']![today]!['data'] as Map)['sleepAdjust'], 'off');
    expect(find.text('Séance normale gardée malgré ta nuit'), findsOneWidget);
    expect(find.textContaining('(allégée sommeil)'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
