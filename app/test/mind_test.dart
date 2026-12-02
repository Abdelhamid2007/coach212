import 'package:coach212/core/mind.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:coach212/services/sounds.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:coach212/ui/mind/breath_screen.dart';
import 'package:coach212/ui/mind/focus_screen.dart';
import 'package:coach212/ui/mind/meditation_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

Widget _wrap(Widget w, {ThemeMode mode = ThemeMode.light}) =>
    MaterialApp(theme: ThemeData.light(), darkTheme: ThemeData.dark(), themeMode: mode, home: w);

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MindLog.instance.reset();
  });
  tearDown(() => appLang = AppLang.fr);

  group('respiration guidée', () {
    test('cohérence cardiaque : 6 respirations par minute, 30 cycles en 5 min', () {
      final p = breathPatternById('coherence');
      expect(p.cycleSeconds, 10);
      expect(p.perMinute, 6);
      expect(p.cyclesFor(5), 30);
      expect(p.totalSeconds(5), 300);
    });

    test('respiration carrée : phases dans l\'ordre et compte à rebours', () {
      final p = breathPatternById('box');
      expect(p.stateAt(0, 4).phase.step, BreathStep.inhale);
      expect(p.stateAt(0, 4).countdown, 4);
      expect(p.stateAt(1.2, 4).countdown, 3);
      expect(p.stateAt(4.5, 4).phase.step, BreathStep.hold);
      expect(p.stateAt(8.5, 4).phase.step, BreathStep.exhale);
      expect(p.stateAt(12.5, 4).phase.step, BreathStep.holdEmpty);
      final next = p.stateAt(16.5, 4);
      expect(next.phase.step, BreathStep.inhale);
      expect(next.cycle, 2);
      expect(p.stateAt(4 * 60.0 + 1, 4).done, isTrue);
    });

    test('le cercle grandit à l\'inspiration, reste plein en apnée, se vide à l\'expiration', () {
      final p = breathPatternById('478');
      expect(p.stateAt(0, 2).scale, closeTo(0, 0.01));
      expect(p.stateAt(3.99, 2).scale, closeTo(1, 0.01));
      expect(p.stateAt(6, 2).scale, 1);
      expect(p.stateAt(4 + 7 + 4, 2).scale, closeTo(0.5, 0.01));
      expect(p.stateAt(18.99, 2).scale, closeTo(0, 0.01));
    });

    test('4-7-8 : au moins un cycle, durée en cycles complets', () {
      final p = breathPatternById('478');
      expect(p.cycleSeconds, 19);
      expect(p.cyclesFor(1), 3);
      expect(p.totalSeconds(1), 57);
    });

    test('soupir physiologique : petite inspiration en plus', () {
      final p = breathPatternById('sigh');
      expect(p.stateAt(2.5, 1).phase.label, 'Encore un peu');
      expect(p.stateAt(1.99, 1).scale, closeTo(0.8, 0.02));
      expect(p.stateAt(2.99, 1).scale, closeTo(1, 0.02));
    });
  });

  test('méditations : étape en cours et fin', () {
    final m = meditationById('ancrage');
    expect(m.stepAt(0), 0);
    expect(m.stepAt(20), 1);
    expect(m.stepAt(m.totalSeconds - 1), m.steps.length - 1);
    expect(m.stepAt(m.totalSeconds), isNull);
    for (final m in meditations) {
      expect(m.minutes, inInclusiveRange(2, 8), reason: m.id);
    }
  });

  test('réaction : moyenne sans les essais ratés', () {
    expect(reactionAverage([200, null, 300]), 250);
    expect(reactionAverage([null, null]), isNull);
  });

  test('journal : minutes du jour, série, records gardés', () async {
    final log = MindLog.instance;
    await log.load();
    final today = DateTime.now();
    await log.addPractice(10); // trop court : pas compté
    expect(log.minutesOn(today), 0);
    await log.addPractice(300, at: today.subtract(const Duration(days: 2)));
    await log.addPractice(120, at: today.subtract(const Duration(days: 1)));
    expect(log.streak(), 2); // aujourd'hui pas encore fait : la série tient depuis hier
    await log.addPractice(180);
    expect(log.minutesOn(today), 3);
    expect(log.streak(), 3);
    expect(log.lastWeek().last, 3);
    expect(await log.addReaction(320), isTrue);
    expect(await log.addReaction(400), isFalse);
    expect(await log.addDigits(6), isTrue);

    log.reset();
    await log.load();
    expect(log.minutesOn(today), 3);
    expect(log.bestReactionMs, 320);
    expect(log.bestDigits, 6);
  });

  testWidgets('séance de cohérence cardiaque : phases, pause, fin et minutes comptées', (tester) async {
    await tester.pumpWidget(_wrap(BreathScreen(pattern: breathPatternById('coherence'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 min'));
    await tester.pump();
    expect(find.text('6 cycles · 6 respirations par minute'), findsOneWidget);
    await tester.tap(find.byKey(const Key('breath-start')));
    await tester.pump();
    expect(find.text('Prépare-toi'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Inspire'), findsOneWidget);
    expect(Sounds.last, Sfx.breathIn);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Expire'), findsOneWidget);
    expect(Sounds.last, Sfx.breathOut);

    // Pause : le temps ne s'écoule plus.
    await tester.tap(find.byKey(const Key('breath-pause')));
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Expire'), findsOneWidget);
    await tester.tap(find.byKey(const Key('breath-pause')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 60));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Bravo, séance de respiration terminée'), findsOneWidget);
    expect(MindLog.instance.minutesOn(DateTime.now()), 1);
    expect(Sounds.last, Sfx.bowl);
  });

  testWidgets('méditation guidée : étapes, arrêt et minutes comptées', (tester) async {
    await tester.pumpWidget(_wrap(MeditationScreen(meditation: meditationById('ancrage')), mode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meditation-start')));
    await tester.pump();
    expect(find.text('Étape 1 / 7'), findsOneWidget);
    await tester.pump(const Duration(seconds: 21));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Étape 2 / 7'), findsOneWidget);
    expect(find.text('Regarde autour de toi et nomme 5 choses que tu vois.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('meditation-stop')));
    await tester.pump();
    expect(find.text('Méditation terminée'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(MindLog.instance.secondsByDay.values.single, greaterThanOrEqualTo(20));
  });

  testWidgets('compter ses respirations : séries de 10 et fil perdu', (tester) async {
    await tester.pumpWidget(_wrap(const FocusScreen(exercise: FocusExercise.countBreaths)));
    await tester.pump();
    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const Key('focus-breath')));
      await tester.pump();
    }
    expect(find.text('Séries : 1 · fil perdu : 0'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('focus-count'))).data, '2');
    await tester.tap(find.byKey(const Key('focus-lost')));
    await tester.pump();
    expect(find.text('Séries : 1 · fil perdu : 1'), findsOneWidget);
    await tester.pump(const Duration(minutes: 3, seconds: 1));
    expect(find.text('Exercice terminé'), findsOneWidget);
  });

  testWidgets('test de réaction : trop tôt, puis temps mesuré', (tester) async {
    await tester.pumpWidget(_wrap(const FocusScreen(exercise: FocusExercise.reaction)));
    await tester.pump();
    final area = find.byKey(const Key('reaction-area'));
    await tester.tap(area);
    await tester.pump();
    expect(find.text('Attends…'), findsOneWidget);
    await tester.tap(area); // trop tôt
    await tester.pump();
    expect(find.text('Trop tôt !'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(area);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Touche !'), findsOneWidget);
      await tester.tap(area);
      await tester.pump();
    }
    await tester.tap(area);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Essais réussis : 4 / 5'), findsOneWidget);
    expect(MindLog.instance.bestReactionMs, isNotNull);
  });

  testWidgets('mémoire des chiffres : la suite s\'allonge après une réussite', (tester) async {
    await tester.pumpWidget(_wrap(const FocusScreen(exercise: FocusExercise.digits)));
    await tester.pump();
    await tester.tap(find.byKey(const Key('digits-start')));
    final seen = <String>[];
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 900));
      final t = find.byKey(const Key('digits-shown'));
      if (t.evaluate().isNotEmpty) seen.add(tester.widget<Text>(t).data!);
    }
    expect(seen.length, 3);
    for (final d in seen) {
      await tester.tap(find.byKey(Key('digit-$d')));
      await tester.pump();
    }
    expect(find.text('Bravo !'), findsOneWidget);
    expect(find.text('4 chiffres · erreurs : 0 / 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  for (final lang in [AppLang.fr, AppLang.ar, AppLang.en]) {
    testWidgets('onglet Jour → rubrique Respiration (${lang.name})', (tester) async {
      final fake = FakeBackend()..addUser('client1', 'client');
      fake.profiles['client1'] = Profile().toJson();
      await startAs(tester, fake, 'client1', prefs: {'coach212_lang': lang.name});
      await tapText(tester, tr('Respirer & se concentrer'));
      expect(find.text(tr('Respiration & concentration')), findsOneWidget);
      expect(find.text(tr('Cohérence cardiaque')), findsOneWidget);
      await tapText(tester, tr('Respiration carrée'));
      expect(find.text(tr('Concentration et sang-froid')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
