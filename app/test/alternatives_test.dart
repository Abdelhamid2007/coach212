import 'package:coach212/core/alternatives.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const gym = {Equipment.salleComplete};
  const home = {Equipment.aucun};

  group('exercices de remplacement', () {
    test('chaque exercice a un geste et au moins une alternative en salle', () {
      for (final e in exercises) {
        expect(exerciseMovement[e.id], isNotNull, reason: e.id);
        expect(exerciseAlternatives(e.id, {...gym, Equipment.elastiques}), isNotEmpty, reason: e.id);
      }
    });

    test('à la maison sans matériel : chaque exercice à appareil a un remplaçant pour les mêmes muscles', () {
      for (final e in exercises.where((e) => e.equipment.isNotEmpty)) {
        final alt = exerciseAlternatives(e.id, home);
        expect(alt, isNotEmpty, reason: e.id);
        expect(alt.first.score, greaterThanOrEqualTo(2), reason: '${e.id} → ${alt.first.exercise.id}');
        expect(alt.every((a) => a.exercise.equipment.isEmpty), isTrue, reason: e.id);
      }
      expect(exerciseAlternatives('curl_halteres', home).first.exercise.id, 'curl_serviette');
      expect(exerciseAlternatives('leg_curl', home).first.exercise.id, 'leg_curl_glisse');
      expect(exerciseAlternatives('hip_thrust', home).first.exercise.id, isIn(['pont_fessier', 'pont_fessier_unilateral']));
      expect(exerciseAlternatives('dm_halteres', home).first.exercise.id, 'pike_pushup');
    });

    test('matériel du jour : à la maison, pas de machines de salle', () {
      final p = Profile()..place = TrainingPlace.salle..equipment = [Equipment.halteres];
      expect(dayEquipment(p, TrainingPlace.salle), contains(Equipment.salleComplete));
      expect(dayEquipment(p, TrainingPlace.maison), {Equipment.halteres, Equipment.aucun});
    });

    test('presse à cuisses : squats d\'abord, puis fentes', () {
      final alt = exerciseAlternatives('presse', gym);
      expect(alt.first.exercise.id, isIn(['squat_barre', 'goblet_squat']));
      expect(alt.first.reason, 'Même mouvement');
      final ids = alt.map((a) => a.exercise.id).toList();
      expect(ids, containsAll(['squat_barre', 'goblet_squat', 'squat']));
      expect(ids.indexOf('squat'), lessThan(ids.indexOf('fentes')));
      expect(ids, isNot(contains('presse')));
      // Tous travaillent les quadriceps.
      expect(alt.every((a) => a.exercise.muscle == Muscle.quadriceps), isTrue);
    });

    test('seulement avec le matériel du client', () {
      final alt = exerciseAlternatives('tirage_vertical', home);
      expect(alt, isNotEmpty);
      expect(alt.every((a) => a.exercise.availableWith(home)), isTrue);
      expect(alt.map((a) => a.exercise.id), contains('rowing_serviette'));
      expect(exerciseAlternatives('tirage_vertical', gym).first.exercise.id, 'tractions');
      // Leg curl en salle : leg curl glissé (même geste), puis soulevés de terre (geste proche).
      final legCurl = exerciseAlternatives('leg_curl', gym).map((a) => a.exercise.id).toList();
      expect(legCurl.first, 'leg_curl_glisse');
      expect(legCurl, containsAll(['sdt_roumain', 'sdt_une_jambe']));
      expect(exerciseAlternatives('leg_curl', gym)[1].reason, startsWith('Mouvement proche'));
    });

    test('remplacer garde séries, reps et repos, et revenir annule', () {
      final pe = ProgramExercise('presse', 4, '8-12', 120, note: 'lent', videoUrl: 'https://youtu.be/abcdefghijk');
      final s = swapExercise(pe, 'goblet_squat');
      expect((s.exerciseId, s.sets, s.reps, s.restSec, s.note, s.replaces, s.videoUrl), ('goblet_squat', 4, '8-12', 120, 'lent', 'presse', ''));
      final s2 = swapExercise(s, 'squat_barre');
      expect(s2.replaces, 'presse');
      final back = swapExercise(s2, 'presse');
      expect((back.exerciseId, back.replaces), ('presse', null));
      expect(ProgramExercise.fromJson(s.toJson()).replaces, 'presse');
    });

    test('remplacements gardés appliqués à la séance', () {
      final w = Workout('Jambes', [ProgramExercise('presse', 3, '10', 90), ProgramExercise('leg_curl', 3, '12', 60)]);
      final out = applySwaps(w, {'presse': 'goblet_squat', 'leg_curl': 'inconnu'});
      expect(out.exercises.map((e) => e.exerciseId), ['goblet_squat', 'leg_curl']);
      expect(out.exercises.first.replaced?.name, 'Presse à cuisses');
      expect(sessionSwaps({'swaps': [{'from': 'presse', 'to': 'goblet_squat'}]}), [('presse', 'goblet_squat')]);
      expect(swapLabel('presse', 'goblet_squat'), 'Presse à cuisses → Goblet squat');
    });
  });

  testWidgets('séance : remplacer la presse par le goblet squat, charges suivies et choix gardé', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..profile = (Profile()..place = TrainingPlace.salle..equipment = [Equipment.halteres])
      ..sessions = [
        {
          'id': '2026-11-10',
          'date': '2026-11-10',
          'data': {
            'workout': 'Jambes',
            'durationMin': 40,
            'sets': [{'exerciseId': 'goblet_squat', 'weight': 20, 'reps': 12}, {'exerciseId': 'goblet_squat', 'weight': 20, 'reps': 12}],
          },
        },
      ];
    final workout = Workout('Jambes', [ProgramExercise('presse', 2, '10-12', 0)]);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil'))));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: DateTime(2026, 11, 17), workout: workout)));
    await tester.pumpAndSettle();
    expect(find.text('Presse à cuisses'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('swap_0')));
    await tester.pumpAndSettle();
    expect(find.text('Remplacer « Presse à cuisses »'), findsOneWidget);
    expect(find.byKey(const ValueKey('swap_goblet_squat')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swap_keep')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('swap_goblet_squat')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // Le goblet squat reprend son propre historique et sa proposition de charge.
    expect(find.text('Goblet squat'), findsOneWidget);
    expect(find.text('Remplace Presse à cuisses'), findsOneWidget);
    expect(find.textContaining('Dernière fois (10 nov.) : 20 kg × 12, 20 kg × 12'), findsOneWidget);
    expect(find.widgetWithText(TextField, '22,5'), findsNWidgets(2));
    expect(client.swaps, {'presse': 'goblet_squat'});
    expect(fake.records['client1/swap']!['exercices']!['data'], {'swaps': {'presse': 'goblet_squat'}});

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pumpAndSettle();
    // Record battu (le message s'affiche après celui du remplacement gardé).
    expect(find.byIcon(Icons.emoji_events), findsOneWidget);
    await tester.tap(find.text('Terminer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final saved = fake.records['client1/session']!.values.single['data'] as Map;
    expect((saved['sets'] as List).single, {'exerciseId': 'goblet_squat', 'weight': 22.5, 'reps': 10, 'pr': true, 'replaces': 'presse'});
    expect(saved['swaps'], [{'from': 'presse', 'to': 'goblet_squat'}]);

    // La séance suivante propose directement le goblet squat.
    client.program = Program('P', [workout]);
    final day = [for (var i = 0; i < 7; i++) DateTime(2026, 11, 24 + i)].firstWhere((d) => client.dayContext(d).training);
    final next = client.workoutFor(day)!;
    expect(next.exercises.single.exerciseId, 'goblet_squat');
    expect(next.exercises.single.replaces, 'presse');
  });

  testWidgets('séance du jour : bouton ⇄ visible avant de démarrer, remplacement pour aujourd\'hui à la maison', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..profile = (Profile()..place = TrainingPlace.maison..equipment = [Equipment.aucun])
      ..program = Program('P', [Workout('Jambes', [ProgramExercise('presse', 3, '10-12', 90), ProgramExercise('leg_curl', 3, '12', 60)])]);
    final day = [for (var i = 0; i < 7; i++) DateTime(2026, 12, 1 + i)].firstWhere((d) => client.dayContext(d).training);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListenableBuilder(listenable: client, builder: (_, _) => TrainingTab(client: client, date: day)))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Un appareil manque ?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day_swap_leg_curl')));
    await tester.pumpAndSettle();
    // Client sans matériel : seulement des exercices au poids du corps, le leg curl glissé en premier.
    expect(find.text('Remplacer « Leg curl »'), findsOneWidget);
    expect(find.byKey(const ValueKey('swap_none')), findsNothing);
    expect(find.byKey(const ValueKey('swap_leg_curl')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('swap_leg_curl_glisse')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(client.daySwaps(day), {'leg_curl': 'leg_curl_glisse'});
    expect(client.swaps, isEmpty);
    expect(client.workoutFor(day)!.exercises.map((e) => e.exerciseId), ['presse', 'leg_curl_glisse']);
    expect(find.text('Leg curl glissé au sol'), findsWidgets);
    expect(find.textContaining('remplace Leg curl'), findsOneWidget);
    // Le lendemain d'entraînement, le programme revient au leg curl (remplacement du jour seulement).
    final other = [for (var i = 1; i < 8; i++) day.add(Duration(days: i))].firstWhere((d) => client.dayContext(d).training);
    expect(client.workoutFor(other)!.exercises.map((e) => e.exerciseId), contains('leg_curl'));
  });

  testWidgets('fiche d\'animation : bouton pour choisir un autre exercice', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..profile = (Profile()..place = TrainingPlace.maison..equipment = [Equipment.aucun])
      ..program = Program('P', [Workout('Jambes', [ProgramExercise('presse', 3, '10-12', 90), ProgramExercise('leg_curl', 3, '12', 60)])]);
    final day = [for (var i = 0; i < 7; i++) DateTime(2026, 12, 1 + i)].firstWhere((d) => client.dayContext(d).training);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListenableBuilder(listenable: client, builder: (_, _) => TrainingTab(client: client, date: day)))));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Leg curl').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exercise-animation')), findsOneWidget);
    await tester.tap(find.byKey(const Key('animation-swap')));
    await tester.pumpAndSettle();
    expect(find.text('Remplacer « Leg curl »'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swap_leg_curl_glisse')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(client.daySwaps(day), {'leg_curl': 'leg_curl_glisse'});
  });
}
