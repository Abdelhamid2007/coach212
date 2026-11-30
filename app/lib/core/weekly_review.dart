// Bilan hebdomadaire assisté : résumé automatique de la semaine et brouillon de réponse du coach.
// Tout est calculé par des règles simples (aucun service d'IA) à partir des pesées, des mensurations,
// du journal (repas, séances, pas, eau) et des notes du bilan.
import 'package:coach212/l10n/l10n.dart';
import 'daily.dart';
import 'models.dart';

/// Une journée de la semaine du bilan, déjà comparée aux objectifs du jour.
class ReviewDay {
  const ReviewDay({
    required this.date,
    this.foodLogged = false,
    this.kcal = 0,
    this.kcalTarget = 0,
    this.protein = 0,
    this.proteinTarget = 0,
    this.sessionPlanned = false,
    this.sessionDone = false,
    this.steps,
    this.stepsTarget = 0,
    this.waterMl,
    this.waterTarget = 0,
  });
  final DateTime date;
  final bool foodLogged;
  final double kcal, protein;
  final int kcalTarget, proteinTarget;
  final bool sessionPlanned, sessionDone;
  final int? steps, waterMl;
  final int stepsTarget, waterTarget;
}

/// Évolution d'une mensuration : valeur actuelle, écart sur la semaine et depuis le début.
class MeasureChange {
  const MeasureChange(this.key, this.label, this.current, this.weekDelta, this.totalDelta);
  final String key, label;
  final double current;
  final double? weekDelta, totalDelta;
}

/// Verdict de la semaine par rapport à l'objectif du client.
enum ReviewTrend {
  good('Dans la bonne direction'),
  slow('Ça avance lentement'),
  stalled('Stagnation'),
  wrongWay('Dans le mauvais sens'),
  unknown('Pas assez de pesées');

