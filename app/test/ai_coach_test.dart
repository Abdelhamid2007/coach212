import 'package:coach212/core/ai_coach.dart';
import 'package:coach212/core/daily.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/strength.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/ai_coach_card.dart';
import 'package:coach212/ui/client/progress_tab.dart' show bilanDue, photosNeeded;
import 'package:coach212/ui/client/scan.dart';
import 'package:coach212/ui/exercise_animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

void main() {
  ScannerPage.cameraEnabled = false;
  ExerciseAnimation.play = false;

  group('modèle', () {
    test('lit l\'historique et décrit les changements', () {
      final s = AiCoachState.fromJson({
        'mode': 'auto', 'active': true, 'configured': true, 'hasHumanCoach': true, 'lastRunAt': '2026-11-23T08:00:00.000Z',
        'history': [
          {'id': 2, 'createdAt': '2026-11-23T08:00:00.000Z', 'status': 'kept', 'reason': 'Bon rythme'},
          {
            'id': 1, 'createdAt': '2026-11-16T08:00:00.000Z', 'status': 'applied', 'reason': 'Stagnation',
            'before': {'kcal': 2300, 'proteinG': 170, 'fatG': 70, 'carbsG': 245, 'mealStructure': null},
            'after': {'kcal': 2150, 'proteinG': 180, 'fatG': 70, 'carbsG': 200, 'mealStructure': 'troisPlusSnack'},
            'guards': ['Baisse limitée à -250 kcal par semaine'],
          },
        ],
      });
      expect(s.history, hasLength(2));
      expect(s.lastApplied!.id, 1);
      // Prochain bilan : le vendredi qui suit (le 23/11 est un lundi).
      expect(s.nextRunAt, DateTime(2026, 11, 27));
      expect(s.history[1].changes, [
        'Calories : 2300 → 2150 kcal (−150)',
        'Protéines : 170 → 180 g (+10)',
        'Glucides : 245 → 200 g (−45)',
        'Repas : automatique → ${MealStructure.troisPlusSnack.label}',
      ]);
      expect(s.history[1].guards, hasLength(1));
      expect(AiAdjustment.fromJson({'id': 3, 'status': 'inconnu', 'reason': ''}).status, AiStatus.error);
    });

    test('lit l\'évaluation du bilan et les charges', () {
      final s = AiCoachState.fromJson({
        'mode': 'off', 'active': true, 'configured': true, 'hasHumanCoach': false, 'photoConsent': true,
        'history': [
          {'id': 3, 'createdAt': '2026-11-30T09:00:00.000Z', 'status': 'pending', 'reason': 'Analyse en cours…'},
          {
            'id': 2, 'createdAt': '2026-11-27T09:00:00.000Z', 'status': 'applied', 'reason': 'Progrès',
            'assessment': {'bodyFatPct': 17.5, 'bodyFatLow': 15.5, 'bodyFatHigh': 19.5, 'photoComparison': 'Taille plus fine', 'trainingSummary': 'Squat +5 kg', 'photosAnalysed': 8},
            'loadsBefore': {'squat_barre': {'weightKg': 80, 'reps': 10, 'sets': 3}},
            'loadsAfter': {'squat_barre': {'weightKg': 82.5, 'reps': 8, 'sets': 3, 'note': '+2,5 kg', 'setAt': '2026-11-27T12:00:00.000Z'}, 'pompes': {'weightKg': 0, 'reps': 15, 'sets': 4}},
          },
          {'id': 1, 'createdAt': '2026-11-20T09:00:00.000Z', 'status': 'kept', 'reason': 'ok', 'assessment': {'bodyFatPct': 18.5}},
        ],
      });
      expect(s.running, isTrue);
      expect(s.photoConsent, isTrue);
      final a = s.history[1];
      expect(a.assessment!.bodyFatLabel, '≈ 17,5 % (entre 15,5 et 19,5 %)');
      expect(a.loadChanges, [
        'Squat barre : 80 kg × 10 reps × 3 séries → 82,5 kg × 8 reps × 3 séries (+2,5 kg)',
        'Pompes : 15 reps × 4 séries',
      ]);
      expect(s.bodyFatTrend.map((e) => e.$2), [17.5, 18.5]);
    });
  });

  group('bilan du vendredi', () {
    test('rappel le vendredi à 10 h seulement', () {
      final p = Profile();
      final ctx = DayContext(mode: DayMode.bureau, place: TrainingPlace.salle);
      final friday = remindersForDay(p, ctx, 3000, date: DateTime(2026, 12, 4)).where((r) => r.kind == 'bilan').toList();
      expect(friday.single.time, '10:00');
      expect(remindersForDay(p, ctx, 3000, date: DateTime(2026, 12, 3)).where((r) => r.kind == 'bilan'), isEmpty);
    });

    test('bilan attendu du vendredi 10 h jusqu\'à son envoi', () {
      final c = ClientData(Api(client: FakeBackend().client, baseUrl: 'http://api'), 'x');
      expect(bilanDue(c, DateTime(2026, 12, 4, 9, 30)), isFalse);
      expect(bilanDue(c, DateTime(2026, 12, 4, 10)), isTrue);
      expect(bilanDue(c, DateTime(2026, 12, 6, 18)), isTrue);
      expect(bilanDue(c, DateTime(2026, 12, 7, 18)), isFalse); // lundi
      c.checkins = [{'id': '2026-12-05', 'date': '2026-12-05', 'data': {}}];
      expect(bilanDue(c, DateTime(2026, 12, 6, 18)), isFalse);
    });

    test('jour du bilan choisi par le client, et photos toutes les 2 semaines', () {
      final c = ClientData(Api(client: FakeBackend().client, baseUrl: 'http://api'), 'x')..profile = (Profile()..checkinDay = DateTime.monday);
      expect(bilanDue(c, DateTime(2026, 12, 4, 12)), isFalse); // vendredi
      expect(bilanDue(c, DateTime(2026, 12, 7, 12)), isTrue); // lundi
      expect(bilanDue(c, DateTime(2026, 12, 9, 12)), isTrue); // mercredi, rattrapage
      expect(bilanDue(c, DateTime(2026, 12, 10, 12)), isFalse);
      final ctx = DayContext(mode: DayMode.bureau, place: TrainingPlace.salle);
      expect(remindersForDay(c.profile!, ctx, 3000, date: DateTime(2026, 12, 7)).where((r) => r.kind == 'bilan'), hasLength(1));
      expect(photosNeeded(c, DateTime(2026, 12, 7)), isTrue);
      c.photos = [for (final pose in ['face', 'dos', 'gauche', 'droite']) {'id': pose, 'date': '2026-11-30', 'data': {'pose': pose}}];
      expect(photosNeeded(c, DateTime(2026, 12, 7)), isFalse);
      expect(photosNeeded(c, DateTime(2026, 12, 14)), isTrue);
    });

    test('la charge fixée par l\'IA passe avant la double progression, jusqu\'à la séance suivante', () {
      final pe = ProgramExercise('squat_barre', 3, '8-12', 120);
      final ai = AiLoad(weightKg: 82.5, reps: 8, sets: 3, note: '+2,5 kg', setAt: DateTime(2026, 11, 27, 12));
      final before = ExercisePerf(DateTime(2026, 11, 25), const [SetLog(80, 12), SetLog(80, 12), SetLog(80, 12)]);
      final after = ExercisePerf(DateTime(2026, 11, 29), const [SetLog(82.5, 8), SetLog(82.5, 8), SetLog(82.5, 8)]);
      expect(suggestForSession(pe, before, ai)!.weight, 82.5);
      expect(suggestForSession(pe, before, ai)!.reason, contains('coach IA'));
      expect(suggestForSession(pe, after, ai)!.reason, isNot(contains('coach IA')));
      expect(suggestForSession(pe, before, null)!.reason, isNot(contains('coach IA')));
    });
  });

  testWidgets('coach : active le coach IA, lance l\'analyse et annule', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'coach1', size: const Size(1280, 900));
    await tapText(tester, 'Client Test');
    await tapText(tester, 'Nutrition');
    await settle(tester);
    expect(find.text('Coach IA'), findsOneWidget);
    expect(find.text('Désactivé pour ce client'), findsOneWidget);
    await tapText(tester, 'Ajuster le plan automatiquement chaque semaine');
    await settle(tester);
    expect(fake.aiCoach['client1']!['mode'], 'auto');
    await tapText(tester, 'Tester la clé');
    await settle(tester);
    expect(find.text('La clé fonctionne : l\'IA répond.'), findsOneWidget);
    await tapText(tester, 'OK');
    await tapText(tester, 'Analyser maintenant');
    await settle(tester);
    expect(fake.aiRuns, 1);
    expect(find.text('• Calories : 2300 → 2150 kcal (−150)'), findsOneWidget);
    expect(find.text('Poids stable depuis 2 semaines avec un bon suivi.'), findsOneWidget);
    // Le formulaire du coach reprend les nouvelles cibles.
    expect(find.widgetWithText(TextFormField, '2150'), findsOneWidget);
    await tapText(tester, 'Annuler ce changement');
    await tapText(tester, 'Annuler l\'ajustement');
    await settle(tester);
    expect(find.text('Ajustement annulé'), findsOneWidget);
    expect(fake.plans['client1/targets']!['overrides']['kcal'], 2300);
  });

  testWidgets('client sans coach humain : carte « Mon coach IA », analyse et message', (tester) async {
    // L'écran d'un client sans coach arrivera avec la marketplace : on teste la carte seule.
    final fake = FakeBackend()..addUser('solo', 'client');
    fake.profiles['solo'] = Profile().toJson();
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'solo');
    await tester.runAsync(client.load);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [AiCoachCard(client: client)]))));
    await settle(tester);
    expect(find.text('Mon coach IA'), findsOneWidget);
    expect(find.text('Désactivé pour ce client'), findsNothing);
    await tapText(tester, 'Analyser ma semaine');
    await settle(tester);
    // Le client lit le message qui lui est adressé, et les nouvelles cibles sont chargées.
    expect(find.text('Bravo pour ta régularité ! On baisse un peu les calories.'), findsOneWidget);
    expect(client.overrides.kcal, 2150);
    expect(find.text('Annuler ce changement'), findsOneWidget);
  });

  testWidgets('client avec coach humain : pas de carte si l\'IA n\'est pas activée', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    await settle(tester);
    expect(find.text('Mon coach IA'), findsNothing);
  });

  testWidgets('client : bilan avec mesures, accord pour les photos, puis analyse du coach IA', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    fake.aiCoach['client1'] = {'mode': 'auto', 'active': true, 'configured': true, 'hasHumanCoach': true, 'lastRunAt': null, 'photoConsent': null, 'history': <Map<String, dynamic>>[]};
    final today = isoDate(DateTime.now());
    fake.records['client1/photo'] = {
      for (final pose in ['face', 'dos', 'gauche', 'droite']) 'p$pose': {'date': today, 'data': {'pose': pose, 'key': 'k$pose', 'url': 'http://api/photos/k$pose'}},
    };
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Progrès');
    await settle(tester);
    await tapText(tester, 'Faire mon bilan');
    // Poids et tour de taille obligatoires.
    await tapText(tester, 'Envoyer le bilan');
    expect(find.text('Indique ton poids'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Poids ce matin à jeun (kg) *'), '84,5');
    await tester.enterText(find.widgetWithText(TextFormField, 'Tour de taille (cm, au nombril) *'), '90');
    await tapText(tester, 'Envoyer le bilan');
    await settle(tester);
    expect(find.text('Analyse de tes photos par l\'IA'), findsOneWidget);
    await tapText(tester, 'J\'accepte');
    await settle(tester);
    expect(fake.aiCoach['client1']!['photoConsent'], isTrue);
    expect(fake.aiRuns, 1);
    expect(fake.records['client1/measurement']![today]!['data'], {'weight': 84.5, 'waist': 90.0});
    expect(fake.records['client1/checkin']![today]!['data']['weight'], 84.5);
    await settle(tester);
    // Retour en haut de l'onglet : la carte du coach IA s'est rechargée.
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 3000), 3000);
    await settle(tester);
    expect(find.text('Masse grasse estimée sur photos : ≈ 18 % (entre 16 et 20 %)'), findsOneWidget);
    expect(find.textContaining('Squat barre : 82,5 kg × 8 reps × 3 séries'), findsOneWidget);
    expect(fake.plans['client1/loads']!['squat_barre']['weightKg'], 82.5);
  });

  testWidgets('client : les ajouts du coach IA apparaissent dans ses repas', (tester) async {
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    // Structure avec snack fixée : sinon elle dépend du jour (séance, bureau) où le test tourne.
    fake.profiles['client1'] = (Profile()..mealStructure = MealStructure.troisPlusSnack).toJson();
    fake.plans['client1/targets'] = {
      'overrides': {'proteinG': 180},
      'aiAdditions': [{'foodId': 'yaourt_grec', 'grams': 150, 'slot': 'snack', 'nutrient': 'proteines', 'reason': 'Pour atteindre tes protéines.'}],
    };
    await startAs(tester, fake, 'client1');
    await tapText(tester, 'Repas');
    await settle(tester);
    // Le conseil arrive dans « Pour compléter » du snack, et dans les idées de plats.
    await tester.tap(find.text('Snack').first);
    await settle(tester);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('hint-yaourt_grec')), 300,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.byKey(const ValueKey('hint-yaourt_grec')), findsOneWidget);
    expect(find.text('Conseil de ton coach IA : Pour atteindre tes protéines.'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('plate-idea')), -300,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    await settle(tester);
    await tester.tap(find.byKey(const Key('plate-idea')));
    await settle(tester);
    expect(find.text('Ajouté par ton coach IA : 150 g Yaourt type grec / skyr. Pour atteindre tes protéines.'), findsWidgets);
  });
}
