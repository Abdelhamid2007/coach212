// Coach IA : état et historique des ajustements hebdomadaires du plan (calculés par l'API) :
// cibles nutrition, charges d'entraînement et évaluation du bilan (photos, % de masse grasse estimé).
import 'package:coach212/l10n/l10n.dart';
import 'models.dart';
import 'planner.dart';
import 'training.dart';

/// Charge prescrite par l'IA pour un exercice (prochaine séance).
class AiLoad {
  const AiLoad({required this.weightKg, required this.reps, required this.sets, this.note = '', this.setAt});
  final double weightKg;
  final int reps, sets;
  final String note;
  /// Date de la prescription : elle ne vaut que pour les séances suivantes.
  final DateTime? setAt;

  static AiLoad? fromJson(Object? j) {
    if (j is! Map) return null;
    return AiLoad(
      weightKg: (j['weightKg'] as num?)?.toDouble() ?? 0,
      reps: (j['reps'] as num?)?.round() ?? 0,
      sets: (j['sets'] as num?)?.round() ?? 0,
      note: j['note'] as String? ?? '',
      setAt: DateTime.tryParse('${j['setAt']}'),
    );
  }

  static Map<String, AiLoad> mapFromJson(Object? j) => {
        if (j is Map)
          for (final e in j.entries)
            if (e.key is String && AiLoad.fromJson(e.value) != null) e.key as String: AiLoad.fromJson(e.value)!,
      };

  String get label => tr('${weightKg > 0 ? '${_kg(weightKg)} kg × ' : ''}$reps reps × $sets séries');
}

