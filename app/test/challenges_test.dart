import 'package:coach212/core/challenges.dart';
import 'package:coach212/core/daily.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final steps = Challenge(id: 'd1', title: '7 jours à 10 000 pas', type: ChallengeType.steps, start: '2026-11-24', days: 7, target: 10000, goal: 5);
  ChallengeDay Function(String) days(Map<String, ChallengeDay> m) => (d) => m[d] ?? const ChallengeDay();

  test('progression d\'un défi de pas', () {
    final p = challengeProgress(steps, days({
      '2026-11-24': const ChallengeDay(steps: 12000),
      '2026-11-25': const ChallengeDay(steps: 8000),
      '2026-11-26': const ChallengeDay(steps: 10000),
    }), DateTime(2026, 11, 26, 15));
    expect(p.done, 2);
    expect(p.elapsed, 3);
    expect(p.dayResults, [true, false, true]);
    expect(p.status, ChallengeStatus.active);
    expect(p.todayDone, isTrue);
    expect(p.ratio, closeTo(0.4, 1e-9));
    expect(steps.rule, '10 000 pas par jour, 5 jours sur 7');
    expect(steps.end, '2026-11-30');
  });

  test('défi réussi, raté, à venir', () {
    final all = {for (var i = 24; i <= 30; i++) '2026-11-$i': const ChallengeDay(steps: 11000)};
    expect(challengeProgress(steps, days(all), DateTime(2026, 11, 28)).status, ChallengeStatus.won);
    expect(challengeProgress(steps, days({}), DateTime(2026, 12, 2)).status, ChallengeStatus.lost);
    expect(challengeProgress(steps, days({}), DateTime(2026, 11, 20)).status, ChallengeStatus.upcoming);
  });

  test('séances et défi libre', () {
    final w = Challenge(id: 'w', title: 'Séances', type: ChallengeType.workouts, start: '2026-11-24', days: 7, goal: 3);
    final m = {'2026-11-24': const ChallengeDay(workoutDone: true), '2026-11-26': const ChallengeDay(workoutDone: true)};
    expect(challengeProgress(w, days(m), DateTime(2026, 11, 27)).done, 2);
    final c = Challenge(id: 'c', title: 'Zéro soda', type: ChallengeType.custom, start: '2026-11-27', days: 3);
    expect(c.goal, 3);
    expect(challengeProgress(c, days({'2026-11-27': const ChallengeDay(checked: true)}), DateTime(2026, 11, 27)).todayDone, isTrue);
  });

  test('aller-retour JSON et défis visibles', () {
    final back = Challenge.fromJson(steps.toJson())!;
    expect(back.toJson(), steps.toJson());
    expect(Challenge.fromJson({'type': 'inconnu', 'start': '2026-11-24', 'days': 7}), isNull);
    expect(Challenge.listFromPlan({'items': [steps.toJson(), 'x']}), hasLength(1));
    final old = Challenge(id: 'o', title: 'Vieux', type: ChallengeType.water, start: '2026-10-01', days: 7, target: 2000);
    final now = DateTime(2026, 11, 26);
    final shown = visibleChallenges([challengeProgress(old, days({}), now), challengeProgress(steps, days({}), now)], now);
    expect(shown.map((p) => p.challenge.id), ['d1']);
  });

  test('badges des défis', () {
    List<String> ids(int won) => earnedBadges(streakDays: 0, totalSessions: 0, kgChange: 0, checkins: 0, challengesWon: won).map((b) => b.id).toList();
    expect(ids(0), isEmpty);
    expect(ids(1), ['defi1']);
    expect(ids(5), ['defi1', 'defi5']);
  });
}
