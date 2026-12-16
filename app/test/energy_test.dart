import 'package:coach212/core/energy.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:flutter_test/flutter_test.dart';

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 80, activity: ActivityLevel.modere, goal: Goal.perteGras);

Map<String, dynamic> seance({int minutes = 60, int cardioSec = 0}) => {
      'date': '2026-12-05',
      'data': {
        'durationMin': minutes,
        'sets': [
          {'exerciseId': 'squat_barre', 'weight': 60, 'reps': 8},
          if (cardioSec > 0) {'exerciseId': 'velo', 'weight': 0, 'reps': 0, 'seconds': cardioSec},
        ],
      },
    };

void main() {
  test('séance : musculation à 5 MET, cardio compté plus fort, chrono oublié plafonné', () {
    expect(sessionKcal(seance()['data'] as Map, 80), closeTo(4 * 80, 0.1)); // 1 h, 80 kg
    expect(sessionKcal(seance(cardioSec: 1200)['data'] as Map, 80), greaterThan(4 * 80));
    expect(sessionKcal(seance(minutes: 600)['data'] as Map, 80), closeTo(4 * 80 * 2.5, 0.1));
    expect(sessionKcal({'durationMin': 0, 'sets': []}, 80), 0);
  });

  test('pas : ~300 kcal pour 10 000 pas à 70 kg', () {
    expect(stepsKcal(10000, 70), closeTo(294, 1));
    expect(stepsKcal(0, 70), 0);
  });

  test('sans montre : métabolisme + pas + séance', () {
    final p = homme();
    expect(dayBurn(p, {}, []), isNull);
    final b = dayBurn(p, {'steps': 10000}, [seance()])!;
    expect(b.stepsKcal, closeTo(stepsKcal(10000, 80), 0.1));
    expect(b.sessionKcal, closeTo(320, 0.1));
    expect(b.total, closeTo(bmr(p) * 1.1 + b.stepsKcal + 320, 0.1));
  });

  test('séance sans pas connus : jamais moins que la dépense habituelle', () {
    final p = homme();
    expect(dayBurn(p, {}, [seance(minutes: 10)])!.total, closeTo(tdee(p), 0.1));
  });

  test('Health Connect : séance ajoutée, pas pas recomptés, rien en double si la montre a la séance', () {
    final p = homme();
    final b = dayBurn(p, {'totalKcal': 2500, 'steps': 9000}, [seance()])!;
    expect(b.total, closeTo(2820, 0.1));
    expect(b.stepsKcal, 0);
    final w = dayBurn(p, {'totalKcal': 2500, 'watchWorkouts': [{'type': 'STRENGTH', 'minutes': 60}]}, [seance()])!;
    expect(w.total, 2500);
    expect(w.sessionKcal, 0);
    final a = dayBurn(p, {'activeKcal': 400}, [])!;
    expect(a.total, closeTo(bmr(p) * 1.1 + 400, 0.1));
  });

  group('historique des calories brûlées', () {
    final today = DateTime(2026, 12, 16);

    test('un point par jour : marche estimée depuis les pas + séance', () {
      final h = burnHistory(
        weightKg: 80,
        logs: {'2026-12-16': {'steps': 10000}, '2026-12-14': {'steps': 5000}},
        sessions: [{'date': '2026-12-16', 'data': seance()['data']}],
        today: today,
        period: BurnPeriod.week,
      );
      expect(h, hasLength(7));
      expect(h.first.date, DateTime(2026, 12, 10));
      expect(h.last.walkKcal, closeTo(stepsKcal(10000, 80), 0.1));
      expect(h.last.trainingKcal, closeTo(320, 0.1));
      expect(h[4].total, closeTo(stepsKcal(5000, 80), 0.1));
      expect(h[5].total, 0);
    });

    test('séance de la montre : pas comptée deux fois avec celle de l\'app', () {
      final watchOnly = burnOfDay(today, 80, {'watchWorkouts': [{'type': 'run', 'minutes': 30, 'kcal': 400}]}, const []);
      expect(watchOnly.trainingKcal, 400);
      final both = burnOfDay(today, 80, {'watchWorkouts': [{'type': 'strength', 'minutes': 60, 'kcal': 250}]}, [seance()]);
      expect(both.trainingKcal, closeTo(320, 0.1));
    });

    test('15 et 30 jours par jour, 3 mois par semaine, 1 an par mois', () {
      List<BurnDay> h(BurnPeriod p) => burnHistory(weightKg: 80, logs: {'2026-12-16': {'steps': 7000}}, sessions: const [], today: today, period: p);
      expect(h(BurnPeriod.twoWeeks), hasLength(15));
      expect(h(BurnPeriod.month), hasLength(30));
      final q = h(BurnPeriod.quarter);
      expect(q, hasLength(13));
      expect(q.every((g) => g.days == 7), isTrue);
      expect(q.last.total, closeTo(stepsKcal(7000, 80), 0.1));
      final y = h(BurnPeriod.year);
      expect(y.first.date.month, 12); // 17 décembre 2025
      expect(y.last.date, DateTime(2026, 12, 1));
      expect(y.last.days, 16);
      expect(y, hasLength(13));
      expect(y.fold(0.0, (a, g) => a + g.total), closeTo(stepsKcal(7000, 80), 0.1));
    });
  });
}