String _kg(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');

/// Évaluation du bilan par l'IA.
class AiAssessment {
  const AiAssessment({this.bodyFatPct, this.bodyFatLow, this.bodyFatHigh, this.photoComparison = '', this.trainingSummary = '', this.photosAnalysed = 0});
  /// Estimation visuelle approximative (null sans photos ou sans consentement).
  final double? bodyFatPct, bodyFatLow, bodyFatHigh;
  final String photoComparison, trainingSummary;
  final int photosAnalysed;

  static AiAssessment? fromJson(Object? j) {
    if (j is! Map) return null;
    double? d(String k) => (j[k] as num?)?.toDouble();
    return AiAssessment(
      bodyFatPct: d('bodyFatPct'), bodyFatLow: d('bodyFatLow'), bodyFatHigh: d('bodyFatHigh'),
      photoComparison: j['photoComparison'] as String? ?? '',
      trainingSummary: j['trainingSummary'] as String? ?? '',
      photosAnalysed: (j['photosAnalysed'] as num?)?.round() ?? 0,
    );
  }

  String? get bodyFatLabel => bodyFatPct == null
      ? null
      : '≈ ${_kg(bodyFatPct!)} %${bodyFatLow != null && bodyFatHigh != null ? ' (entre ${_kg(bodyFatLow!)} et ${_kg(bodyFatHigh!)} %)' : ''}';
}

/// Cibles avant / après un ajustement.
class AiTargets {
  const AiTargets({required this.kcal, required this.proteinG, required this.fatG, required this.carbsG, this.mealStructure, this.additions = const []});
  final int kcal, proteinG, fatG, carbsG;
  final MealStructure? mealStructure;
  /// Aliments ajoutés au plan de repas par le coach IA.
  final List<AiAddition> additions;

  static AiTargets? fromJson(Object? j) {
    if (j is! Map) return null;
    int n(String k) => (j[k] as num?)?.round() ?? 0;
    return AiTargets(
      kcal: n('kcal'), proteinG: n('proteinG'), fatG: n('fatG'), carbsG: n('carbsG'),
      mealStructure: MealStructure.values.where((s) => s.name == j['mealStructure']).firstOrNull,
      additions: AiAddition.listFromJson(j['additions']),
    );
  }
}

enum AiStatus {
  pending('Analyse en cours…'),
  applied('Plan ajusté'),
  kept('Plan gardé'),
  skipped('Pas d\'ajustement'),
  reverted('Ajustement annulé'),
  error('Analyse impossible');

  const AiStatus(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

class AiAdjustment {
  AiAdjustment({
    required this.id, required this.createdAt, required this.status, required this.reason, this.trigger = 'cron', this.message, this.before, this.after,
    this.guards = const [], this.assessment, this.loadsBefore = const {}, this.loadsAfter = const {},
  });
  final int id;
  final DateTime createdAt;
  final AiStatus status;
  final String trigger;
  final String reason;
  final String? message;
  final AiTargets? before, after;
  /// Règles de sécurité qui ont modifié la proposition de l'IA.
  final List<String> guards;
  final AiAssessment? assessment;
  /// Charges changées par cet ajustement (avant / après).
  final Map<String, AiLoad> loadsBefore, loadsAfter;

  factory AiAdjustment.fromJson(Map<String, dynamic> j) => AiAdjustment(
        id: (j['id'] as num).toInt(),
        createdAt: DateTime.tryParse('${j['createdAt']}')?.toLocal() ?? DateTime.now(),
        status: AiStatus.values.where((s) => s.name == j['status']).firstOrNull ?? AiStatus.error,
        trigger: j['trigger'] as String? ?? 'cron',
        reason: j['reason'] as String? ?? '',
        message: j['message'] as String?,
        before: AiTargets.fromJson(j['before']),
        after: AiTargets.fromJson(j['after']),
        guards: ((j['guards'] as List?) ?? const []).map((e) => '$e').toList(),
        assessment: AiAssessment.fromJson(j['assessment']),
        loadsBefore: AiLoad.mapFromJson(j['loadsBefore']),
        loadsAfter: AiLoad.mapFromJson(j['loadsAfter']),
      );

  /// Lignes lisibles des changements (« Calories : 2300 → 2150 kcal (−150) »).
  List<String> get changes => aiChanges(before, after);

  /// Lignes lisibles des charges (« Squat barre : 80 kg × 10 reps × 3 séries → 82,5 kg × 8 reps × 3 séries »).
  List<String> get loadChanges => [
        for (final e in loadsAfter.entries)
          '${exerciseById[e.key]?.name ?? e.key} : ${loadsBefore[e.key] == null ? '' : '${loadsBefore[e.key]!.label} → '}${e.value.label}'
              '${e.value.note.isEmpty ? '' : ' (${e.value.note})'}',
      ];
}

List<String> aiChanges(AiTargets? b, AiTargets? a) {
  if (b == null || a == null) return const [];
  String line(String label, int x, int y, String unit) {
    final d = y - x;
    return '$label : $x → $y $unit (${d > 0 ? '+' : '−'}${d.abs()})';
  }
  return [
    if (a.kcal != b.kcal) line('Calories', b.kcal, a.kcal, 'kcal'),
    if (a.proteinG != b.proteinG) line('Protéines', b.proteinG, a.proteinG, 'g'),
    if (a.fatG != b.fatG) line('Lipides', b.fatG, a.fatG, 'g'),
    if (a.carbsG != b.carbsG) line('Glucides', b.carbsG, a.carbsG, 'g'),
    if (a.mealStructure != b.mealStructure) 'Repas : ${b.mealStructure?.label ?? 'automatique'} → ${a.mealStructure?.label ?? 'automatique'}',
    for (final x in a.additions)
      if (!b.additions.any((y) => _same(x, y))) tr('Ajout : ${_addition(x)}'),
    for (final y in b.additions)
      if (!a.additions.any((x) => _same(x, y))) tr('Retiré : ${_addition(y)}'),
  ];
}

bool _same(AiAddition x, AiAddition y) => x.foodId == y.foodId && x.grams == y.grams && x.slot == y.slot;

String _addition(AiAddition x) {
  final slot = Slot.values.where((s) => s.name == x.slot).firstOrNull?.label.toLowerCase() ?? x.slot;
  return tr('${x.grams.round()} g ${x.food?.name ?? x.foodId} ($slot, ${x.nutrientLabel})');
}

class AiCoachState {
  AiCoachState({required this.mode, required this.active, required this.configured, required this.hasHumanCoach, required this.history, this.lastRunAt, this.photoConsent});
  /// Choix du coach humain : 'auto' ou 'off'.
  final String mode;
  /// Le client est suivi par l'IA (pas de coach humain, ou coach qui l'a activé).
  final bool active;
  /// La clé de l'API est branchée sur le serveur.
  final bool configured;
  final bool hasHumanCoach;
  final DateTime? lastRunAt;
  final List<AiAdjustment> history;
  /// Accord du client pour l'analyse de ses photos (null : jamais demandé).
  final bool? photoConsent;

  factory AiCoachState.fromJson(Map<String, dynamic> j) => AiCoachState(
        mode: j['mode'] as String? ?? 'off',
        active: j['active'] == true,
        configured: j['configured'] == true,
        hasHumanCoach: j['hasHumanCoach'] == true,
        lastRunAt: DateTime.tryParse('${j['lastRunAt']}')?.toLocal(),
        photoConsent: j['photoConsent'] is bool ? j['photoConsent'] as bool : null,
        history: [for (final h in (j['history'] as List? ?? const [])) AiAdjustment.fromJson(h as Map<String, dynamic>)],
      );

  /// Dernier ajustement appliqué (le seul qui peut être annulé).
  AiAdjustment? get lastApplied => history.where((h) => h.status == AiStatus.applied).firstOrNull;

  /// Une analyse tourne en ce moment.
  bool get running => history.firstOrNull?.status == AiStatus.pending;

  /// Prochain bilan : le vendredi qui suit la dernière analyse (au moins 4 jours après).
  DateTime? get nextRunAt {
    final last = lastRunAt;
    if (last == null) return null;
    var d = DateTime(last.year, last.month, last.day).add(const Duration(days: 4));
    while (d.weekday != DateTime.friday) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }

  /// Estimations de masse grasse des derniers bilans (la plus récente en premier).
  List<(DateTime, double)> get bodyFatTrend => [
        for (final h in history)
          if (h.assessment?.bodyFatPct != null) (h.createdAt, h.assessment!.bodyFatPct!),
      ];
}
