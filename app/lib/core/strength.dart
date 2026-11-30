// Suivi de charge : séries enregistrées, dernière performance, records et progression proposée.
import 'package:coach212/l10n/l10n.dart';
import 'ai_coach.dart';
import 'training.dart';

/// Une série validée : charge (kg, 0 = poids du corps) et répétitions.
class SetLog {
  const SetLog(this.weight, this.reps);
  final double weight;
  final int reps;

  double get oneRm => estimated1RM(weight, reps);
  double get volume => weight * reps;

  factory SetLog.fromJson(Map j) => SetLog((j['weight'] as num?)?.toDouble() ?? 0, (j['reps'] as num?)?.toInt() ?? 0);
}

/// Performance d'un exercice lors d'une séance.
class ExercisePerf {
  ExercisePerf(this.date, this.sets);
  final DateTime date;
  final List<SetLog> sets;

  Iterable<SetLog> get _valid => sets.where((s) => s.reps > 0);
  bool get weighted => _valid.any((s) => s.weight > 0);
  /// Meilleur 1RM estimé (Epley) de la séance, 0 si aucune charge.
  double get best1Rm => _valid.where((s) => s.weight > 0).fold(0.0, (m, s) => s.oneRm > m ? s.oneRm : m);
  double get topWeight => _valid.fold(0.0, (m, s) => s.weight > m ? s.weight : m);
  int get maxReps => _valid.fold(0, (m, s) => s.reps > m ? s.reps : m);
  double get volume => _valid.fold(0.0, (m, s) => m + s.volume);

  /// Résumé lisible : « 60 kg × 10, 60 kg × 9 » ou « 12 reps, 10 reps ».
  String get summary => _valid.map(formatSet).join(', ');
}

String formatKg(double w) => w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toStringAsFixed(1).replaceAll('.', ',');
String formatSet(SetLog s) => s.weight > 0 ? tr('${formatKg(s.weight)} kg × ${s.reps}') : '${s.reps} reps';

