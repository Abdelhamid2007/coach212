import 'package:coach212/core/models.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:coach212/ui/client/burn_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';

void main() {
  tearDown(() => appLang = AppLang.fr);

  ClientData client() {
    final fake = FakeBackend()..addUser('client1', 'client');
    return ClientData(Api(client: fake.client, baseUrl: 'http://api'), 'client1')
      ..profile = (Profile()..weightKg = 80)
      ..dayLogs = {
        '2026-12-16': {'steps': 10000},
        '2026-12-02': {'steps': 8000},
      }
      ..sessions = [
        {
          'date': '2026-12-15',
          'data': {
            'durationMin': 60,
            'sets': [{'exerciseId': 'squat_barre', 'weight': 60, 'reps': 8}],
          },
        },
      ];
  }

  testWidgets('graphe des calories brûlées : marche + entraînement, périodes au choix', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: BurnChartCard(client: client(), now: DateTime(2026, 12, 16))))));
    await tester.pumpAndSettle();
    // 7 jours : 10 000 pas (336 kcal) + 1 h de musculation (320 kcal).
    expect(find.text('Calories brûlées'), findsOneWidget);
    expect(find.text('656 kcal au total'), findsOneWidget);
    expect(find.text('Marche 336 kcal'), findsOneWidget);
    expect(find.text('Entraînement 320 kcal'), findsOneWidget);
    // 15 jours : les 8 000 pas du 2 décembre s'ajoutent.
    await tester.tap(find.byKey(const Key('burn-period-twoWeeks')));
    await tester.pumpAndSettle();
    expect(find.text('Marche 605 kcal'), findsOneWidget);
    // 1 an, par mois : aucune erreur d'affichage.
    await tester.tap(find.byKey(const Key('burn-period-year')));
    await tester.pumpAndSettle();
    expect(find.text('925 kcal au total'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graphe traduit en arabe, sans erreur', (tester) async {
    appLang = AppLang.ar;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: BurnChartCard(client: client(), now: DateTime(2026, 12, 16))))));
    await tester.pumpAndSettle();
    expect(find.text('السعرات المحروقة'), findsOneWidget);
    expect(find.text('656 سعرة في المجموع'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('textes du graphe en anglais', () {
    appLang = AppLang.en;
    expect(tr('Du 3/12 au 9/12'), '3/12 to 9/12');
    expect(tr('Meilleur jour : mer. 16 déc. (656 kcal)'), startsWith('Best day: '));
    expect(tr('Entraînement : 320 kcal'), 'Training: 320 kcal');
    expect(tr('412 kcal / jour en moyenne'), '412 kcal / day on average');
  });
}
