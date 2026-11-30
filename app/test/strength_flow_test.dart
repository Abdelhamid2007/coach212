import 'package:coach212/core/training.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/training_tab.dart';
import 'package:coach212/ui/exercise_video.dart';
import 'package:coach212/ui/strength_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
}