/// Historique d'un exercice, du plus ancien au plus récent (une entrée par séance où il a été fait).
List<ExercisePerf> exerciseHistory(List<Map<String, dynamic>> sessions, String exerciseId) {
  final out = <ExercisePerf>[];
  for (final s in sessions) {
    final sets = [
      for (final set in ((s['data'] as Map?)?['sets'] as List? ?? const []))
        if (set is Map && set['exerciseId'] == exerciseId) SetLog.fromJson(set),
    ].where((x) => x.reps > 0).toList();
    if (sets.isEmpty) continue;
    out.add(ExercisePerf(DateTime.parse(s['date'] as String), sets));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// Exercices ayant au moins une série enregistrée, du plus travaillé au moins travaillé.
List<String> trackedExercises(List<Map<String, dynamic>> sessions) {
  final count = <String, int>{};
  for (final s in sessions) {
    for (final set in ((s['data'] as Map?)?['sets'] as List? ?? const [])) {
      if (set is! Map) continue;
      final id = set['exerciseId'];
      if (id is String && exerciseById.containsKey(id) && ((set['reps'] as num?) ?? 0) > 0) count[id] = (count[id] ?? 0) + 1;
    }
  }
  return count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
}

/// Records actuels d'un exercice.
class ExerciseRecords {
  const ExerciseRecords({this.best1Rm = 0, this.topWeight = 0, this.maxReps = 0});
  final double best1Rm;
  final double topWeight;
  /// Meilleur nombre de répétitions (utile pour les exercices au poids du corps).
  final int maxReps;

  factory ExerciseRecords.of(List<ExercisePerf> history) => ExerciseRecords(
        best1Rm: history.fold(0.0, (m, p) => p.best1Rm > m ? p.best1Rm : m),
        topWeight: history.fold(0.0, (m, p) => p.topWeight > m ? p.topWeight : m),
        maxReps: history.where((p) => !p.weighted).fold(0, (m, p) => p.maxReps > m ? p.maxReps : m),
      );

  bool get isEmpty => best1Rm == 0 && topWeight == 0 && maxReps == 0;

  /// Ce qu'une nouvelle série bat, ou null. Il faut un historique : la toute première série n'est pas un record.
  String? beatenBy(SetLog s) {
    if (s.reps <= 0 || isEmpty) return null;
    if (s.weight > 0) {
      if (s.weight > topWeight && topWeight > 0) return tr('charge la plus lourde (${formatKg(s.weight)} kg)');
      if (best1Rm > 0 && s.oneRm > best1Rm + 0.05) return tr('1RM estimé ~${s.oneRm.round()} kg');
      return null;
    }
    if (topWeight == 0 && maxReps > 0 && s.reps > maxReps) return tr('${s.reps} répétitions');
    return null;
  }

  ExerciseRecords including(SetLog s) => ExerciseRecords(
        best1Rm: s.weight > 0 && s.oneRm > best1Rm ? s.oneRm : best1Rm,
        topWeight: s.weight > topWeight ? s.weight : topWeight,
        maxReps: s.weight == 0 && s.reps > maxReps ? s.reps : maxReps,
      );
}

/// Fourchette de répétitions visée (« 8-12 » → 8..12, « 10 » → 10..10). Null pour une durée (« 30 s », « 20 min »).
({int min, int max})? repRange(String reps) {
  final s = reps.trim().toLowerCase();
  if (s.contains('s') || s.contains('min')) return null;
  final nums = RegExp(r'\d+').allMatches(s).map((m) => int.parse(m.group(0)!)).toList();
  if (nums.isEmpty) return null;
  final a = nums.first, b = nums.length > 1 ? nums[1] : nums.first;
  return a <= b ? (min: a, max: b) : (min: b, max: a);
}

/// Proposition pour la prochaine séance.
class Suggestion {
  const Suggestion(this.weight, this.reps, this.reason);
  final double weight;
  final int reps;
  final String reason;
  String get label => weight > 0 ? tr('${formatKg(weight)} kg × $reps') : '$reps reps';
}

/// Palier de charge : 2,5 kg sur les polyarticulaires, 1 kg sur les petits muscles (haltères).
double weightStep(Exercise e) => e.compound ? 2.5 : 1.0;

/// Double progression : on monte les répétitions dans la fourchette, puis la charge quand toutes les séries atteignent le haut.
Suggestion? suggestNext(ProgramExercise pe, ExercisePerf? last) {
  final range = repRange(pe.reps);
  if (range == null || last == null) return null;
  final sets = last.sets.where((s) => s.reps > 0).toList();
  if (sets.isEmpty) return null;
  final target = pe.sets > 0 ? pe.sets : sets.length;
  if (!last.weighted) {
    final best = last.maxReps;
    if (sets.length >= target && sets.every((s) => s.reps >= range.max)) {
      return Suggestion(0, best + 1, tr('Toutes les séries au maximum : ajoute une répétition ou un lest.'));
    }
    return Suggestion(0, (best + 1).clamp(range.min, range.max), tr('Ajoute une répétition par rapport à la dernière fois.'));
  }
  final working = sets.fold(0.0, (m, s) => s.weight > m ? s.weight : m);
  final atWorking = sets.where((s) => s.weight >= working).toList();
  final allTop = sets.length >= target && atWorking.length >= target && atWorking.every((s) => s.reps >= range.max);
  if (allTop) {
    final next = working + weightStep(pe.exercise);
    return Suggestion(next, range.min, tr('Haut de la fourchette atteint sur toutes les séries : on monte la charge.'));
  }
  final lowest = atWorking.map((s) => s.reps).reduce((a, b) => a < b ? a : b);
  if (lowest < range.min - 2) {
    final down = (working * 0.9 / 0.5).round() * 0.5;
    return Suggestion(down, range.min, tr('Trop loin de la fourchette la dernière fois : on allège un peu.'));
  }
  return Suggestion(working, (lowest + 1).clamp(range.min, range.max), tr('Même charge, une répétition de plus.'));
}

/// Proposition pour la prochaine séance : la charge fixée par le coach IA au dernier bilan si elle est
/// plus récente que la dernière séance de l'exercice, sinon la double progression.
Suggestion? suggestForSession(ProgramExercise pe, ExercisePerf? last, AiLoad? ai) {
  final at = ai?.setAt?.toLocal();
  if (ai != null && ai.reps > 0 && at != null && (last == null || !last.date.isAfter(DateTime(at.year, at.month, at.day)))) {
    return Suggestion(ai.weightKg, ai.reps, tr('Fixé par ton coach IA au dernier bilan${ai.note.isEmpty ? '' : ' : ${ai.note}'}.'));
  }
  return suggestNext(pe, last);
}
