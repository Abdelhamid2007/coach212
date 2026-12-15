import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/services/sounds.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:coach212/ui/exercise_video.dart';
import 'package:coach212/ui/strength_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Map<String, dynamic> session(String date, List<(String, double, int)> sets) => {
      'id': date,
      'date': date,
      'data': {
        'workout': 'Jambes',
        'durationMin': 50,
        'sets': [for (final s in sets) {'exerciseId': s.$1, 'weight': s.$2, 'reps': s.$3}],
      },
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('séance : dernière perf, proposition, record puis courbe', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..sessions = [
        session('2026-11-03', [('squat_barre', 55, 10), ('squat_barre', 55, 10)]),
        session('2026-11-10', [('squat_barre', 60, 10), ('squat_barre', 60, 10)]),
      ];
    final workout = Workout('Jambes', [ProgramExercise('squat_barre', 2, '8-10', 0)]);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Accueil'))));
    nav.currentState!.push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: DateTime(2026, 11, 17), workout: workout)));
    await tester.pumpAndSettle();

    expect(find.textContaining('Dernière fois (10 nov.) : 60 kg × 10, 60 kg × 10'), findsOneWidget);
    expect(find.textContaining('Proposé : 62,5 kg × 8'), findsOneWidget);
    // Le bouton vidéo reste là.
    expect(find.byType(ExerciseVideoButton), findsWidgets);
    // Les séries sont pré-remplies avec la proposition.
    expect(find.widgetWithText(TextField, '62,5'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nouveau record sur Squat barre'), findsOneWidget);
    expect(find.byIcon(Icons.emoji_events), findsOneWidget);

    // Même charge à la 2e série : pas de nouveau record.
    await tester.tap(find.byKey(const ValueKey('done_0_1')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.emoji_events), findsOneWidget);

    await tester.tap(find.text('Terminer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    final saved = fake.records['client1/session']!.values.single['data'] as Map;
    expect((saved['sets'] as List).first, {'exerciseId': 'squat_barre', 'weight': 62.5, 'reps': 8, 'pr': true});
    expect(saved['records'], 1);
    expect(client.sessions, hasLength(3));
    // Écran de fin : chiffres, record et mot du Coach IA.
    expect(find.text('Séance terminée'), findsOneWidget);
    expect(find.text('2/2'), findsWidgets);
    expect(find.text('1 000 kg'), findsOneWidget); // 62,5 kg × 8 × 2
    expect(find.descendant(of: find.byType(ListTile), matching: find.textContaining('Squat barre : ')), findsOneWidget);
    expect(find.textContaining('1 record battu'), findsWidgets);
    // Calories estimées (chrono à zéro : ~2 min 30 par série) : affichées et ajoutées au « Dépensé » du jour.
    expect(find.byKey(const ValueKey('summary_kcal')), findsOneWidget);
    // Fête plein écran de fin de séance (confettis, trophée, fanfare), à fermer d'abord.
    expect(find.text('Séance terminée !'), findsOneWidget);
    expect(find.text('Records battus : 1. Bravo, tu progresses !'), findsOneWidget);
    expect(Sounds.last, Sfx.victory);
    await tester.tap(find.byKey(const Key('session-victory-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Séance terminée !'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('summary_close')));
    await tester.pumpAndSettle();
    expect(find.text('Accueil'), findsOneWidget);

    // Courbe et historique.
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StrengthOverview(sessions: client.sessions))));
    await tester.pumpAndSettle();
    expect(find.text('Squat barre'), findsOneWidget);
    expect(find.text('+6 kg'), findsOneWidget); // 1RM estimé : 73,3 → 79,2 kg
    await tester.tap(find.text('Squat barre'));
    await tester.pumpAndSettle();
    expect(find.byType(StrengthChart), findsOneWidget);
    expect(find.text('Charge max 62,5 kg'), findsOneWidget);
  });

  testWidgets('séance : reprise après fermeture de l\'app, puis enregistrée hors ligne et envoyée au retour du réseau', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.currentUser = 'client1';
    final client = ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1');
    final workout = Workout('Jambes', [ProgramExercise('squat_barre', 2, '8-10', 0)]);
    final date = DateTime(2026, 11, 17);
    Future<void> open() async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), navigatorKey: nav, home: const Scaffold(body: Text('Accueil'))));
      nav.currentState!.push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: date, workout: workout)));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.enterText(find.byKey(const ValueKey('kg_0_0')), '40');
    await tester.enterText(find.byKey(const ValueKey('reps_0_0')), '10');
    await tester.tap(find.byKey(const ValueKey('done_0_0')));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();

    // L'app se ferme (appel, batterie) puis rouvre la même séance : la série cochée est là.
    await tester.pumpWidget(const MaterialApp(home: Text('Fermé')));
    await open();
    expect(find.widgetWithText(TextField, '40'), findsNWidgets(2)); // la charge tapée a suivi sur la série 2
    expect(tester.widget<Checkbox>(find.byKey(const ValueKey('done_0_0'))).value, true);
    expect(find.textContaining('Séance reprise'), findsOneWidget);

    // Fin de séance sans réseau : rien n'est perdu.
    fake.offline = true;
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pas de réseau : séance gardée'), findsOneWidget);
    expect(fake.records['client1/session'], isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kSessionDraft), isNull);
    expect(prefs.getStringList(ClientData.kPendingSessions), hasLength(1));

    // Le réseau revient : la séance part.
    fake.offline = false;
    await tester.runAsync(() => client.flushPendingSessions());
    expect((fake.records['client1/session']!.values.single['data'] as Map)['sets'], [{'exerciseId': 'squat_barre', 'weight': 40.0, 'reps': 10}]);
    expect(prefs.getStringList(ClientData.kPendingSessions), isEmpty);
  });
}
