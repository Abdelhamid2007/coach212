import 'package:coach212/core/daily.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/ramadan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_flow_test.dart' show startAs;
import 'fake_backend.dart';

void main() {
  test('calendrier hégirien : 1er Ramadan 1447 = 18/02/2026, Maroc un jour après', () {
    expect(hijriOf(DateTime(2026, 2, 18)), (1447, 9, 1));
    expect(hijriOf(DateTime(2026, 12, 4)).$1, 1448);
    final ma = ramadanOfHijriYear(1447);
    expect(ma.start, DateTime(2026, 2, 19));
    expect(ma.eid, DateTime(2026, 3, 20));
    expect(ramadanOfHijriYear(1447, city: 'Paris').start, DateTime(2026, 2, 18));
    expect(ramadanOfHijriYear(1448).start, DateTime(2027, 2, 9));
  });

  test('statut : à venir, jour n, fini depuis n jours', () {
    final before = ramadanStatus(DateTime(2027, 2, 3));
    expect(before.daysUntil, 6);
    expect(before.inProgress, isFalse);
    final during = ramadanStatus(DateTime(2027, 2, 20));
    expect(during.day, 12);
    final after = ramadanStatus(DateTime(2027, 3, 11));
    expect(after.daysSinceEnd, 1);
    expect(ramadanStatus(DateTime(2026, 12, 4)).daysUntil, greaterThan(60));
  });

  test('proposition : activer une semaine avant, couper après l\'Aïd, rien sans jeûne', () {
    final p = Profile();
    expect(ramadanPrompt(p, DateTime(2026, 12, 4)), isNull);
    expect(ramadanPrompt(p, DateTime(2027, 2, 3)), RamadanPrompt.activer);
    expect(ramadanPrompt(p, DateTime(2027, 2, 20)), RamadanPrompt.activer);
    p.ramadanActive = true;
    expect(ramadanPrompt(p, DateTime(2027, 2, 20)), isNull);
    expect(ramadanPrompt(p, DateTime(2027, 3, 10)), RamadanPrompt.desactiver);
    p.fastsRamadan = false;
    expect(ramadanPrompt(p, DateTime(2027, 3, 10)), isNull);
  });

  test('séance : 1 h 30 après le ftour, ou finie 10 min avant le ftour', () {
    final t = FastingTimes(DateTime(2027, 2, 20, 5, 40), DateTime(2027, 2, 20, 18, 40));
    expect(ramadanSessionStart(RamadanTraining.apres, t, 60), 18 * 60 + 40 + 90);
    expect(ramadanSessionStart(RamadanTraining.avant, t, 45), 18 * 60 + 40 - 55);
    final p = Profile()..ramadanTraining = 'avant';
    expect(Profile.fromJson(p.toJson()).ramadanTraining, 'avant');
    expect(Profile.fromJson(Profile().toJson()).ramadanTraining, 'apres');
    final day = DateTime(2027, 2, 20);
    final ftour = fastingTimes(day, p.city)!.maghrib;
    final start = parseMinutes(suggestedTrainingTime(p, DayContext(mode: DayMode.jeune, fasting: true), date: day));
    expect(start, lessThan(ftour.hour * 60 + ftour.minute));
  });

  test('nuit : ftour, séance, snack, coucher, shour, dernier verre ; eau répartie', () {
    final t = FastingTimes(DateTime(2027, 2, 20, 5, 40), DateTime(2027, 2, 20, 18, 40));
    final night = ramadanNight(today: t, nextFajr: DateTime(2027, 2, 21, 5, 39), sessionStart: 20 * 60 + 10);
    expect([for (final s in night) s.icon], ['ftour', 'seance', 'snack', 'coucher', 'shour', 'imsak']);
    expect(night.first.time, '18:40');
    expect(night.last.time, '05:29');
    expect(night[4].time, '04:49');
    final water = ramadanWater(2500, today: t, nextFajr: DateTime(2027, 2, 21, 5, 39));
    expect(water.fold<int>(0, (n, w) => n + w.ml), 2500);
    expect(water.first.glasses(250), 3);
  });

  test('rappels : ftour 20 min avant, shour la veille du premier jour, rien sans jeûne', () {
    final p = Profile();
    final day = DateTime(2027, 2, 20);
    final ctx = DayContext(mode: DayMode.jeune, fasting: true);
    final r = remindersForDay(p, ctx, 2500, date: day).where((r) => r.kind == 'ramadan').toList();
    expect(r.map((x) => x.title), containsAll(['Ftour dans 20 min 🌙', 'Shour 🌙']));
    final eve = remindersForDay(p, DayContext(mode: DayMode.bureau), 2500, date: DateTime(2027, 2, 8), nextDayFasting: true);
    expect(eve.where((r) => r.kind == 'ramadan').map((x) => x.title), ['Shour 🌙']);
    expect(remindersForDay(p, DayContext(mode: DayMode.bureau), 2500, date: day).where((r) => r.kind == 'ramadan'), isEmpty);
    final last = remindersForDay(p, ctx, 2500, date: DateTime(2027, 3, 9), nextDayFasting: false);
    expect(last.where((r) => r.kind == 'ramadan').map((x) => x.title), ['Ftour dans 20 min 🌙']);
    // Le shour tombe le lendemain matin, avant le réveil.
    final timed = timedReminders([(day, r)], now: DateTime(2027, 2, 20, 12), wakeTime: p.wakeTime);
    final shour = timed.firstWhere((x) => x.reminder.title == 'Shour 🌙');
    expect(shour.at.day, 21);
  });

  test('conseils selon la santé', () {
    final p = Profile();
    expect(ramadanTips(p).any((t) => t.startsWith('Diabète')), isFalse);
    p.conditions = [Condition.diabete];
    expect(ramadanTips(p).any((t) => t.startsWith('Diabète')), isTrue);
  });

  testWidgets('carte Ramadan : nuit, eau, choix de la séance, jour sans jeûne', (tester) async {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..ramadanActive = true).toJson();
    await startAs(tester, fake, 'client1');
    final card = find.byKey(const Key('ramadan-card'));
    await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Ma nuit'), findsOneWidget);
    expect(find.text('Eau entre le ftour et le shour'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Avant le ftour'), 200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avant le ftour'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(fake.profiles['client1']!['ramadanTraining'], 'avant');

    final notFasting = find.byKey(const Key('ramadan-not-fasting'));
    await tester.scrollUntilVisible(notFasting, 200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(notFasting);
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    final today = isoDate(DateTime.now());
    expect(fake.records['client1/daylog']![today]!['data']['context']['fasting'], false);
    expect(card, findsNothing);
  });
}
