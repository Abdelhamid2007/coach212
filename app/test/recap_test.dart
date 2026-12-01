import 'package:coach212/core/models.dart';
import 'package:coach212/core/recap.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

Map<String, dynamic> sess(String date, {bool pr = false}) => {'id': date, 'date': date, 'data': {'sets': [{'exerciseId': 'squat_barre', 'weight': 60, 'reps': 8, if (pr) 'pr': true}]}};

void main() {
  test('récap des 30 derniers jours', () {
    final r = monthRecap(
      now: DateTime(2026, 12, 1),
      measurements: [
        {'date': '2026-10-01', 'data': {'weight': 90}},
        {'date': '2026-11-05', 'data': {'weight': 82.4, 'waist': 95}},
        {'date': '2026-11-30', 'data': {'weight': 80.9, 'waist': 92}},
      ],
      sessions: [sess('2026-10-20'), sess('2026-11-10', pr: true), sess('2026-11-20')],
      foods: [
        {'date': '2026-11-10'}, {'date': '2026-11-10'}, {'date': '2026-11-11'},
      ],
    );
    expect(r.kgChange, -1.5);
    expect(r.waistChange, -3.0);
    expect(r.sessions, 2);
    expect(r.records, 1);
    expect(r.loggedDays, 2);
  });

  test('semaines complètes d\'affilée', () {
    // Mardi 1er décembre 2026 : semaines du 23, 16, 9 et 2 novembre.
    final s = [for (final d in ['2026-11-24', '2026-11-26', '2026-11-17', '2026-11-19', '2026-11-10', '2026-11-12', '2026-11-03']) sess(d)];
    expect(fullWeeksInARow(s, 2, DateTime(2026, 12, 1)), 3);
  });

  testWidgets('une nouvelle victoire est célébrée une seule fois', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = Profile().toJson();
    final today = DateTime.now();
    String d(int n) => isoDate(today.subtract(Duration(days: n)));
    fake.records['client1/session'] = {for (var i = 1; i <= 10; i++) d(i): sess(d(i))};
    // Badges déjà vus : tout sauf « 10 séances ».
    await startAs(tester, fake, 'client1', prefs: {'coach212_badges_seen_client1': ['first']});
    expect(find.text('Nouvelle victoire !'), findsOneWidget);
    expect(find.text('10 séances'), findsWidgets);
    await tester.tap(find.text('Super !'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle victoire !'), findsNothing);
  });
}
