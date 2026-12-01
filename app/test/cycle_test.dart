import 'package:coach212/core/cycle.dart';
import 'package:coach212/core/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('phases du cycle de 28 jours', () {
    const start = '2026-11-01';
    CyclePhase at(int day) => cycleDay(start, 28, DateTime(2026, 11, day))!.phase;
    expect(at(1), CyclePhase.regles);
    expect(at(5), CyclePhase.regles);
    expect(at(8), CyclePhase.folliculaire);
    expect(at(14), CyclePhase.ovulation);
    expect(at(18), CyclePhase.luteale);
    expect(at(26), CyclePhase.premenstruelle);
    // Le cycle recommence : 29 novembre = jour 1.
    final next = cycleDay(start, 28, DateTime(2026, 11, 29))!;
    expect(next.day, 1);
    expect(cycleDay(start, 28, DateTime(2026, 11, 10))!.daysToNext, 19);
    expect(cycleDay(null, 28, DateTime(2026, 11, 10)), isNull);
    expect(cycleDay(start, 28, DateTime(2026, 10, 10)), isNull);
  });

  testWidgets('la cliente voit sa phase et note le début de ses règles', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    final now = DateTime.now();
    fake.profiles['client1'] = (Profile()
          ..sex = Sex.femme
          ..weightKg = 65
          ..heightCm = 162
          ..age = 28
          ..lastPeriodStart = isoDate(now.subtract(const Duration(days: 2))))
        .toJson();
    await startAs(tester, fake, 'client1');
    expect(find.byKey(const Key('cycle-today')), findsOneWidget);
    expect(find.text('Jour 3 du cycle · Règles'), findsOneWidget);

    await tapText(tester, 'Progrès');
    final btn = find.text('Mes règles ont commencé');
    await tester.scrollUntilVisible(btn, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(btn);
    await tester.pumpAndSettle();
    await tester.tap(btn);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['lastPeriodStart'], isoDate(now));
  });

  testWidgets('pas de carte cycle pour un homme', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()
          ..sex = Sex.homme
          ..lastPeriodStart = '2026-11-01')
        .toJson();
    await startAs(tester, fake, 'client1');
    expect(find.byKey(const Key('cycle-today')), findsNothing);
  });
}
