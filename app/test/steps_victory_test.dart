import 'package:coach212/services/sounds.dart';
import 'package:coach212/ui/client/steps_victory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(int steps, {DateTime? date}) => MaterialApp(
      home: Scaffold(body: StepsVictoryWatcher(uid: 'u1', date: date ?? DateTime.now(), steps: steps, goal: 10000)),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Sounds.last = null;
  });

  testWidgets('objectif de pas atteint : fête et fanfare, une seule fois par jour', (tester) async {
    await tester.pumpWidget(_app(9800));
    await tester.pumpAndSettle();
    expect(find.text('Objectif de pas atteint !'), findsNothing);

    await tester.pumpWidget(_app(10050));
    await tester.pumpAndSettle();
    expect(find.text('Objectif de pas atteint !'), findsOneWidget);
    expect(find.text('10 050 pas aujourd\'hui'), findsOneWidget);
    expect(Sounds.last, Sfx.victory);

    await tester.tap(find.byKey(const Key('steps-victory-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Objectif de pas atteint !'), findsNothing);

    // Les pas continuent de monter : pas de deuxième fête le même jour.
    Sounds.last = null;
    await tester.pumpWidget(_app(11200));
    await tester.pumpAndSettle();
    expect(find.text('Objectif de pas atteint !'), findsNothing);
    expect(Sounds.last, isNull);
  });

  testWidgets('pas de fête pour un jour passé', (tester) async {
    await tester.pumpWidget(_app(12000, date: DateTime.now().subtract(const Duration(days: 1))));
    await tester.pumpAndSettle();
    expect(find.text('Objectif de pas atteint !'), findsNothing);
  });
}
