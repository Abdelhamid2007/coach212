import 'package:coach212/core/alternatives.dart';
import 'package:coach212/core/exercise_anim.dart';
import 'package:coach212/core/lifestyle.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/posture.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  group('programmes de posture', () {
    test('5 programmes sans matériel, de 4 à 15 minutes', () {
      expect(posturePrograms.map((p) => p.id), ['dos_voute', 'epaules_avant', 'tete_avant', 'bassin', 'bureau']);
      for (final p in posturePrograms) {
        expect(p.workout.exercises.length, inInclusiveRange(4, 8), reason: p.id);
        for (final e in p.workout.exercises) {
          expect(e.exercise.equipment, isEmpty, reason: '${p.id} ${e.exerciseId}');
          expect(hasAnimation(e.exerciseId), isTrue, reason: 'animation locale : ${e.exerciseId}');
        }
        expect(p.minutes, inInclusiveRange(4, 15), reason: '${p.id} : ${p.minutes} min');
      }
    });

    test('séances générées : 2 exercices de posture au début, après l\'échauffement', () {
      final posture = {for (final e in exercises.where((e) => e.muscle == Muscle.posture)) e.id};
      expect(posture, hasLength(17));
      for (final place in TrainingPlace.values) {
        for (final split in TrainingSplit.values) {
          for (final days in [2, 3, 4, 5, 6]) {
            final p = Profile()
              ..place = place
              ..trainingDaysPerWeek = days;
            for (final w in generateProgram(p, split: split).workouts) {
              final ids = w.exercises.map((e) => e.exerciseId).toList();
              final at = [for (var i = 0; i < ids.length; i++) if (posture.contains(ids[i])) i];
              expect(at, hasLength(2), reason: '$place $split $days ${w.name}');
              // Juste au début, ou juste après l'échauffement cardio.
              final start = w.exercises.first.exercise.muscle == Muscle.cardio ? 1 : 0;
              expect(at, [start, start + 1], reason: '$place $split $days ${w.name} $ids');
            }
          }
        }
      }
    });

    test('posture de la séance selon la séance et le profil', () {
      final p = Profile()..trainingDaysPerWeek = 4..place = TrainingPlace.salle;
      final prog = generateProgram(p, split: TrainingSplit.upperLower);
      List<String> postureOf(Workout w) => [for (final e in w.exercises) if (e.exercise.muscle == Muscle.posture) e.exerciseId];
      expect(postureOf(prog.workouts[0]), ['anges_mur', 'chat_vache']); // haut du corps
      expect(postureOf(prog.workouts[1]), ['etirement_psoas', 'bascule_bassin']); // bas du corps
      p.lifestyle = Lifestyle(workType: WorkType.assis);
      expect(postureOf(generateProgram(p, split: TrainingSplit.upperLower).workouts[0]), ['menton_rentre', 'serrer_omoplates']);
    });

    test('remplacer un exercice de posture propose un geste proche, sans matériel', () {
      final alt = exerciseAlternatives('menton_rentre', {Equipment.aucun});
      expect(alt.first.exercise.id, isIn(['nuque_isometrique', 'etirement_trapezes']));
      expect(alt.first.reason, 'Même mouvement');
      expect(exerciseAlternatives('anges_mur', {Equipment.aucun}).map((a) => a.exercise.id), containsAll(['ytw_sol', 'serrer_omoplates']));
    });

    test('durée estimée et répétitions visées', () {
      expect(repCount('8-12'), 8);
      expect(repCount('10'), 10);
      expect(estimatedMinutes([ProgramExercise('chat_vache', 2, '30 s', 15)]), 2); // 60 + 15 + 15 s
    });

    test('programme conseillé : pause bureau si le client travaille assis', () {
      expect(suggestedPosture(null), 'dos_voute');
      expect(suggestedPosture(Profile()..lifestyle = Lifestyle(workType: WorkType.assis)), 'bureau');
      expect(suggestedPosture(Profile()..lifestyle = Lifestyle(workType: WorkType.physique)), 'dos_voute');
    });

    test('bilan des 7 derniers jours depuis le journal du jour', () {
      final logs = <String, Map<String, dynamic>>{
        '2026-12-01': {'posture': [{'program': 'bureau', 'min': 8, 'sets': 12}]},
        '2026-12-10': {'posture': [{'program': 'tete_avant', 'min': 7, 'sets': 12}, {'program': 'bureau', 'min': 6, 'sets': 10}]},
        '2026-12-12': {'steps': 4000},
      };
      final w = postureWeek(logs, DateTime(2026, 12, 12));
      expect(w.sessions, 2);
      expect(w.minutes, 13);
      expect(w.days, 1);
      expect(lastPostureDate(logs, 'bureau'), '2026-12-10');
      expect(lastPostureDate(logs, 'bassin'), isNull);
    });
  });

  testWidgets('client : séance de posture guidée depuis l\'onglet Séance, notée à part', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Séance');
    await tapText(tester, 'Posture');
    expect(find.text('Tête en avant'), findsOneWidget);
    await tapText(tester, 'Tête en avant');
    expect(find.text('Rentrer le menton (chin tuck)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('posture_start')));
    await tester.pumpAndSettle();
    expect(find.text('Posture : Tête en avant'), findsOneWidget);
    // Pas de charge ni de capteur cardio : seulement les répétitions, pré-remplies.
    expect(find.byKey(const ValueKey('kg_0_0')), findsNothing);
    expect(find.widgetWithText(TextField, '10'), findsWidgets);
    expect(find.byKey(const ValueKey('hr_connect')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.emoji_events), findsNothing); // pas de record

    await tester.tap(find.text('Terminer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Séance de posture enregistrée'), findsOneWidget);
    expect(find.textContaining('La régularité compte plus que la durée'), findsOneWidget);

    final today = isoDate(DateTime.now());
    final log = fake.records['client1/daylog']![today]!['data'] as Map;
    expect(log['posture'], [
      {'program': 'tete_avant', 'min': 0, 'sets': 1},
    ]);
    // La séance du programme n'est pas cochée et aucune séance de musculation n'est enregistrée.
    expect(log['workoutDone'], isNull);
    expect(fake.records['client1/session'], anyOf(isNull, isEmpty));

    // Fête plein écran de fin de séance, fermée avant l'écran de fin.
    expect(find.text('Séance terminée !'), findsOneWidget);
    expect(find.text('Bravo, tu as tout donné !'), findsOneWidget);
    await tester.tap(find.byKey(const Key('session-victory-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('summary_close')));
    await tester.pumpAndSettle();
    // Retour sur le programme, puis sur la liste : programme fait aujourd'hui et bilan de la semaine.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('fait le'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('posture_week')), -300);
    expect(find.byKey(const ValueKey('posture_week')), findsOneWidget);
    expect(find.textContaining('1 séance de posture'), findsOneWidget);
  });

  testWidgets('séance de muscu : les exercices de posture n\'ont ni charge ni record', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    final workout = Workout('Haut du corps', [ProgramExercise('anges_mur', 2, '10', 20), ProgramExercise('pompes', 2, '8-12', 60)]);
    await tester.pumpWidget(MaterialApp(home: LiveSession(client: client, date: DateTime(2026, 12, 12), workout: workout)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kg_0_0')), findsNothing);
    expect(find.byKey(const ValueKey('kg_1_0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.emoji_events), findsNothing);
  });
}
