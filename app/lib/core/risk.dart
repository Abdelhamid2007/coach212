// Score de risque de décrochage d'un client, pour le tableau de bord du coach.
// Les signaux viennent de GET /coach/clients (dernier journal, dernier bilan, profil)
// et de GET /coach/risk (jours logués, séances, pesées).
import 'package:coach212/l10n/l10n.dart';
import 'models.dart';

enum RiskLevel {
  faible('Risque faible'),
  moyen('Risque moyen'),
  eleve('Risque élevé');

  const RiskLevel(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

/// Raison d'un risque : chacune a son action rapide côté coach.
enum RiskReason { accueil, journal, seances, stagnation, pesee, bilan }

class RiskFactor {
  const RiskFactor(this.reason, this.points, this.label);
  final RiskReason reason;
  final int points;
  final String label;
  @override
  String toString() => '$label ($points)';
}

class RiskAssessment {
  RiskAssessment(List<RiskFactor> factors) : factors = [...factors]..sort((a, b) => b.points - a.points);
  final List<RiskFactor> factors;
  int get score => factors.fold<int>(0, (n, f) => n + f.points).clamp(0, 100);
  RiskLevel get level => score >= 50 ? RiskLevel.eleve : (score >= 25 ? RiskLevel.moyen : RiskLevel.faible);
  RiskFactor? get main => factors.isEmpty ? null : factors.first;
  bool has(RiskReason r) => factors.any((f) => f.reason == r);
}

int? _daysSince(String? date, DateTime today) {
  final d = date == null ? null : DateTime.tryParse(date);
  if (d == null) return null;
  return today.difference(DateTime(d.year, d.month, d.day)).inDays;
}

/// Évalue un client. [client] : une ligne de /coach/clients ; [signals] : sa ligne de /coach/risk.
RiskAssessment assessRisk(Map<String, dynamic> client, Map<String, dynamic>? signals, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final s = signals ?? const <String, dynamic>{};
  // Ancienneté du compte : pas d'alerte pour un client inscrit il y a moins de 2 jours.
  final age = _daysSince((client['createdAt'] ?? s['createdAt']) as String?, today) ?? 30;
  final out = <RiskFactor>[];
  if (age < 2) return RiskAssessment(out);

  if (client['profile'] == null) {
    return RiskAssessment([RiskFactor(RiskReason.accueil, 40, tr('Formulaire d\'accueil non rempli'))]);
  }
  final p = Profile.fromJson(client['profile'] as Map<String, dynamic>);

  // 1. Journal : ne logue plus, ou de façon irrégulière.
  final log = _daysSince(client['lastLog'] as String?, today);
  final noLog = log ?? age;
  if (noLog >= 7) {
    out.add(RiskFactor(RiskReason.journal, 35, log == null ? tr('N\'a jamais rempli son journal') : tr('Ne logue plus depuis $noLog j')));
  } else if (noLog >= 4) {
    out.add(RiskFactor(RiskReason.journal, 25, tr('Pas de journal depuis $noLog j')));
  } else if (noLog >= 2) {
    out.add(RiskFactor(RiskReason.journal, 12, tr('Pas de journal depuis $noLog j')));
  } else if (s['logDays7'] is num && age >= 7) {
    final days = (s['logDays7'] as num).toInt();
    if (days <= 3) out.add(RiskFactor(RiskReason.journal, 10, tr('Journal irrégulier ($days j sur 7)')));
  }

  // 2. Séances sautées sur les 14 derniers jours (selon le nombre de séances prévues par semaine).
  if (p.place != TrainingPlace.aucun && s['sessions14'] is num) {
    final expected = (p.trainingDaysPerWeek.clamp(1, 7) * (age < 14 ? age : 14) / 7).floor();
    final done = (s['sessions14'] as num).toInt();
    if (expected >= 2 && done < expected * 0.75) {
      final missedShare = 1 - done / expected;
      out.add(RiskFactor(
        RiskReason.seances,
        (12 + 25 * missedShare).round().clamp(12, 35),
        done == 0 ? tr('Aucune séance en ${age < 14 ? age : 14} j') : tr('Séances sautées ($done sur $expected prévues)'),
      ));
    }
  }

  // 3. Poids qui stagne (ou va dans le mauvais sens) sur au moins 2 semaines.
  final weights = [
    for (final w in (s['weights'] as List? ?? const []))
      if (w is Map && w['weight'] is num && DateTime.tryParse('${w['date']}') != null)
        (date: DateTime.parse('${w['date']}'), kg: (w['weight'] as num).toDouble()),
  ]..sort((a, b) => a.date.compareTo(b.date));
  final stalled = weightStall(p.goal, weights);
  if (stalled != null) out.add(RiskFactor(RiskReason.stagnation, 20, stalled));

  // 4. Plus de pesée.
  final weigh = _daysSince(s['lastWeighIn'] as String?, today);
  if (signals != null && age >= 10 && (weigh == null || weigh >= 14)) {
    out.add(RiskFactor(RiskReason.pesee, 10, weigh == null ? tr('Aucune pesée') : tr('Pas de pesée depuis $weigh j')));
  }

  // 5. Bilan hebdomadaire en retard.
  final ck = _daysSince(client['lastCheckin'] as String?, today);
  if (ck == null && age > 7) {
    out.add(RiskFactor(RiskReason.bilan, 15, tr('Aucun bilan')));
  } else if (ck != null && ck > 14) {
    out.add(RiskFactor(RiskReason.bilan, 20, tr('Bilan en retard ($ck j)')));
  } else if (ck != null && ck > 7) {
    out.add(RiskFactor(RiskReason.bilan, 12, tr('Bilan en retard ($ck j)')));
  }
  return RiskAssessment(out);
}

/// Texte de stagnation si le poids ne va pas dans le sens de l'objectif, sinon null.
/// Compare la moyenne de la première et de la dernière semaine de la période.
String? weightStall(Goal goal, List<({DateTime date, double kg})> weights) {
  final losing = goal == Goal.perteGras || goal == Goal.seche;
  final gaining = goal == Goal.priseMuscle || goal == Goal.prisePoids;
  if ((!losing && !gaining) || weights.length < 3) return null;
  final first = weights.first.date, last = weights.last.date;
  final span = last.difference(first).inDays;
  if (span < 14) return null;
  double avg(Iterable<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
  final start = avg(weights.where((w) => w.date.difference(first).inDays < 7).map((w) => w.kg));
  final end = avg(weights.where((w) => last.difference(w.date).inDays < 7).map((w) => w.kg));
  final weeks = span / 7;
  final perWeek = (end - start) / weeks;
  final delta = end - start;
  final sign = delta >= 0 ? '+' : '−';
  final txt = tr('$sign${delta.abs().toStringAsFixed(1)} kg en ${weeks.round()} sem.');
  if (losing && perWeek > 0.15) return tr('Poids en hausse ($txt)');
  if (losing && perWeek > -0.1) return tr('Poids qui stagne ($txt)');
  if (gaining && perWeek < -0.1) return tr('Poids en baisse ($txt)');
  if (gaining && perWeek < 0.05) return tr('Poids qui stagne ($txt)');
  return null;
}

/// Messages de relance proposés au coach, selon la raison principale.
List<String> riskQuickReplies(String firstName, RiskAssessment r) {
  final f = firstName;
  final byReason = <RiskReason, String>{
    RiskReason.accueil: tr('Bienvenue $f ! Il te reste à remplir le formulaire d\'accueil dans l\'app pour que je prépare ton programme et ton plan repas.'),
    RiskReason.journal: tr('Salut $f, je ne vois plus ton journal depuis quelques jours. Tout va bien ? Même une journée imparfaite, note-la : c\'est ce qui m\'aide à t\'aider.'),
    RiskReason.seances: tr('Hey $f, les séances ont sauté ces derniers jours. On adapte ? Dis-moi combien de séances tu peux vraiment faire cette semaine et je réajuste ton programme.'),
    RiskReason.stagnation: tr('$f, ton poids bouge peu en ce moment. C\'est normal, on va ajuster ton plan ensemble. Tu as eu des écarts, du stress ou peu de sommeil ces derniers temps ?'),
    RiskReason.pesee: tr('Pense à te peser demain matin à jeun, $f ! Ça me permet de suivre ta progression de près.'),
    RiskReason.bilan: tr('$f, ton bilan de la semaine m\'attend 🙂 Prends 2 minutes aujourd\'hui pour le remplir (poids, photos, ressenti).'),
  };
  return [
    for (final x in r.factors) ?byReason[x.reason],
    tr('Je t\'appelle dans la journée pour faire le point ensemble.'),
  ];
}
