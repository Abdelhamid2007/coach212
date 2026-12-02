import 'package:coach212/core/countdown.dart';
import 'package:coach212/core/session_summary.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/services/sounds.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('minuteurs', () {
    final t0 = DateTime(2026, 12, 2, 10);
    test('compte à rebours : pause, ajout de temps, fin', () {
      final c = Countdown(const Duration(seconds: 60), now: t0);
      expect(c.secondsLeft(t0.add(const Duration(seconds: 15))), 45);
      c.pause(t0.add(const Duration(seconds: 15)));
      expect(c.secondsLeft(t0.add(const Duration(seconds: 100))), 45);
      c.resume(t0.add(const Duration(seconds: 100)));
      c.add(const Duration(seconds: 15), t0.add(const Duration(seconds: 100)));
      expect(c.secondsLeft(t0.add(const Duration(seconds: 100))), 60);
      expect(c.total, const Duration(seconds: 75));
      expect(c.done(t0.add(const Duration(seconds: 161))), isTrue);
      expect(c.progress(t0.add(const Duration(seconds: 161))), 1);
    });

    test('chrono avec pauses, gardé et repris', () {
      final k = PausableClock(started: t0);
      k.pause(t0.add(const Duration(minutes: 10)));
      k.resume(t0.add(const Duration(minutes: 15)));
      expect(k.elapsed(t0.add(const Duration(minutes: 20))), const Duration(minutes: 15));
      final back = PausableClock.fromJson(k.toJson())!;
      expect(back.elapsed(t0.add(const Duration(minutes: 20))), const Duration(minutes: 15));
      expect(formatClock(const Duration(seconds: 65)), '1:05');
      expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });

    test('exercices en temps reconnus', () {
      expect(timedTarget('30-45 s'), const Duration(seconds: 30));
      expect(timedTarget('20 min'), const Duration(minutes: 20));
      expect(timedTarget('8-12'), isNull);
      expect(ProgramExercise('tapis', 8, '30 s', 60).isInterval, isTrue);
      expect(ProgramExercise('tapis', 1, '20 min', 0).isInterval, isFalse);
    });
  });

  Future<(FakeBackend, ClientData)> open(WidgetTester tester, Workout workout) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil'))));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: DateTime(2026, 11, 17), workout: workout)));
    await tester.pumpAndSettle();
    return (fake, client);
  }

  String text(WidgetTester tester, String key) => (tester.widget<Text>(find.byKey(ValueKey(key)))).data!;

  testWidgets('repos : décompte, bip, +15 s, série suivante annoncée, pause de la séance', (tester) async {
    await open(tester, Workout('Jambes', [ProgramExercise('squat_barre', 2, '8-10', 90)]));
    expect(text(tester, 'session_clock'), '0:00');

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pump();
    expect(find.byKey(const ValueKey('timer_panel')), findsOneWidget);
    expect(find.textContaining('Ensuite : Squat barre · série 2/2'), findsOneWidget);
    expect(text(tester, 'timer_left'), '1:30');

    await tester.pump(const Duration(seconds: 30));
    expect(text(tester, 'timer_left'), '1:00');
    expect(text(tester, 'session_clock'), '0:30');
    await tester.tap(find.byKey(const ValueKey('timer_plus')));
    await tester.pump();
    expect(text(tester, 'timer_left'), '1:15');

    // Pause : chrono et repos arrêtés.
    await tester.tap(find.byKey(const ValueKey('session_pause')));
    await tester.pump(const Duration(minutes: 5));
    expect(find.text('Séance en pause'), findsOneWidget);
    expect(text(tester, 'timer_left'), '1:15');
    expect(text(tester, 'session_clock'), '0:30');
    await tester.tap(find.text('Reprendre'));
    await tester.pump(const Duration(seconds: 73));
    expect(Sounds.last, Sfx.tick);
    await tester.pump(const Duration(seconds: 3));
    expect(Sounds.last, Sfx.bell);
    expect(find.byKey(const ValueKey('timer_panel')), findsNothing);
    expect(text(tester, 'session_clock'), '1:46');
  });

  testWidgets('exercice en temps : le minuteur coche la série, durée enregistrée', (tester) async {
    final (fake, _) = await open(tester, Workout('Abdos', [ProgramExercise('gainage', 2, '30-45 s', 0)]));
    expect(find.byKey(const ValueKey('kg_0_0')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('timer_0_0')));
    await tester.pump();
    expect(Sounds.last, Sfx.go);
    expect(text(tester, 'work_left_0_0'), '0:30');
    await tester.pump(const Duration(seconds: 31));
    expect(tester.widget<Checkbox>(find.byKey(const ValueKey('done_0_0'))).value, isTrue);
    expect(find.text('✓ 0:30'), findsOneWidget);

    // Arrêtée à la main avant la fin (« Fini ») : durée réellement faite.
    await tester.tap(find.byKey(const ValueKey('timer_0_1')));
    await tester.pump(const Duration(seconds: 20));
    await tester.tap(find.byKey(const ValueKey('timer_skip')));
    await tester.pump();
    expect(find.text('✓ 0:20'), findsOneWidget);

    await tester.tap(find.text('Terminer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final saved = fake.records['client1/session']!.values.single['data'] as Map;
    expect(saved['sets'], [
      {'exerciseId': 'gainage', 'weight': 0.0, 'reps': 0, 'seconds': 30},
      {'exerciseId': 'gainage', 'weight': 0.0, 'reps': 0, 'seconds': 20},
    ]);
  });

  testWidgets('fractionné : effort et récupération s\'enchaînent tout seuls', (tester) async {
    await open(tester, Workout('Cardio', [ProgramExercise('tapis', 3, '30 s', 60, note: 'Fractionné')]));
    await tester.tap(find.byKey(const ValueKey('intervals_0')));
    await tester.pump();
    expect(find.text('Effort 1/3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Récupération 1/3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    expect(find.text('Effort 2/3'), findsOneWidget);
    expect(Sounds.last, Sfx.go);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    for (var j = 0; j < 3; j++) {
      expect(tester.widget<Checkbox>(find.byKey(ValueKey('done_0_$j'))).value, isTrue);
    }
    expect(find.byKey(const ValueKey('timer_panel')), findsNothing);
    expect(find.byKey(const ValueKey('intervals_0')), findsNothing);
  });

  testWidgets('un exercice à la fois : progression, exercice suivant annoncé, passage automatique', (tester) async {
    await open(tester, Workout('Jambes', [ProgramExercise('squat_barre', 1, '8-10', 0), ProgramExercise('gainage', 1, '30 s', 0)]));
    expect(text(tester, 'session_progress_text'), '0/2 séries · 0/2 exos');
    await tester.tap(find.byKey(const ValueKey('focus_mode')));
    await tester.pumpAndSettle();
    expect(find.text('Exercice 1/2'), findsOneWidget);
    expect(find.textContaining('Ensuite : Gainage'), findsOneWidget);
    expect(find.byKey(const ValueKey('done_0_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('done_1_0')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pumpAndSettle();
    expect(find.text('Exercice 2/2'), findsOneWidget);
    expect(find.byKey(const ValueKey('timer_1_0')), findsOneWidget);
    expect(text(tester, 'session_progress_text'), '1/2 séries · 1/2 exos');
    expect(find.textContaining('Dernier exercice'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('coach212_session_focus'), isTrue);

    // Retour à la liste complète.
    await tester.tap(find.byKey(const ValueKey('focus_mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('done_0_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('done_1_0')), findsOneWidget);
  });

  testWidgets('charge changée sur la 1re série : les séries suivantes suivent', (tester) async {
    await open(tester, Workout('Jambes', [ProgramExercise('squat_barre', 3, '8-10', 0)]));
    await tester.enterText(find.byKey(const ValueKey('kg_0_0')), '40');
    await tester.enterText(find.byKey(const ValueKey('reps_0_0')), '10');
    await tester.pump();
    expect(find.widgetWithText(TextField, '40'), findsNWidgets(3));
    // Une série modifiée à la main n'est plus écrasée.
    await tester.enterText(find.byKey(const ValueKey('kg_0_2')), '35');
    await tester.enterText(find.byKey(const ValueKey('kg_0_0')), '45');
    await tester.pump();
    expect(find.widgetWithText(TextField, '45'), findsNWidgets(2));
    expect(find.widgetWithText(TextField, '35'), findsOneWidget);
  });

  test('mot du Coach IA et charge totale', () {
    const base = SessionStats(duration: Duration(minutes: 50), setsDone: 18, setsPlanned: 20, exercisesDone: 5, exercisesPlanned: 6);
    expect(coachNote(base), contains('Séance complète'));
    expect(coachNote(const SessionStats(duration: Duration.zero, setsDone: 12, setsPlanned: 20, exercisesDone: 3, exercisesPlanned: 6)), contains('12 séries sur 20'));
    expect(coachNote(const SessionStats(duration: Duration.zero, setsDone: 0, setsPlanned: 20, exercisesDone: 0, exercisesPlanned: 6)), contains('Aucune série'));
    expect(coachNote(const SessionStats(duration: Duration.zero, setsDone: 5, setsPlanned: 20, exercisesDone: 1, exercisesPlanned: 6, records: ['a', 'b'])), contains('2 records battus'));
    expect(formatVolume(1000), '1 000 kg');
    expect(formatVolume(12500), '12,5 t');
  });
}