  const ReviewTrend(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

class WeeklyReview {
  WeeklyReview({
    required this.start,
    required this.end,
    required this.weighIns,
    required this.weekAvg,
    required this.prevWeekAvg,
    required this.totalDelta,
    required this.trend,
    required this.measures,
    required this.foodDays,
    required this.kcalOkDays,
    required this.proteinOkDays,
    required this.sessionsDone,
    required this.sessionsPlanned,
    required this.stepsAvg,
    required this.stepsOkDays,
    required this.waterOkDays,
    required this.score,
    required this.positives,
    required this.toWork,
    required this.draft,
  });

  final DateTime start, end;
  final int weighIns;
  /// Moyenne des pesées de la semaine et de la semaine précédente (null sans pesée).
  final double? weekAvg, prevWeekAvg;
  /// Écart entre la moyenne de la semaine et la toute première pesée.
  final double? totalDelta;
  final ReviewTrend trend;
  final List<MeasureChange> measures;
  final int foodDays, kcalOkDays, proteinOkDays, sessionsDone, sessionsPlanned, stepsOkDays, waterOkDays;
  final int? stepsAvg;
  /// Régularité sur 100 (même calcul que l'onglet Journal).
  final int score;
  final List<String> positives, toWork;
  final String draft;

  double? get weekDelta => weekAvg != null && prevWeekAvg != null ? weekAvg! - prevWeekAvg! : null;
}

Map<String, String> get measureLabels => {'waist': tr('Tour de taille'), 'hips': tr('Hanches'), 'chest': tr('Poitrine'), 'arm': tr('Bras'), 'thigh': tr('Cuisse'), 'neck': tr('Cou'), 'bodyFatNavy': tr('Masse grasse')};

String _kg(double v, {bool sign = false}) => '${sign && v > 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} kg';
String _cm(double v, {bool sign = false}) => '${sign && v > 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} cm';
String _unit(String key, double v, {bool sign = false}) => key == 'bodyFatNavy' ? '${sign && v > 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} %' : _cm(v, sign: sign);

bool _losing(Goal g) => g == Goal.perteGras || g == Goal.seche;
bool _gaining(Goal g) => g == Goal.priseMuscle || g == Goal.prisePoids;

/// Construit le résumé de la semaine qui se termine le jour du bilan (`end`, inclus, 7 jours).
WeeklyReview buildWeeklyReview({
  required DateTime end,
  required Goal goal,
  required List<WeightPoint> weights,
  required List<Map<String, dynamic>> measurements,
  required List<ReviewDay> days,
  required Map<String, dynamic> checkin,
  String firstName = '',
}) {
  final endDay = DateTime(end.year, end.month, end.day);
  final start = endDay.subtract(const Duration(days: 6));
  final prevStart = start.subtract(const Duration(days: 7));
  bool within(DateTime d, DateTime a, DateTime b) {
    final x = DateTime(d.year, d.month, d.day);
    return !x.isBefore(a) && !x.isAfter(b);
  }

  // ----- Poids : moyenne de la semaine contre moyenne de la semaine d'avant -----
  final sorted = [...weights]..sort((a, b) => a.date.compareTo(b.date));
  final week = sorted.where((p) => within(p.date, start, endDay)).toList();
  final prev = sorted.where((p) => within(p.date, prevStart, start.subtract(const Duration(days: 1)))).toList();
  double? avg(List<WeightPoint> l) => l.isEmpty ? null : l.map((p) => p.kg).reduce((a, b) => a + b) / l.length;
  final weekAvg = avg(week);
  // Sans pesée la semaine d'avant : on compare à la dernière pesée connue avant la semaine.
  final before = sorted.where((p) => p.date.isBefore(start)).toList();
  final prevAvg = avg(prev) ?? (before.isEmpty ? null : before.last.kg);
  final firstKg = sorted.isEmpty ? null : sorted.first.kg;
  final totalDelta = weekAvg != null && firstKg != null && sorted.first.date.isBefore(start) ? weekAvg - firstKg : null;
  final delta = weekAvg != null && prevAvg != null ? weekAvg - prevAvg : null;
  final pct = delta != null && prevAvg! > 0 ? delta / prevAvg * 100 : null;

  // ----- Mensurations -----
  final ms = [...measurements]..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
  final endIso = isoDate(endDay), startIso = isoDate(start);
  final measures = <MeasureChange>[];
  for (final e in measureLabels.entries) {
    final withKey = [for (final m in ms) if ((m['data'] as Map)[e.key] is num && (m['date'] as String).compareTo(endIso) <= 0) m];
    if (withKey.isEmpty) continue;
    final last = withKey.last;
    if ((last['date'] as String).compareTo(startIso) < 0) continue; // pas mesuré cette semaine
    double v(Map m) => ((m['data'] as Map)[e.key] as num).toDouble();
    final earlier = [for (final m in withKey) if ((m['date'] as String).compareTo(startIso) < 0) m];
    measures.add(MeasureChange(
      e.key, e.value, v(last),
      earlier.isEmpty ? null : v(last) - v(earlier.last),
      withKey.length < 2 ? null : v(last) - v(withKey.first),
    ));
  }
  final waist = measures.where((m) => m.key == 'waist').firstOrNull;

  // ----- Verdict poids selon l'objectif -----
  ReviewTrend trend;
  if (pct == null) {
    trend = ReviewTrend.unknown;
  } else if (_losing(goal)) {
    trend = pct <= -0.4 ? ReviewTrend.good : (pct <= -0.15 ? ReviewTrend.slow : (pct < 0.25 ? ReviewTrend.stalled : ReviewTrend.wrongWay));
  } else if (_gaining(goal)) {
    trend = pct >= 0.15 && pct <= 0.75 ? ReviewTrend.good : (pct > 0.75 ? ReviewTrend.wrongWay : (pct > 0 ? ReviewTrend.slow : (pct > -0.25 ? ReviewTrend.stalled : ReviewTrend.wrongWay)));
  } else if (goal == Goal.recomposition) {
    // Recomposition : la balance bouge peu, c'est le tour de taille qui compte.
    final w = waist?.weekDelta;
    trend = w != null && w <= -0.3 ? ReviewTrend.good : (pct.abs() <= 0.5 ? ReviewTrend.good : (pct > 0.5 ? ReviewTrend.wrongWay : ReviewTrend.slow));
  } else {
    trend = pct.abs() <= 0.6 ? ReviewTrend.good : ReviewTrend.wrongWay;
  }

  // ----- Adhérence -----
  final foodDays = days.where((d) => d.foodLogged).length;
  final kcalOk = days.where((d) => d.foodLogged && d.kcalTarget > 0 && (d.kcal - d.kcalTarget).abs() <= d.kcalTarget * 0.1).length;
  final protOk = days.where((d) => d.foodLogged && d.proteinTarget > 0 && d.protein >= d.proteinTarget * 0.9).length;
  final planned = days.where((d) => d.sessionPlanned).length;
  final done = days.where((d) => d.sessionDone).length;
  final stepDays = [for (final d in days) if (d.steps != null && d.steps! > 0) d];
  final stepsAvg = stepDays.isEmpty ? null : (stepDays.map((d) => d.steps!).reduce((a, b) => a + b) / stepDays.length).round();
  final stepsOk = days.where((d) => (d.steps ?? 0) >= d.stepsTarget * 0.8 && d.stepsTarget > 0).length;
  final stepsTarget = days.isEmpty ? 0 : days.map((d) => d.stepsTarget).reduce((a, b) => a > b ? a : b);
  final waterOk = days.where((d) => (d.waterMl ?? 0) >= d.waterTarget * 0.8 && d.waterTarget > 0).length;
  final score = adherenceScore(daysLogged: foodDays, sessionsDone: done.clamp(0, planned == 0 ? done : planned), sessionsPlanned: planned, waterDaysOk: waterOk, stepsDaysOk: stepsOk);

  // ----- Ce qui va bien / à travailler -----
  final positives = <String>[];
  final toWork = <String>[];
  num? score5(String k) => checkin[k] is num ? checkin[k] as num : null;

  switch (trend) {
    case ReviewTrend.good:
      positives.add(delta!.abs() < 0.05 ? tr('Poids stable (${_kg(weekAvg!)} en moyenne), c\'est ce qu\'on veut') : tr('Poids : ${_kg(delta, sign: true)} sur la semaine (moyenne ${_kg(weekAvg!)}), pile dans le rythme visé'));
    case ReviewTrend.slow:
      positives.add(tr('Poids : ${_kg(delta!, sign: true)} sur la semaine, ça avance doucement'));
    case ReviewTrend.stalled:
      toWork.add(tr('Le poids n\'a presque pas bougé (${_kg(delta!, sign: true)}). On reste rigoureux encore une semaine avant d\'ajuster'));
    case ReviewTrend.wrongWay:
      toWork.add(tr('Poids : ${_kg(delta!, sign: true)} sur la semaine, ce n\'est pas le sens voulu. On regarde ensemble les repas et le sel'));
    case ReviewTrend.unknown:
      toWork.add(week.isEmpty ? tr('Aucune pesée cette semaine : pèse-toi au moins 3 matins (à jeun, après les toilettes)') : tr('Continue à te peser plusieurs matins par semaine pour voir la vraie tendance'));
  }
  if (week.isNotEmpty && week.length < 3 && trend != ReviewTrend.unknown) toWork.add(tr('Seulement ${week.length} pesée(s) : vise 3 matins par semaine pour une moyenne fiable'));
  if (totalDelta != null && totalDelta.abs() >= 0.5 && ((_losing(goal) && totalDelta < 0) || (_gaining(goal) && totalDelta > 0))) {
    // Collé à la ligne du poids quand elle est positive, sinon une ligne à part pour garder le moral.
    if (positives.isNotEmpty) {
      positives[0] += tr(' (${_kg(totalDelta, sign: true)} depuis le début)');
    } else {
      positives.add(tr('Depuis le début : ${_kg(totalDelta, sign: true)}'));
    }
  }
  final waistWeek = waist?.weekDelta != null && waist!.weekDelta! <= -0.5;
  final waistTotal = waist?.totalDelta != null && waist!.totalDelta! <= -1;
  if (waistWeek || waistTotal) {
    positives.add(tr('Tour de taille : ${[if (waistWeek) '${_cm(waist.weekDelta!, sign: true)} sur la semaine', if (waistTotal) '${_cm(waist.totalDelta!, sign: true)} depuis le début'].join(', ')}'));
  }
  if (_losing(goal) && waist?.weekDelta != null && waist!.weekDelta! >= 1) toWork.add(tr('Tour de taille en hausse (${_cm(waist.weekDelta!, sign: true)}). Mesure toujours au nombril, le matin'));

  final food = <String>[];
  if (foodDays >= 6) {
    food.add(tr('journal rempli $foodDays jours sur 7'));
  } else if (foodDays <= 3) {
    toWork.add(foodDays == 0 ? tr('Aucun repas noté cette semaine : note au moins tes repas principaux') : tr('Journal rempli seulement $foodDays jours sur 7 : note aussi les jours difficiles, c\'est là qu\'on apprend le plus'));
  }
  if (foodDays >= 3) {
    if (kcalOk >= (foodDays * 0.7).ceil()) food.add(tr('calories dans la cible $kcalOk jours'));
    if (protOk < (foodDays / 2).ceil()) toWork.add(tr('Protéines souvent trop basses ($protOk jours sur $foodDays à l\'objectif) : ajoute œufs, poulet, poisson, lben ou fromage blanc'));
    if (protOk >= foodDays - 1 && protOk >= 3) food.add(tr('protéines atteintes $protOk jours'));
  }
  if (food.isNotEmpty) positives.add(tr('Nutrition : ${food.join(', ')}'));
  if (planned > 0) {
    if (done >= planned) {
      positives.add(tr('Toutes les séances faites ($done/$planned)'));
    } else if (done == 0) {
      toWork.add(tr('Aucune séance faite sur $planned prévues : on bloque des créneaux fixes dans ton agenda'));
    } else {
      toWork.add(tr('Séances : $done sur $planned. On vise toutes les séances la semaine prochaine'));
    }
  }
  if (stepsAvg != null && stepsTarget > 0) {
    if (stepsAvg >= stepsTarget) {
      positives.add(tr('Pas : $stepsAvg par jour en moyenne (objectif $stepsTarget)'));
    } else if (stepsAvg < stepsTarget * 0.7) {
      toWork.add(tr('Pas : $stepsAvg par jour en moyenne, l\'objectif est $stepsTarget. Une marche de 20 min après le déjeuner aide beaucoup'));
    }
  }
  if (days.isNotEmpty && days.any((d) => d.waterTarget > 0)) {
    if (waterOk <= 2 && days.any((d) => d.waterMl != null)) toWork.add(tr('Eau : objectif atteint seulement $waterOk jours. Garde une bouteille près de toi'));
    if (waterOk >= 6) positives.add(tr('Eau bien suivie ($waterOk jours sur 7)'));
  }

  final sleep = score5('sleep'), stress = score5('stress'), hunger = score5('hunger'), energy = score5('energy'), adh = score5('adherence');
  if (sleep != null && sleep <= 2) toWork.add(tr('Sommeil difficile cette semaine : écrans coupés 30 min avant le coucher et heure fixe'));
  if (stress != null && stress >= 4) toWork.add(tr('Stress élevé : on garde le plan simple, et une marche le soir peut aider'));
  if (hunger != null && hunger >= 4) toWork.add(tr('Beaucoup de faim : plus de légumes et de protéines à chaque repas, et on vérifie que tu ne sautes pas de repas'));
  if (energy != null && energy <= 2) toWork.add(tr('Énergie basse : dis-moi si c\'est lié au sommeil, au travail ou aux séances'));
  if (energy != null && energy >= 4) positives.add(tr('Bonne énergie ($energy/5)'));
  if (adh != null && adh >= 4 && foodDays >= 4) positives.add(tr('Tu te sens régulier sur le plan ($adh/5), et ça se voit'));

  // ----- Brouillon de réponse -----
  final name = firstName.trim().split(RegExp(r'\s+')).first;
  final notes = (checkin['notes'] as String?)?.trim() ?? '';
  final b = StringBuffer(tr('Salut${name.isEmpty ? '' : ' $name'} ! Merci pour ton bilan de la semaine.'));
  if (notes.isNotEmpty) b.write(tr(' J\'ai bien lu ton message.'));
  b.writeln();
  if (positives.isNotEmpty) {
    b.writeln();
    b.writeln(tr('✅ Ce qui va bien :'));
    for (final p in positives.take(6)) {
      b.writeln('• $p');
    }
  }
  if (toWork.isNotEmpty) {
    b.writeln();
    b.writeln(tr('🎯 Pour cette semaine :'));
    for (final t in toWork.take(3)) {
      b.writeln('• $t');
    }
  }
  b.writeln();
  b.write(switch (trend) {
    ReviewTrend.good => tr('Tu es sur la bonne voie, on garde exactement le même plan. Continue comme ça 💪'),
    ReviewTrend.slow => tr('Ça avance, on garde le plan et on soigne les détails ci-dessus 💪'),
    ReviewTrend.stalled || ReviewTrend.wrongWay => score >= 70
        ? tr('Tu es régulier, donc si ça ne bouge pas la semaine prochaine, j\'ajusterai ton plan. On reste concentrés 💪')
        : tr('Avant de changer le plan, on vise une semaine bien suivie. Je compte sur toi 💪'),
    ReviewTrend.unknown => tr('Envoie-moi tes pesées cette semaine pour qu\'on suive la tendance. Je compte sur toi 💪'),
  });

  return WeeklyReview(
    start: start,
    end: endDay,
    weighIns: week.length,
    weekAvg: weekAvg,
    prevWeekAvg: prevAvg,
    totalDelta: totalDelta,
    trend: trend,
    measures: measures,
    foodDays: foodDays,
    kcalOkDays: kcalOk,
    proteinOkDays: protOk,
    sessionsDone: done,
    sessionsPlanned: planned,
    stepsAvg: stepsAvg,
    stepsOkDays: stepsOk,
    waterOkDays: waterOk,
    score: score,
    positives: positives,
    toWork: toWork,
    draft: b.toString(),
  );
}

/// Texte court d'une mensuration pour l'affichage (« Tour de taille 82,0 cm (−1,0 cm) »).
String measureChangeText(MeasureChange m) => [
      '${m.label} ${_unit(m.key, m.current)}',
      if (m.weekDelta != null) tr('(${_unit(m.key, m.weekDelta!, sign: true)} sur la semaine)'),
      if (m.totalDelta != null) tr('· ${_unit(m.key, m.totalDelta!, sign: true)} depuis le début'),
    ].join(' ');

String weightText(double v, {bool sign = false}) => _kg(v, sign: sign);
