// Coach IA : état et historique des ajustements hebdomadaires du plan (calculés par l'API).
import 'models.dart';

/// Cibles avant / après un ajustement.
class AiTargets {
  const AiTargets({required this.kcal, required this.proteinG, required this.fatG, required this.carbsG, this.mealStructure});
  final int kcal, proteinG, fatG, carbsG;
  final MealStructure? mealStructure;

  static AiTargets? fromJson(Object? j) {
    if (j is! Map) return null;
    int n(String k) => (j[k] as num?)?.round() ?? 0;
    return AiTargets(
      kcal: n('kcal'), proteinG: n('proteinG'), fatG: n('fatG'), carbsG: n('carbsG'),
      mealStructure: MealStructure.values.where((s) => s.name == j['mealStructure']).firstOrNull,
    );
  }
}

enum AiStatus {
  applied('Plan ajusté'),
  kept('Plan gardé'),
  skipped('Pas d\'ajustement'),
  reverted('Ajustement annulé'),
  error('Analyse impossible');

  const AiStatus(this.label);
  final String label;
}

class AiAdjustment {
  AiAdjustment({required this.id, required this.createdAt, required this.status, required this.reason, this.trigger = 'cron', this.message, this.before, this.after, this.guards = const []});
  final int id;
  final DateTime createdAt;
  final AiStatus status;
  final String trigger;
  final String reason;
  final String? message;
  final AiTargets? before, after;
  /// Règles de sécurité qui ont modifié la proposition de l'IA.
  final List<String> guards;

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
      );

  /// Lignes lisibles des changements (« Calories : 2300 → 2150 kcal (−150) »).
  List<String> get changes => aiChanges(before, after);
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
  ];
}

class AiCoachState {
  AiCoachState({required this.mode, required this.active, required this.configured, required this.hasHumanCoach, required this.history, this.lastRunAt});
  /// Choix du coach humain : 'auto' ou 'off'.
  final String mode;
  /// Le client est suivi par l'IA (pas de coach humain, ou coach qui l'a activé).
  final bool active;
  /// La clé de l'API est branchée sur le serveur.
  final bool configured;
  final bool hasHumanCoach;
  final DateTime? lastRunAt;
  final List<AiAdjustment> history;

  factory AiCoachState.fromJson(Map<String, dynamic> j) => AiCoachState(
        mode: j['mode'] as String? ?? 'off',
        active: j['active'] == true,
        configured: j['configured'] == true,
        hasHumanCoach: j['hasHumanCoach'] == true,
        lastRunAt: DateTime.tryParse('${j['lastRunAt']}')?.toLocal(),
        history: [for (final h in (j['history'] as List? ?? const [])) AiAdjustment.fromJson(h as Map<String, dynamic>)],
      );

  /// Dernier ajustement appliqué (le seul qui peut être annulé).
  AiAdjustment? get lastApplied => history.where((h) => h.status == AiStatus.applied).firstOrNull;

  /// Prochaine analyse automatique (7 jours après la dernière).
  DateTime? get nextRunAt => lastRunAt?.add(const Duration(days: 7));
}
