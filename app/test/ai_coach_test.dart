import 'package:coach212/core/ai_coach.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/ai_coach_card.dart';
import 'package:coach212/ui/client/scan.dart';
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
      expect(s.nextRunAt!.difference(s.lastRunAt!).inDays, 7);
      expect(s.history[1].changes, [
        'Calories : 2300 → 2150 kcal (−150)',
        'Protéines : 170 → 180 g (+10)',
        'Glucides : 245 → 200 g (−45)',
        'Repas : automatique → ${MealStructure.troisPlusSnack.label}',
      ]);
      expect(s.history[1].guards, hasLength(1));
      expect(AiAdjustment.fromJson({'id': 3, 'status': 'inconnu', 'reason': ''}).status, AiStatus.error);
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
}
