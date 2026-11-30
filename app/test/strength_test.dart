import 'package:flutter_test/flutter_test.dart';
import 'package:coach212/core/strength.dart';
import 'package:coach212/core/training.dart';

Map<String, dynamic> session(String date, List<(String, double, int)> sets) => {
      'id': date,
      'date': date,
      'data': {
        'workout': 'A',
        'sets': [for (final s in sets) {'exerciseId': s.$1, 'weight': s.$2, 'reps': s.$3}],
      },
    };

void main() {
  final sessions = [
    session('2026-11-10', [('squat_barre', 60, 10), ('squat_barre', 60, 9), ('pompes', 0, 12)]),
    session('2026-11-03', [('squat_barre', 55, 10), ('squat_barre', 55, 10)]),
    session('2026-11-17', [('squat_barre', 62.5, 8), ('pompes', 0, 15), ('pompes', 0, 0)]),
  ];

  test('historique trié et par exercice', () {
    final h = exerciseHistory(sessions, 'squat_barre');
    expect(h.map((p) => p.date.day), [3, 10, 17]);
    expect(h.last.summary, '62,5 kg × 8');
    expect(h[1].best1Rm, closeTo(60 * (1 + 10 / 30), 0.01));
    final pompes = exerciseHistory(sessions, 'pompes');
    expect(pompes.last.sets.length, 1); // la série à 0 rep est ignorée
    expect(pompes.last.weighted, isFalse);
    expect(trackedExercises(sessions), ['squat_barre', 'pompes']);
  });

  test('records détectés', () {
    final rec = ExerciseRecords.of(exerciseHistory(sessions, 'squat_barre'));
    expect(rec.topWeight, 62.5);
    expect(rec.beatenBy(const SetLog(65, 3)), contains('charge la plus lourde'));
    expect(rec.beatenBy(const SetLog(60, 12)), contains('1RM'));
    expect(rec.beatenBy(const SetLog(50, 5)), isNull);
    expect(const ExerciseRecords().beatenBy(const SetLog(100, 5)), isNull); // première fois : pas de record
    final pompes = ExerciseRecords.of(exerciseHistory(sessions, 'pompes'));
    expect(pompes.beatenBy(const SetLog(0, 16)), '16 répétitions');
    expect(pompes.beatenBy(const SetLog(0, 15)), isNull);
    expect(rec.including(const SetLog(70, 1)).topWeight, 70);
  });

  test('fourchette de répétitions', () {
    expect(repRange('8-12'), (min: 8, max: 12));
    expect(repRange('10'), (min: 10, max: 10));
    expect(repRange('30-45 s'), isNull);
    expect(repRange('20 min'), isNull);
  });

  test('double progression', () {
    final pe = ProgramExercise('squat_barre', 2, '8-10', 120);
    final up = suggestNext(pe, ExercisePerf(DateTime(2026), const [SetLog(60, 10), SetLog(60, 10)]))!;
    expect(up.weight, 62.5);
    expect(up.reps, 8);
    final same = suggestNext(pe, ExercisePerf(DateTime(2026), const [SetLog(60, 10), SetLog(60, 8)]))!;
    expect(same.weight, 60);
    expect(same.reps, 9);
    final down = suggestNext(pe, ExercisePerf(DateTime(2026), const [SetLog(60, 4), SetLog(60, 4)]))!;
    expect(down.weight, 54);
    final iso = suggestNext(ProgramExercise('curl_halteres', 1, '10-12', 60), ExercisePerf(DateTime(2026), const [SetLog(12, 12)]))!;
    expect(iso.weight, 13);
    final bw = suggestNext(ProgramExercise('pompes', 3, '10-15', 60), ExercisePerf(DateTime(2026), const [SetLog(0, 12), SetLog(0, 11)]))!;
    expect(bw.label, '13 reps');
    expect(suggestNext(ProgramExercise('gainage', 3, '30-45 s', 60), ExercisePerf(DateTime(2026), const [SetLog(0, 40)])), isNull);
    expect(suggestNext(pe, null), isNull);
  });
}
