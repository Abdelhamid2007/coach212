import 'package:coach212/core/models.dart';
import 'package:coach212/core/share_progress.dart';
import 'package:coach212/core/week_bravo.dart';
import 'package:coach212/core/weekly_review.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_flow_test.dart' show startAs, tapText;
import 'fake_backend.dart';

void main() {
  test('message de partage avec les progrès et le lien de parrainage', () {
    final s = progressSummary(
      measurements: [
        {'date': '2026-10-01', 'data': {'weight': 88.0, 'waist': 98.0}},
        {'date': '2026-11-26', 'data': {'weight': 83.8, 'waist': 93.5}},
      ],
      sessions: [for (var i = 0; i < 18; i++) {'date': '2026-11-01', 'data': {}}],
      now: DateTime(2026, 12, 1),
    );
    expect(s.weeks, 8);
    final msg = shareMessage(s, code: 'AMI777');
    expect(msg, contains('-4,2 kg'));
    expect(msg, contains('-4,5 cm de tour de taille'));
    expect(msg, contains('18 séances'));
    expect(msg, contains('en 8 semaines'));
    expect(msg, contains('https://coach212.pages.dev/?ref=AMI777'));
    // Sans progrès ni code : un message simple.
    final first = shareMessage(progressSummary(measurements: const [], sessions: const [], now: DateTime(2026, 12, 1)));
    expect(first, contains('Je me suis lancé(e)'));
    expect(first, contains(siteUrl));
  });

  test('message de partage : jours offerts selon le parrainage', () {
    final s = progressSummary(measurements: const [], sessions: const [], now: DateTime(2026, 12, 1));
    expect(shareMessage(s, code: 'AMI777'), contains('(7 jours offerts)'));
    expect(shareMessage(s, code: 'AMI777', days: 1), contains('(1 jour offert)'));
  });

  test('semaine réussie : dernière semaine complète et une fois par semaine', () {
    // Jeudi 3 décembre 2026 : la dernière semaine complète va du lundi 23 au dimanche 29 novembre.
    final w = lastFullWeek(DateTime(2026, 12, 3, 18));
    expect(isoDate(w.start), '2026-11-23');
    expect(isoDate(w.end), '2026-11-29');
    // Le lundi, c'est la semaine qui vient de finir.
    expect(isoDate(lastFullWeek(DateTime(2026, 11, 30, 8)).start), '2026-11-23');
    expect(weekBravoDue(null, DateTime(2026, 12, 3)), isTrue);
    expect(weekBravoDue('2026-11-23', DateTime(2026, 12, 6)), isFalse);
    expect(weekBravoDue('2026-11-23', DateTime(2026, 12, 7)), isTrue);
  });

  test('semaine réussie : seulement avec une bonne régularité', () {
    WeeklyReview review({required bool food, required bool session, int water = 2500}) => buildWeeklyReview(
          end: DateTime(2026, 11, 29),
          goal: Goal.perteGras,
          weights: const [],
          measurements: const [],
          days: [
            for (var i = 0; i < 7; i++)
              ReviewDay(
                date: DateTime(2026, 11, 23 + i),
                foodLogged: food,
                sessionPlanned: i.isEven,
                sessionDone: session && i.isEven,
                waterMl: water,
                waterTarget: 2500,
              ),
          ],
          checkin: const {},
        );
    expect(weekWorthBravo(review(food: true, session: true)), isTrue);
    expect(weekWorthBravo(review(food: false, session: false, water: 0)), isFalse);
    expect(weekWorthBravo(review(food: true, session: false, water: 0)), isFalse);
  });

  FakeBackend goodWeekFake() {
    final fake = FakeBackend()..addUser('client1', 'client');
    fake.profiles['client1'] = (Profile()..sex = Sex.homme..weightKg = 85..heightCm = 178..age = 32).toJson();
    final week = lastFullWeek(DateTime.now());
    fake.records['client1/daylog'] = {};
    fake.records['client1/food'] = {};
    for (var i = 0; i < 7; i++) {
      final d = isoDate(DateTime(week.start.year, week.start.month, week.start.day + i));
      fake.records['client1/daylog']![d] = {'date': d, 'data': {'workoutDone': true, 'waterMl': 5000, 'steps': 15000}};
      fake.records['client1/food']!['${d}_1'] = {'date': d, 'data': {'name': 'Poulet', 'grams': 200, 'kcal': 330, 'protein': 62, 'carbs': 0, 'fat': 7, 'sodiumMg': 140}};
    }
    return fake;
  }

  testWidgets('semaine réussie : Bravo puis pop-up « Invite tes amis » avec le code promo', (tester) async {
    final session = await startAs(tester, goodWeekFake(), 'client1');
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week-bravo')), findsOneWidget);
    expect(find.text('Bravo, tu as fait du bon boulot !'), findsOneWidget);
    expect(find.textContaining('Toutes les séances faites'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('invite-dialog')), findsOneWidget);
    expect(find.text('AMI777'), findsOneWidget);
    expect(find.textContaining('7 jours de Coach IA offerts'), findsOneWidget);
    expect(find.textContaining('2 ami(s) inscrit(s) · 14 jours'), findsOneWidget);
    final msg = tester.widget<Text>(find.byKey(const Key('share-message'))).data!;
    expect(msg, contains('?ref=AMI777'));
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('invite-dialog')), findsNothing);
    // Gardé sur le téléphone : pas de second Bravo cette semaine.
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getString(weekBravoPrefKey), weekBravoKey(DateTime.now()));
    expect(session.client, isNotNull);
    // L'invitation n'est plus dans l'onglet Progrès.
    await tapText(tester, 'Progrès');
    expect(find.byKey(const Key('share-card')), findsNothing);
  });

  testWidgets('semaine réussie déjà félicitée : pas de pop-up', (tester) async {
    await startAs(tester, goodWeekFake(), 'client1', prefs: {weekBravoPrefKey: weekBravoKey(DateTime.now())});
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week-bravo')), findsNothing);
  });
}
