import 'package:coach212/core/daily.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Profile homme({int days = 3}) =>
    Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 85, activity: ActivityLevel.modere, goal: Goal.priseMuscle)
      ..trainingDaysPerWeek = days;

int m(DateTime t) => t.hour * 60 + t.minute;
TimeRange r(String a, String b) => TimeRange(parseMinutes(a), parseMinutes(b));

void main() {
  group('Fuseau horaire et prières', () {
    test('Casablanca : heures du Maroc (GMT depuis septembre 2026), méthode des Habous', () {
      final d = DateTime(2026, 12, 1);
      expect(cityOffsetLabel('Casablanca', d), 'GMT');
      final t = prayerTimes(d, 'Casablanca');
      // Calendrier des Habous pour Casablanca début décembre (à l'heure GMT) : 05:40, 12:23, 15:00, 17:24, 18:46.
      expect(m(t[Prayer.fajr]), closeTo(5 * 60 + 40, 8));
      expect(m(t[Prayer.dhuhr]), closeTo(12 * 60 + 23, 6));
      expect(m(t[Prayer.asr]), closeTo(15 * 60, 8));
      expect(m(t[Prayer.maghrib]), closeTo(17 * 60 + 24, 6));
      expect(m(t[Prayer.isha]), closeTo(18 * 60 + 46, 8));
    });

    test('une ville à l\'étranger suit son propre fuseau (heure d\'été comprise)', () {
      expect(cityOffsetLabel('Paris', DateTime(2026, 12, 1)), 'GMT+1');
      expect(cityOffsetLabel('Paris', DateTime(2026, 7, 1)), 'GMT+2');
      expect(cityOffsetLabel('Montréal', DateTime(2026, 12, 1)), 'GMT-5');
      // Le maghrib de Paris tombe vers 17 h en décembre, celui de Dubaï vers 17 h 30 heure de Dubaï.
      expect(m(prayerTimes(DateTime(2026, 12, 1), 'Paris')[Prayer.maghrib]), closeTo(17 * 60, 15));
      expect(m(prayerTimes(DateTime(2026, 12, 1), 'Dubaï')[Prayer.maghrib]), closeTo(17 * 60 + 35, 15));
      // Été à Paris : le soleil ne descend pas à 19° sous l'horizon, fajr et icha restent calculés.
      final june = prayerTimes(DateTime(2026, 6, 21), 'Paris');
      expect(m(june[Prayer.fajr]), lessThan(m(june.sunrise)));
      // Une heure murale de Paris devient le bon instant UTC.
      expect(cityInstant(DateTime(2026, 12, 1), 18 * 60, 'Paris').toUtc().hour, 17);
      expect(cityInstant(DateTime(2026, 12, 1), 25 * 60, 'Casablanca').toUtc(), DateTime.utc(2026, 12, 2, 1));
    });
  });

  group('Créneaux de séance', () {
    test('la séance est placée dans la plage libre, hors prière du maghrib', () {
      final d = DateTime(2026, 12, 1); // mardi, maghrib vers 17:27
      // Maghrib vers 17:27 et icha vers 18:45 : pas d'heure entière entre les deux, la séance passe après l'icha.
      final res = placeSession(free: [r('17:00', '21:00')], duration: 60, busy: prayerBusy(d, 'Casablanca'), preferred: parseMinutes('17:30'));
      expect(res.slot, isNotNull);
      final isha = m(prayerTimes(d, 'Casablanca')[Prayer.isha]);
      expect(res.slot!.start, greaterThanOrEqualTo(isha + 25));
      expect(res.slot!.end, lessThanOrEqualTo(parseMinutes('21:00')));
      expect(res.blockedBy.map((b) => b.label).join(), allOf(contains('Maghrib'), contains('Icha')));
      // 45 min tiennent entre maghrib et icha.
      final short = placeSession(free: [r('17:00', '21:00')], duration: 45, busy: prayerBusy(d, 'Casablanca'), preferred: parseMinutes('17:30')).slot!;
      expect(short.start, greaterThanOrEqualTo(m(prayerTimes(d, 'Casablanca')[Prayer.maghrib]) + 25));
      expect(short.end, lessThanOrEqualTo(isha - 5));
      // Sans les prières : la séance commence à l'heure préférée.
      expect(placeSession(free: [r('17:00', '20:00')], duration: 60, preferred: parseMinutes('17:30')).slot, r('17:30', '18:30'));
    });

    test('vendredi : la prière du vendredi bloque le début d\'après-midi', () {
      final friday = DateTime(2026, 12, 4);
      final res = placeSession(free: [r('12:00', '14:00')], duration: 75, busy: prayerBusy(friday, 'Casablanca'), preferred: parseMinutes('12:00'));
      expect(res.slot, isNull);
      expect(res.reason, contains('entre les prières'));
      expect(placeSession(free: [r('12:00', '12:30')], duration: 60, preferred: 720).reason, contains('trop courtes'));
      expect(placeSession(free: const [], duration: 60, preferred: 720).reason, contains('Aucune plage'));
    });

    test('les jours choisis remplacent la répartition automatique, l\'heure et les rappels suivent le créneau', () {
      final p = homme(days: 2)
        ..weekPlan = WeekPlan(
          free: {2: [r('19:00', '22:00')], 6: [r('09:00', '12:00')]},
          trainingDays: {2, 6},
          sessionMinutes: 60,
        );
      final tuesday = DateTime(2026, 12, 1), monday = DateTime(2026, 11, 30), saturday = DateTime(2026, 12, 5);
      expect(defaultDayContext(p, monday).training, isFalse);
      final ctx = defaultDayContext(p, tuesday);
      expect(ctx.training, isTrue);
      expect(defaultDayContext(p, saturday).training, isTrue);
      // Icha vers 18:45 : la séance de 18:30 préférée glisse dans la plage libre à 19:15.
      final slot = plannedSession(p, tuesday)!.slot!;
      expect(slot.start, greaterThanOrEqualTo(19 * 60));
      expect(suggestedTrainingTime(p, ctx, date: tuesday), formatMinutes(slot.start));
      final rem = remindersForDay(p, ctx, 3000, date: tuesday).where((x) => x.kind == 'seance').toList();
      expect(rem.first.time, formatMinutes(slot.start - 60));
      expect(rem.first.body, contains(formatMinutes(slot.end)));
      expect(rem.last.time, formatMinutes(slot.end + 60));
      expect(weekPlanSummary(p, from: monday), startsWith('Mar ${formatMinutes(slot.start)}, Sam'));
    });

    test('les rappels sont à l\'heure de la ville du profil', () {
      final p = homme()..city = 'Paris';
      final d = DateTime(2026, 12, 1);
      final list = timedReminders([(d, [Reminder('18:00', 'x', 'y', 'seance')])], now: DateTime(2026, 11, 30), wakeTime: '07:00', city: p.city);
      expect(list.single.at.toUtc(), DateTime.utc(2026, 12, 1, 17));
    });

    test('jours proposés bien répartis, en gardant ceux du client', () {
      expect(suggestTrainingDays({1, 2, 3, 4, 5, 6, 7}, 3), {1, 3, 5});
      expect(suggestTrainingDays({2, 4, 6, 7}, 2).length, 2);
      final spread = suggestTrainingDays({1, 2, 3, 6}, 2);
      expect(spread.contains(1) && (spread.contains(3) || spread.contains(6)) || spread.contains(2) && spread.contains(6), isTrue);
      expect(suggestTrainingDays({1, 2, 3, 4, 5}, 3, keep: {2}), contains(2));
      expect(suggestTrainingDays({1, 2}, 4), {1, 2});
    });

    test('le planning est enregistré dans le profil', () {
      final plan = WeekPlan(free: {1: [r('18:00', '19:00'), r('18:30', '20:00')]}, trainingDays: {1}, sessionMinutes: 75, avoidPrayers: false);
      final back = Profile.fromJson(homme().copyWithPlan(plan).toJson()).weekPlan!;
      expect(back.freeOn(1), [r('18:00', '20:00')]);
      expect(back.trainingDays, {1});
      expect(back.sessionMinutes, 75);
      expect(back.avoidPrayers, isFalse);
      expect(Profile.fromJson(homme().toJson()).weekPlan, isNull);
    });
  });

  testWidgets('client : règle son planning dans Mon compte, le nombre de séances suit', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = (homme(days: 3)
          ..weekPlan = WeekPlan(free: {for (var d = 1; d <= 7; d++) d: [r('17:00', '21:00')]}, trainingDays: {1, 3, 5}))
        .toJson();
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

    await tap(find.byTooltip('Mon compte'));
    await tap(find.byKey(const ValueKey('settings_week_plan')));
    expect(find.text('Mon planning de la semaine'), findsOneWidget);
    expect(find.textContaining('Maghrib'), findsWidgets);
    Future<void> show(Finder f, double delta) async {
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
      await tester.scrollUntilVisible(f, delta, scrollable: list);
      await tester.pumpAndSettle();
    }

    await show(find.text('3 séances par semaine'), 300);
    await tap(find.byKey(const ValueKey('week_train_6')));
    expect(find.byKey(const ValueKey('week_slot_6')), findsOneWidget);
    await show(find.text('4 séances par semaine'), -300);
    await tap(find.byKey(const ValueKey('week_save')));
    final saved = Profile.fromJson(fake.profiles['client1']!);
    expect(saved.trainingDaysPerWeek, 4);
    expect(saved.weekPlan!.trainingDays, {1, 3, 5, 6});
  });
}

extension on Profile {
  Profile copyWithPlan(WeekPlan p) => this..weekPlan = p;
}
