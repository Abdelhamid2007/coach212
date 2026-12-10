import 'dart:convert';

import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Rubrique « Respiration & concentration » : exercices de respiration guidée, méditations
// courtes et exercices de concentration, séparés des séances physiques.
// Conseils de bien-être généraux : ils ne remplacent pas l'avis d'un médecin.

enum BreathStep {
  inhale('Inspire'),
  hold('Bloque'),
  exhale('Expire'),
  holdEmpty('Poumons vides');

  const BreathStep(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

class BreathPhase {
  const BreathPhase(this.step, this.seconds, {this.topUp = false});
  final BreathStep step;
  final double seconds;

  /// Petite inspiration en plus, poumons déjà pleins (soupir physiologique).
  final bool topUp;

  String get label => topUp ? tr('Encore un peu') : step.label;
}

class BreathPattern {
  const BreathPattern({
    required this.id,
    required this.nameFr,
    required this.rhythm,
    required this.benefitFr,
    required this.howFr,
    required this.phases,
    required this.defaultMinutes,
    required this.color,
  });
  final String id;
  final String nameFr;
  final String rhythm;
  final String benefitFr;
  final String howFr;
  final List<BreathPhase> phases;
  final int defaultMinutes;
  final int color;

  String get name => tr(nameFr);
  String get benefit => tr(benefitFr);
  String get how => tr(howFr);

  double get cycleSeconds => phases.fold(0.0, (a, p) => a + p.seconds);

  /// Nombre de cycles complets pour une durée (au moins un).
  int cyclesFor(int minutes) => (minutes * 60 / cycleSeconds).round().clamp(1, 1000);

  /// Durée réelle (cycles complets) pour une durée demandée.
  double totalSeconds(int minutes) => cyclesFor(minutes) * cycleSeconds;

  /// Respirations par minute.
  double get perMinute => 60 / cycleSeconds;

  /// Où en est la séance après [elapsed] secondes.
  BreathState stateAt(double elapsed, int minutes) {
    final cycles = cyclesFor(minutes);
    final total = cycles * cycleSeconds;
    if (elapsed >= total) {
      return BreathState(cycle: cycles, cycles: cycles, phaseIndex: phases.length - 1, phase: phases.last, phaseProgress: 1, remainingInPhase: 0, scale: _scaleAfter(phases.length - 1, 1), done: true);
    }
    final t = elapsed < 0 ? 0.0 : elapsed;
    final cycle = (t / cycleSeconds).floor();
    var inCycle = t - cycle * cycleSeconds;
    var i = 0;
    while (i < phases.length - 1 && inCycle >= phases[i].seconds) {
      inCycle -= phases[i].seconds;
      i++;
    }
    final p = phases[i];
    final progress = (inCycle / p.seconds).clamp(0.0, 1.0);
    return BreathState(
      cycle: cycle + 1,
      cycles: cycles,
      phaseIndex: i,
      phase: p,
      phaseProgress: progress,
      remainingInPhase: p.seconds - inCycle,
      scale: _scaleAfter(i, progress),
      done: false,
    );
  }

  /// Taille du cercle (0 = poumons vides, 1 = poumons pleins).
  double _scaleAfter(int index, double progress) {
    double level(int upTo) {
      var l = 0.0;
      for (var k = 0; k < upTo; k++) {
        l = _levelAfter(phases[k], l);
      }
      return l;
    }

    final start = level(index);
    final end = _levelAfter(phases[index], start);
    final eased = progress < 0.5 ? 2 * progress * progress : 1 - 2 * (1 - progress) * (1 - progress);
    return start + (end - start) * eased;
  }

  static double _levelAfter(BreathPhase p, double before) => switch (p.step) {
        BreathStep.inhale => p.topUp ? 1.0 : (before == 0 ? (p.seconds <= 2 ? 0.8 : 1.0) : 1.0),
        BreathStep.exhale => 0.0,
        _ => before,
      };
}

class BreathState {
  const BreathState({
    required this.cycle,
    required this.cycles,
    required this.phaseIndex,
    required this.phase,
    required this.phaseProgress,
    required this.remainingInPhase,
    required this.scale,
    required this.done,
  });
  final int cycle;
  final int cycles;
  final int phaseIndex;
  final BreathPhase phase;
  final double phaseProgress;
  final double remainingInPhase;
  final double scale;
  final bool done;

  /// Chiffre affiché dans le cercle (compte à rebours de la phase).
  int get countdown => remainingInPhase <= 0 ? 0 : remainingInPhase.ceil();
}

const breathPatterns = <BreathPattern>[
  BreathPattern(
    id: 'coherence',
    nameFr: 'Cohérence cardiaque',
    rhythm: '5 · 5',
    benefitFr: 'Calme le stress et régule le cœur',
    howFr: 'Inspire 5 secondes par le nez, expire 5 secondes par la bouche, sans forcer. 6 respirations par minute, idéalement 3 fois par jour.',
    phases: [BreathPhase(BreathStep.inhale, 5), BreathPhase(BreathStep.exhale, 5)],
    defaultMinutes: 5,
    color: 0xFFBFE8D3,
  ),
  BreathPattern(
    id: 'box',
    nameFr: 'Respiration carrée',
    rhythm: '4 · 4 · 4 · 4',
    benefitFr: 'Concentration et sang-froid',
    howFr: 'Inspire 4 secondes, bloque 4 secondes poumons pleins, expire 4 secondes, bloque 4 secondes poumons vides. Utile avant un effort, un examen ou une réunion.',
    phases: [BreathPhase(BreathStep.inhale, 4), BreathPhase(BreathStep.hold, 4), BreathPhase(BreathStep.exhale, 4), BreathPhase(BreathStep.holdEmpty, 4)],
    defaultMinutes: 4,
    color: 0xFFD6E8FF,
  ),
  BreathPattern(
    id: '478',
    nameFr: 'Respiration 4-7-8',
    rhythm: '4 · 7 · 8',
    benefitFr: 'Aide à s\'endormir',
    howFr: 'Inspire 4 secondes par le nez, bloque 7 secondes, expire lentement 8 secondes par la bouche. À faire au lit, 4 à 8 cycles.',
    phases: [BreathPhase(BreathStep.inhale, 4), BreathPhase(BreathStep.hold, 7), BreathPhase(BreathStep.exhale, 8)],
    defaultMinutes: 2,
    color: 0xFFE6DCFF,
  ),
  BreathPattern(
    id: 'calm46',
    nameFr: 'Anti-stress 4-6',
    rhythm: '4 · 6',
    benefitFr: 'Détend vite, expiration plus longue',
    howFr: 'Inspire 4 secondes, expire 6 secondes. L\'expiration plus longue ralentit le cœur et apaise en quelques minutes.',
    phases: [BreathPhase(BreathStep.inhale, 4), BreathPhase(BreathStep.exhale, 6)],
    defaultMinutes: 3,
    color: 0xFFFFE2C7,
  ),
  BreathPattern(
    id: 'sigh',
    nameFr: 'Soupir physiologique',
    rhythm: '2 + 1 · 6',
    benefitFr: 'Retrouver son calme en 1 minute',
    howFr: 'Inspire par le nez, puis prends encore un peu d\'air, et expire longuement par la bouche. Le moyen le plus rapide de faire baisser la pression.',
    phases: [BreathPhase(BreathStep.inhale, 2), BreathPhase(BreathStep.inhale, 1, topUp: true), BreathPhase(BreathStep.exhale, 6)],
    defaultMinutes: 1,
    color: 0xFFFFF3B0,
  ),
];

BreathPattern breathPatternById(String id) => breathPatterns.firstWhere((p) => p.id == id, orElse: () => breathPatterns.first);

// ---------------- Méditations guidées ----------------

class GuideStep {
  const GuideStep(this.seconds, this.textFr);
  final int seconds;
  final String textFr;
  String get text => tr(textFr);
}

class Meditation {
  const Meditation({required this.id, required this.nameFr, required this.benefitFr, required this.steps, required this.color});
  final String id;
  final String nameFr;
  final String benefitFr;
  final List<GuideStep> steps;
  final int color;

  String get name => tr(nameFr);
  String get benefit => tr(benefitFr);
  int get totalSeconds => steps.fold(0, (a, s) => a + s.seconds);
  int get minutes => (totalSeconds / 60).round();

  /// Étape en cours après [elapsed] secondes (null quand c'est fini).
  int? stepAt(int elapsed) {
    var t = elapsed;
    for (var i = 0; i < steps.length; i++) {
      if (t < steps[i].seconds) return i;
      t -= steps[i].seconds;
    }
    return null;
  }
}

const meditations = <Meditation>[
  Meditation(
    id: 'ancrage',
    nameFr: 'Ancrage 5-4-3-2-1',
    benefitFr: 'Revenir au présent quand l\'esprit s\'emballe',
    color: 0xFFBFE8D3,
    steps: [
      GuideStep(20, 'Installe-toi, pieds au sol. Prends trois respirations lentes.'),
      GuideStep(35, 'Regarde autour de toi et nomme 5 choses que tu vois.'),
      GuideStep(35, 'Remarque 4 choses que tu peux toucher : tes vêtements, le sol, tes mains…'),
      GuideStep(30, 'Écoute : repère 3 sons, proches ou lointains.'),
      GuideStep(25, 'Cherche 2 odeurs autour de toi.'),
      GuideStep(20, 'Remarque 1 goût dans ta bouche.'),
      GuideStep(15, 'Une dernière respiration profonde. Tu es ici, maintenant.'),
    ],
  ),
  Meditation(
    id: 'scan',
    nameFr: 'Scan du corps',
    benefitFr: 'Relâcher les tensions, idéal après la séance ou le soir',
    color: 0xFFE6DCFF,
    steps: [
      GuideStep(30, 'Allonge-toi ou assieds-toi confortablement. Ferme les yeux et respire naturellement.'),
      GuideStep(30, 'Porte ton attention sur tes pieds. Sens leur poids, puis relâche-les.'),
      GuideStep(30, 'Remonte vers les mollets et les genoux. Laisse-les se détendre.'),
      GuideStep(30, 'Les cuisses et les hanches deviennent lourdes, détendues.'),
      GuideStep(30, 'Le ventre se soulève et redescend à chaque respiration.'),
      GuideStep(30, 'Le dos et les épaules : laisse-les descendre, loin des oreilles.'),
      GuideStep(30, 'Les bras, les mains, jusqu\'au bout des doigts se relâchent.'),
      GuideStep(30, 'La nuque, la mâchoire, le front : desserre les dents, détends le visage.'),
      GuideStep(30, 'Sens ton corps entier, calme et lourd. Reste ici quelques respirations.'),
      GuideStep(20, 'Bouge doucement les doigts, étire-toi, et ouvre les yeux quand tu es prêt.'),
    ],
  ),
  Meditation(
    id: 'souffle',
    nameFr: 'Attention au souffle',
    benefitFr: 'La base de la méditation de pleine conscience',
    color: 0xFFD6E8FF,
    steps: [
      GuideStep(30, 'Assieds-toi le dos droit, les épaules relâchées. Ferme les yeux.'),
      GuideStep(45, 'Sens l\'air frais qui entre par le nez, et l\'air plus chaud qui sort.'),
      GuideStep(60, 'Si une pensée arrive, remarque-la sans la juger, puis reviens au souffle.'),
      GuideStep(60, 'Compte tes expirations de 1 à 10, puis recommence à 1.'),
      GuideStep(60, 'Laisse le compte de côté. Observe simplement ta respiration.'),
      GuideStep(45, 'Élargis ton attention à tout ton corps, assis, qui respire.'),
      GuideStep(20, 'Prends une grande inspiration, expire, et ouvre les yeux.'),
    ],
  ),
  Meditation(
    id: 'sommeil',
    nameFr: 'Avant de dormir',
    benefitFr: 'Vider la tête et préparer le sommeil',
    color: 0xFFFFE2C7,
    steps: [
      GuideStep(30, 'Allongé, lumière éteinte, téléphone à côté. Respire lentement.'),
      GuideStep(45, 'Repense à ta journée sans t\'y arrêter, comme un film qui défile.'),
      GuideStep(40, 'Choisis un moment agréable de la journée et savoure-le.'),
      GuideStep(45, 'Ce qui reste à faire attendra demain. Pose-le de côté.'),
      GuideStep(60, 'Expire plus longtemps que tu n\'inspires. Ton corps s\'alourdit dans le lit.'),
      GuideStep(30, 'Laisse venir le sommeil. Bonne nuit.'),
    ],
  ),
];

Meditation meditationById(String id) => meditations.firstWhere((m) => m.id == id, orElse: () => meditations.first);

// ---------------- Exercices de concentration ----------------

enum FocusExercise {
  countBreaths('Compter ses respirations', 'Compte de 1 à 10 à chaque expiration, sans perdre le fil', 0xFFD6E8FF),
  fixPoint('Fixer un point', 'Garde le regard sur le point, note chaque distraction', 0xFFBFE8D3),
  reaction('Test de réaction', 'Touche l\'écran dès qu\'il change de couleur', 0xFFFFF3B0),
  digits('Mémoire des chiffres', 'Retiens une suite de chiffres de plus en plus longue', 0xFFE6DCFF);

  const FocusExercise(this.nameFr, this.benefitFr, this.color);
  final String nameFr;
  final String benefitFr;
  final int color;
  String get name => tr(nameFr);
  String get benefit => tr(benefitFr);
}

/// Moyenne des temps de réaction valides (ms), sans les essais ratés.
int? reactionAverage(List<int?> trials) {
  final ok = trials.whereType<int>().toList();
  if (ok.isEmpty) return null;
  return (ok.reduce((a, b) => a + b) / ok.length).round();
}

/// Appréciation d'un temps de réaction moyen.
String reactionVerdict(int ms) => ms < 250
    ? tr('Excellent, réflexes très vifs')
    : ms < 320
        ? tr('Très bien')
        : ms < 420
            ? tr('Bien, dans la moyenne')
            : tr('Continue de t\'entraîner');

// ---------------- Journal (minutes et records, gardés sur l'appareil) ----------------

class MindLog extends ChangeNotifier {
  MindLog._();
  static final MindLog instance = MindLog._();

  static const _key = 'coach212_mind';

  /// Secondes de pratique par jour (aaaa-mm-jj).
  final Map<String, int> secondsByDay = {};
  int sessions = 0;
  int? bestReactionMs;
  int bestDigits = 0;
  bool loaded = false;

  /// « Recommencer à zéro » : minutes, séries et records effacés de l'appareil.
  Future<void> clearAll() async {
    secondsByDay.clear();
    sessions = 0;
    bestReactionMs = null;
    bestDigits = 0;
    loaded = true;
    await (await SharedPreferences.getInstance()).remove(_key);
    notifyListeners();
  }

  Future<void> load() async {
    if (loaded) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw != null) _read(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  void _read(Map<String, dynamic> j) {
    secondsByDay
      ..clear()
      ..addAll(((j['days'] as Map?) ?? {}).map((k, v) => MapEntry(k as String, (v as num).toInt())));
    sessions = (j['sessions'] as num?)?.toInt() ?? 0;
    bestReactionMs = (j['reaction'] as num?)?.toInt();
    bestDigits = (j['digits'] as num?)?.toInt() ?? 0;
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      // On garde 120 jours au plus.
      final keys = secondsByDay.keys.toList()..sort();
      for (final k in keys.take((keys.length - 120).clamp(0, keys.length))) {
        secondsByDay.remove(k);
      }
      await (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({'days': secondsByDay, 'sessions': sessions, if (bestReactionMs != null) 'reaction': bestReactionMs, 'digits': bestDigits}),
      );
    } catch (_) {}
  }

  static String dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Ajoute une pratique (au moins 20 secondes pour compter).
  Future<void> addPractice(int seconds, {DateTime? at}) async {
    if (seconds < 20) return;
    final k = dayKey(at ?? DateTime.now());
    secondsByDay[k] = (secondsByDay[k] ?? 0) + seconds;
    sessions++;
    await _save();
  }

  /// Nouveau record de réaction ? (plus petit = mieux)
  Future<bool> addReaction(int ms) async {
    final better = bestReactionMs == null || ms < bestReactionMs!;
    if (better) {
      bestReactionMs = ms;
      await _save();
    }
    return better;
  }

  Future<bool> addDigits(int length) async {
    final better = length > bestDigits;
    if (better) {
      bestDigits = length;
      await _save();
    }
    return better;
  }

  int minutesOn(DateTime d) => ((secondsByDay[dayKey(d)] ?? 0) / 60).round();

  int get totalMinutes => (secondsByDay.values.fold(0, (a, b) => a + b) / 60).round();

  /// Jours d'affilée avec une pratique (aujourd'hui compte s'il est fait, sinon depuis hier).
  int streak({DateTime? today}) {
    var d = today ?? DateTime.now();
    d = DateTime(d.year, d.month, d.day);
    if (!secondsByDay.containsKey(dayKey(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (secondsByDay.containsKey(dayKey(d))) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  /// Minutes des 7 derniers jours (du plus ancien à aujourd'hui).
  List<int> lastWeek({DateTime? today}) {
    final t = today ?? DateTime.now();
    return [for (var i = 6; i >= 0; i--) minutesOn(DateTime(t.year, t.month, t.day - i))];
  }

  @visibleForTesting
  void reset() {
    secondsByDay.clear();
    sessions = 0;
    bestReactionMs = null;
    bestDigits = 0;
    loaded = false;
  }
}
