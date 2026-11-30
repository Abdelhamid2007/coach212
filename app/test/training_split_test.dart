import 'package:coach212/core/models.dart';
import 'package:coach212/core/templates.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Profile homme({TrainingPlace place = TrainingPlace.salle, int days = 4, List<Equipment> eq = const []}) => Profile(
    sex: Sex.homme, age: 30, heightCm: 180, weightKg: 85, activity: ActivityLevel.modere, goal: Goal.priseMuscle)
  ..place = place
  ..equipment = eq
  ..trainingDaysPerWeek = days;

Set<Muscle> muscles(Workout w) => {for (final e in w.exercises) e.exercise.muscle};

void main() {
  group('Systèmes d\'entraînement', () {
    test('automatique = comportement d\'origine', () {
      final p = homme(days: 4);
      final prog = generateProgram(p);
      expect(prog.split, TrainingSplit.auto);
      expect(prog.workouts.map((w) => w.name), ['Haut du corps A', 'Bas du corps A', 'Haut du corps B', 'Bas du corps B']);
      expect(generateProgram(p, split: TrainingSplit.auto).toJson(), prog.toJson());
      expect(generateProgram(homme(days: 3)).workouts.first.name, 'Corps entier A');
    });

    test('Push / Pull / Legs', () {
      final prog = generateProgram(homme(days: 3), split: TrainingSplit.ppl);
      expect(prog.workouts.map((w) => w.name), ['Poussée', 'Tirage', 'Jambes']);
      expect(muscles(prog.workouts[0]), {Muscle.pectoraux, Muscle.epaules, Muscle.triceps});
      expect(muscles(prog.workouts[1]), containsAll({Muscle.dos, Muscle.biceps}));
      expect(muscles(prog.workouts[1]), isNot(contains(Muscle.pectoraux)));
      expect(muscles(prog.workouts[2]), containsAll({Muscle.quadriceps, Muscle.ischios, Muscle.fessiers}));
      expect(prog.workouts[1].exercises.any((e) => e.exerciseId == 'face_pull'), isTrue);
      // 6 séances par semaine : variantes A et B avec d'autres exercices.
      final six = generateProgram(homme(days: 6), split: TrainingSplit.ppl);
      expect(six.workouts.map((w) => w.name), ['Poussée A', 'Tirage A', 'Jambes A', 'Poussée B', 'Tirage B', 'Jambes B']);
      expect(six.workouts[0].exercises.first.exerciseId, isNot(six.workouts[3].exercises.first.exerciseId));
    });

    test('Push / Pull / Legs + Bras', () {
      final prog = generateProgram(homme(days: 4), split: TrainingSplit.pplArms);
      expect(prog.workouts.map((w) => w.name), ['Poussée', 'Tirage', 'Jambes', 'Bras']);
      expect(muscles(prog.workouts[3]), containsAll({Muscle.biceps, Muscle.triceps}));
      expect(prog.notes, isNot(contains('Cycle de')));
      // 3 séances par semaine : le coach est prévenu que le cycle dure plus d'une semaine.
      expect(generateProgram(homme(days: 3), split: TrainingSplit.pplArms).notes, contains('Cycle de 4 séances pour 3 séances'));
    });

    test('Haut / bas du corps', () {
      expect(generateProgram(homme(days: 2), split: TrainingSplit.upperLower).workouts.map((w) => w.name), ['Haut du corps', 'Bas du corps']);
      final prog = generateProgram(homme(days: 4), split: TrainingSplit.upperLower);
      expect(prog.workouts.map((w) => w.name), ['Haut du corps A', 'Bas du corps A', 'Haut du corps B', 'Bas du corps B']);
      expect(muscles(prog.workouts[1]).intersection({Muscle.pectoraux, Muscle.dos, Muscle.epaules}), isEmpty);
    });

    test('Un muscle par jour', () {
      final prog = generateProgram(homme(days: 5), split: TrainingSplit.broSplit);
      expect(prog.workouts.map((w) => w.name), ['Pectoraux', 'Dos', 'Épaules', 'Bras', 'Jambes']);
      expect(muscles(prog.workouts[0]), {Muscle.pectoraux, Muscle.abdos});
      expect(muscles(prog.workouts[1]), {Muscle.dos, Muscle.epaules});
      expect(muscles(prog.workouts[3]), {Muscle.biceps, Muscle.triceps});
      expect(prog.workouts[0].exercises.length, greaterThanOrEqualTo(4));
    });

    test('chaque système : exercices existants, matériel respecté, vidéo de démo', () {
      for (final place in [TrainingPlace.salle, TrainingPlace.maison]) {
        for (final split in TrainingSplit.values) {
          for (final days in [2, 3, 4, 5, 6]) {
            final p = homme(place: place, days: days, eq: place == TrainingPlace.maison ? [Equipment.aucun] : []);
            final eq = clientEquipment(p);
            final prog = generateProgram(p, split: split);
            final reason = '${place.name} ${split.name} $days j';
            expect(prog.workouts, isNotEmpty, reason: reason);
            for (final w in prog.workouts) {
              expect(w.exercises.length, greaterThanOrEqualTo(3), reason: '$reason ${w.name}');
              expect(w.exercises.map((e) => e.exerciseId).toSet().length, w.exercises.length, reason: '$reason ${w.name} doublon');
              for (final e in w.exercises) {
                expect(e.exercise.availableWith(eq), isTrue, reason: '$reason ${e.exerciseId}');
                if (!exercisesAwaitingVideo.contains(e.exerciseId)) expect(e.youtubeId, isNotNull, reason: '$reason ${e.exerciseId}');
              }
            }
          }
        }
      }
    });

    test('Full body', () {
      final prog = generateProgram(homme(days: 3), split: TrainingSplit.fullBody);
      expect(prog.workouts.map((w) => w.name), ['Corps entier A', 'Corps entier B', 'Corps entier C']);
      for (final w in prog.workouts) {
        expect(muscles(w), containsAll({Muscle.pectoraux, Muscle.dos}), reason: w.name);
        expect(muscles(w).intersection({Muscle.quadriceps, Muscle.fessiers, Muscle.ischios}), isNotEmpty, reason: w.name);
      }
      expect(generateProgram(homme(days: 2), split: TrainingSplit.fullBody).workouts, hasLength(2));
      expect(TrainingSplit.fullBody.timeLabel, '2 à 3 j/sem. · 60 à 75 min par séance');
    });

    test('choix du client, sauf si le coach impose un système', () {
      final p = homme()..trainingSplit = 'fullBody';
      expect(Profile.fromJson(p.toJson()).trainingSplit, 'fullBody');
      expect(Profile.fromJson({}).trainingSplit, 'auto');
      expect(effectiveSplit(TrainingSplit.auto, p), TrainingSplit.fullBody);
      expect(effectiveSplit(TrainingSplit.ppl, p), TrainingSplit.ppl);
      expect(effectiveSplit(TrainingSplit.auto, homme()), TrainingSplit.auto);
    });

    test('système gardé dans le JSON et par les modèles', () {
      final prog = generateProgram(homme(), split: TrainingSplit.broSplit);
      expect(prog.toJson()['split'], 'broSplit');
      expect(Program.fromJson(prog.toJson()).split, TrainingSplit.broSplit);
      // Ancien programme sans système : reste lisible.
      expect(Program.fromJson({'name': 'x', 'workouts': []}).split, isNull);
      expect(TrainingSplit.parse('inconnu'), TrainingSplit.auto);
      final t = ProgramTemplate(id: 't', program: prog);
      expect(ProgramTemplate.fromJson({...t.toJson(), 'id': 't'}).program.split, TrainingSplit.broSplit);
      expect(applyProgramTemplate(t, homme(place: TrainingPlace.maison, eq: [Equipment.halteres])).program.split, TrainingSplit.broSplit);
      expect(starterProgramTemplates.firstWhere((t) => t.id == 'starter_salle_ppl').program.split, TrainingSplit.ppl);
    });
  });

  testWidgets('coach : choisit le système d\'un client, le client le reçoit', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = homme(days: 3).toJson();
    fake.currentUser = 'coach1';
    final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
    await tester.runAsync(session.start);
    await tester.pumpWidget(Coach212App(session: session));
    await tester.pumpAndSettle();

    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty) {
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
        await tester.scrollUntilVisible(f, -300, scrollable: list);
      }
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pumpAndSettle();
    }

    await tap(find.text('Client Test'));
    await tap(find.text('Entraînement'));
    expect(find.text('Système d\'entraînement'), findsOneWidget);
    expect(find.textContaining('Corps entier A'), findsWidgets);

    // Client sans programme envoyé : le choix s'applique tout de suite.
    await tap(find.byKey(const ValueKey('split_ppl')));
    expect(fake.splits['client1'], 'ppl');
    expect(find.text('Poussée'), findsOneWidget);
    await tap(find.text('Envoyer au client'));
    expect(fake.plans['client1/training']!['split'], 'ppl');

    // Programme déjà envoyé : confirmation, puis nouveau programme à envoyer.
    await tap(find.byKey(const ValueKey('split_broSplit')));
    expect(find.text('Passer en « Un muscle par jour » ?'), findsOneWidget);
    await tap(find.text('Regénérer'));
    expect(fake.splits['client1'], 'broSplit');
    expect(find.textContaining('pas encore envoyé'), findsOneWidget);
    expect(fake.plans['client1/training']!['split'], 'ppl');
    expect(find.textContaining('cycle de 5 séances'), findsOneWidget);
  });

  test('client sans programme envoyé : séance générée avec le système du coach', () async {
    SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = homme(days: 6).toJson();
    fake.splits['client1'] = 'pplArms';
    fake.currentUser = 'client1';
    final data = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    await data.load();
    expect(data.split, TrainingSplit.pplArms);
    final names = <String>[];
    for (var i = 0; i < 4; i++) {
      final w = data.workoutFor(DateTime(2026, 12, 10));
      if (w != null) names.add(w.name);
      // Séance faite : la suivante du cycle est proposée.
      data.sessions.add({'id': 's$i', 'date': '2026-12-0${i + 1}', 'data': {}});
    }
    expect(names, ['Poussée', 'Tirage', 'Jambes', 'Bras']);
  });

  testWidgets('client : choisit son système dans son profil et le change plus tard', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = homme(days: 3).toJson();
    fake.currentUser = 'client1';
    final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
    await tester.runAsync(session.start);
    await tester.pumpWidget(Coach212App(session: session));
    await tester.pumpAndSettle();

    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty) {
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
        await tester.scrollUntilVisible(f, 300, scrollable: list);
      }
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await tester.pumpAndSettle();
    }

    Future<void> show(Finder f) async {
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
      await tester.scrollUntilVisible(f, 300, scrollable: list);
    }

    await tap(find.text('Séance'));
    await show(find.text('Système : Automatique'));
    await tap(find.byKey(const ValueKey('change_split')));
    expect(find.textContaining('60 à 75 min par séance'), findsOneWidget);
    await tap(find.byKey(const ValueKey('profile_split_fullBody')));
    await tap(find.byKey(const ValueKey('profile_save')));
    expect(fake.profiles['client1']!['trainingSplit'], 'fullBody');
    await show(find.text('Système : Full body (corps entier)'));
    expect(find.textContaining('Full body · 3 j/sem.'), findsWidgets);
  });
}
