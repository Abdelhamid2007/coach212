import 'package:coach212/core/daily.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/weekly_review.dart';
import 'package:coach212/main.dart';
import 'package:coach212/services/api.dart';
import 'package:coach212/services/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

final end = DateTime(2026, 11, 29);

List<ReviewDay> week({int logged = 7, int done = 3, int planned = 3, int steps = 9000, bool proteinOk = true}) => [
      for (var i = 0; i < 7; i++)
        ReviewDay(
          date: end.subtract(Duration(days: 6 - i)),
          foodLogged: i < logged,
          kcal: i < logged ? 2000 : 0,
          kcalTarget: 2000,
          protein: i < logged ? (proteinOk ? 160 : 90) : 0,
          proteinTarget: 160,
          sessionPlanned: i < planned,
          sessionDone: i < done,
          steps: steps,
          stepsTarget: 8000,
          waterMl: 2500,
          waterTarget: 2500,
        ),
    ];

List<WeightPoint> weights(double prev, double now) => [
      WeightPoint(DateTime(2026, 11, 10), prev + 2),
      for (var i = 0; i < 3; i++) WeightPoint(DateTime(2026, 11, 17 + i * 2), prev),
      for (var i = 0; i < 3; i++) WeightPoint(DateTime(2026, 11, 24 + i * 2), now),
    ];

void main() {
  group('Résumé du bilan hebdomadaire', () {
    test('perte de gras dans le rythme : verdict positif et brouillon encourageant', () {
      final r = buildWeeklyReview(
        end: end,
        goal: Goal.perteGras,
        weights: weights(85, 84.4),
        measurements: [
          {'date': '2026-11-10', 'data': {'waist': 92.0}},
          {'date': '2026-11-20', 'data': {'waist': 91.0}},
          {'date': '2026-11-28', 'data': {'waist': 90.2}},
        ],
        days: week(),
        checkin: {'energy': 4, 'sleep': 4, 'hunger': 3, 'stress': 2, 'adherence': 4, 'notes': 'Bonne semaine'},
        firstName: 'Yassine El Amrani',
      );
      expect(r.trend, ReviewTrend.good);
      expect(r.weekDelta, closeTo(-0.6, 0.001));
      expect(r.totalDelta, closeTo(-2.6, 0.001));
      expect(r.weighIns, 3);
      expect(r.sessionsDone, 3);
      expect(r.score, 100);
      final waist = r.measures.single;
      expect(waist.weekDelta, closeTo(-0.8, 0.001));
      expect(waist.totalDelta, closeTo(-1.8, 0.001));
      expect(r.draft, startsWith('Salut Yassine ! Merci pour ton bilan de la semaine. J\'ai bien lu ton message.'));
      expect(r.draft, contains('Toutes les séances faites (3/3)'));
      expect(r.draft, contains('Nutrition : journal rempli 7 jours sur 7, calories dans la cible 7 jours, protéines atteintes 7 jours'));
      expect(r.positives.first, contains('(-2,6 kg depuis le début)'));
      expect(r.draft, contains('on garde exactement le même plan'));
      expect(r.toWork, isEmpty);
    });

    test('stagnation avec peu de suivi : points à travailler et pas de changement de plan', () {
      final r = buildWeeklyReview(
        end: end,
        goal: Goal.perteGras,
        weights: weights(85, 85.05),
        measurements: const [],
        days: week(logged: 2, done: 1, steps: 4000, proteinOk: false),
        checkin: {'energy': 2, 'sleep': 2, 'hunger': 4, 'stress': 4, 'adherence': 2},
      );
      expect(r.trend, ReviewTrend.stalled);
      expect(r.toWork.any((t) => t.contains('Journal rempli seulement 2 jours')), isTrue);
      expect(r.toWork.any((t) => t.contains('Séances : 1 sur 3')), isTrue);
      expect(r.toWork.any((t) => t.contains('Sommeil')), isTrue);
      expect(r.draft, startsWith('Salut ! Merci'));
      expect(r.draft, contains('Avant de changer le plan'));
      // Le brouillon garde les 3 points les plus importants.
      expect(r.draft.split('🎯').last.split('\n').where((l) => l.startsWith('•')).length, 3);
    });

    test('prise de muscle : une baisse de poids est dans le mauvais sens', () {
      final r = buildWeeklyReview(end: end, goal: Goal.priseMuscle, weights: weights(70, 69.5), measurements: const [], days: week(), checkin: const {});
      expect(r.trend, ReviewTrend.wrongWay);
    });

    test('sans pesée cette semaine : verdict inconnu et rappel de pesée', () {
      final r = buildWeeklyReview(end: end, goal: Goal.maintien, weights: [WeightPoint(DateTime(2026, 11, 1), 70)], measurements: const [], days: week(), checkin: const {});
      expect(r.trend, ReviewTrend.unknown);
      expect(r.weekAvg, isNull);
      expect(r.toWork.first, contains('Aucune pesée cette semaine'));
    });
  });

  testWidgets('coach : résumé automatique du bilan et réponse envoyée', (tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakeBackend()..addUser('coach1', 'coach');
    fake.addUser('client1', 'client', coachId: 'coach1');
    fake.profiles['client1'] = Profile().toJson();
    final today = DateTime.now();
    String day(int ago) => isoDate(today.subtract(Duration(days: ago)));
    fake.records['client1/measurement'] = {
      for (final (ago, kg) in [(12, 81.0), (10, 80.8), (8, 80.6), (5, 80.2), (3, 80.0), (1, 79.8)]) day(ago): {'date': day(ago), 'data': {'weight': kg}},
    };
    fake.records['client1/checkin'] = {
      day(0): {'date': day(0), 'data': {'energy': 4, 'sleep': 3, 'hunger': 3, 'stress': 2, 'adherence': 4, 'weight': 79.8, 'notes': 'Semaine correcte'}},
    };
    SharedPreferences.setMockInitialValues({'coach212_token': 'jeton'});
    fake.currentUser = 'coach1';
    final session = AppSession(Api(client: fake.client, baseUrl: 'http://api'))..watchEnabled = false;
    await tester.runAsync(session.start);
    await tester.pumpWidget(Coach212App(session: session));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Client Test'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progrès'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Résumé automatique'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.text('Résumé automatique'), findsOneWidget);
    expect(find.textContaining('Dans la bonne direction'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Répondre (brouillon prêt)'), 300, scrollable: find.byType(Scrollable).last);
    // Construit ne veut pas dire à l'écran (liste paresseuse) : on l'amène bien à l'écran avant de taper.
    await tester.ensureVisible(find.text('Répondre (brouillon prêt)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Répondre (brouillon prêt)'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('review-reply')));
    expect(field.controller!.text, startsWith('Salut Client ! Merci pour ton bilan'));
    await tester.enterText(find.byKey(const Key('review-reply')), 'Bravo, continue !');
    await tester.tap(find.text('Envoyer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(fake.records['client1/checkin']![day(0)]!['data']['coachComment'], 'Bravo, continue !');
    expect(fake.messages.last['body'], 'Bravo, continue !');
    expect(fake.messages.last['to'], 'client1');
  });
}
