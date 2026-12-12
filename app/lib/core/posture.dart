// Rubrique « Posture » de l'onglet Séance : programmes courts pour corriger le dos voûté, les épaules
// en avant, la tête en avant et le bassin basculé, suivis avec le même mode séance que la musculation.
// Les séances de posture sont notées dans le journal du jour (`posture`), à part des séances du programme :
// elles ne cochent pas la séance du jour et ne changent pas la rotation du programme.
import 'package:coach212/l10n/l10n.dart';

import 'lifestyle.dart';
import 'models.dart';
import 'training.dart';

class PostureProgram {
  const PostureProgram(this.id, this.titleFr, this.problemFr, this.goalFr, this.exercises);
  final String id;
  final String titleFr;
  String get title => tr(titleFr);
  /// Ce que le client remarque (« Haut du dos arrondi… »).
  final String problemFr;
  String get problem => tr(problemFr);
  /// Ce que fait le programme.
  final String goalFr;
  String get goal => tr(goalFr);
  final List<(String id, int sets, String reps, int rest, String note)> exercises;

  /// Séance à suivre dans le mode séance (nouvelle liste à chaque fois : le client peut remplacer un exercice).
  Workout get workout => Workout(postureWorkoutName(this), [
        for (final (id, sets, reps, rest, note) in exercises) ProgramExercise(id, sets, reps, rest, note: note),
      ]);

  /// Durée estimée en minutes (séries en temps ou ~4 s par répétition, plus les repos).
  int get minutes => estimatedMinutes(workout.exercises);
}

const _side = 'Un côté puis l\'autre';

const posturePrograms = <PostureProgram>[
  PostureProgram('dos_voute', 'Dos voûté', 'Haut du dos arrondi, tu te tiens penché vers l\'avant.',
      'Assouplir le haut du dos et renforcer les muscles qui le redressent.', [
    ('cercles_bras', 1, '30 s', 0, 'Échauffement'),
    ('chat_vache', 2, '8', 20, ''),
    ('chien_tete_bas', 2, '30 s', 20, 'Pousse le sol, dos long'),
    ('ytw_sol', 2, '6', 45, ''),
    ('superman', 2, '10', 45, 'Regard vers le sol, nuque longue'),
    ('posture_enfant', 1, '45 s', 0, 'Retour au calme'),
  ]),
  PostureProgram('epaules_avant', 'Épaules en avant', 'Épaules enroulées vers l\'avant, poitrine fermée.',
      'Ouvrir la poitrine et renforcer le haut du dos pour ramener les épaules.', [
    ('cercles_bras', 1, '30 s', 0, 'Échauffement'),
    ('planche_inversee', 2, '20 s', 30, 'Poitrine ouverte, omoplates serrées'),
    ('serrer_omoplates', 2, '10', 30, ''),
    ('anges_mur', 2, '10', 45, ''),
    ('livre_ouvert', 2, '8', 20, _side),
    ('ytw_sol', 2, '6', 45, ''),
  ]),
  PostureProgram('tete_avant', 'Tête en avant', 'La tête avance devant les épaules (téléphone, écran).',
      'Ramener la tête au-dessus des épaules et soulager la nuque.', [
    ('menton_rentre', 3, '10', 30, ''),
    ('nuque_isometrique', 3, '10 s', 20, ''),
    ('etirement_trapezes', 2, '30 s', 10, _side),
    ('serrer_omoplates', 2, '10', 30, ''),
    ('anges_mur', 2, '10', 45, ''),
  ]),
  PostureProgram('bassin', 'Bassin basculé', 'Bas du dos très creusé, ventre poussé en avant.',
      'Étirer l\'avant des hanches, renforcer fessiers et abdos profonds pour remettre le bassin droit.', [
    ('bascule_bassin', 2, '12', 30, ''),
    ('etirement_psoas', 2, '30 s', 15, _side),
    ('pont_fessier', 3, '12', 45, 'Serre les fessiers en haut, sans creuser le dos'),
    ('dead_bug', 2, '10', 45, 'Bas du dos plaqué au sol'),
    ('coquillage', 2, '12', 30, _side),
    ('etirement_ischios', 2, '30 s', 10, _side),
  ]),
  PostureProgram('bureau', 'Pause bureau', 'Assis de longues heures : nuque raide, dos rond, hanches fermées.',
      'Une routine courte qui remet tout en place, à faire même en tenue de travail.', [
    ('menton_rentre', 2, '10', 20, ''),
    ('serrer_omoplates', 2, '10', 20, ''),
    ('chien_tete_bas', 1, '30 s', 0, ''),
    ('chat_vache', 1, '8', 0, ''),
    ('etirement_psoas', 2, '30 s', 10, _side),
    ('gainage_lateral', 2, '20 s', 30, _side),
    ('bird_dog', 2, '8', 30, ''),
  ]),
];

final postureProgramById = {for (final p in posturePrograms) p.id: p};

/// Nom de la séance (affiché dans le mode séance et en fin de séance).
String postureWorkoutName(PostureProgram p) => 'Posture : ${p.titleFr}';

/// Durée estimée d'une liste d'exercices, en minutes (au moins 1).
int estimatedMinutes(List<ProgramExercise> list) {
  var sec = 0;
  for (final e in list) {
    final reps = e.duration?.inSeconds ?? (repCount(e.reps) * 4);
    sec += e.sets * reps + (e.sets - 1).clamp(0, 99) * e.restSec + 15; // 15 s pour se placer
  }
  return (sec / 60).ceil().clamp(1, 999);
}

/// Nombre de répétitions visé (« 8-12 » → 8), 10 par défaut.
int repCount(String reps) => int.tryParse(RegExp(r'\d+').firstMatch(reps)?.group(0) ?? '') ?? 10;

/// Programme conseillé selon le profil : pause bureau si le client travaille assis, sinon dos voûté.
String suggestedPosture(Profile? p) => p?.lifestyle?.workType == WorkType.assis ? 'bureau' : 'dos_voute';

/// Une séance de posture notée dans le journal du jour.
class PostureEntry {
  const PostureEntry(this.date, this.program, this.minutes, this.sets);
  final String date;
  final String program;
  final int minutes;
  final int sets;

  Map<String, dynamic> toJson() => {'program': program, 'min': minutes, 'sets': sets};
}

/// Séances de posture d'une journée (journal du jour, clé `posture`).
List<PostureEntry> postureEntriesOf(String date, Map<String, dynamic> log) => [
      for (final e in (log['posture'] as List? ?? const []))
        if (e is Map && e['program'] is String)
          PostureEntry(date, e['program'] as String, (e['min'] as num?)?.toInt() ?? 0, (e['sets'] as num?)?.toInt() ?? 0),
    ];

/// Toutes les séances de posture, de la plus ancienne à la plus récente.
List<PostureEntry> postureHistory(Map<String, Map<String, dynamic>> dayLogs) {
  final dates = dayLogs.keys.toList()..sort();
  return [for (final d in dates) ...postureEntriesOf(d, dayLogs[d]!)];
}

/// Bilan affiché en haut de la rubrique : séances sur les 7 derniers jours (aujourd'hui compris) et minutes.
({int sessions, int minutes, int days}) postureWeek(Map<String, Map<String, dynamic>> dayLogs, DateTime today) {
  final from = isoDate(today.subtract(const Duration(days: 6)));
  final to = isoDate(today);
  final week = postureHistory(dayLogs).where((e) => e.date.compareTo(from) >= 0 && e.date.compareTo(to) <= 0).toList();
  return (sessions: week.length, minutes: week.fold(0, (n, e) => n + e.minutes), days: week.map((e) => e.date).toSet().length);
}

/// Dernière date où le programme a été fait, null s'il ne l'a jamais été.
String? lastPostureDate(Map<String, Map<String, dynamic>> dayLogs, String program) =>
    postureHistory(dayLogs).where((e) => e.program == program).lastOrNull?.date;

/// Mot de fin d'une séance de posture.
String postureNote(int setsDone, int setsPlanned) {
  if (setsDone == 0) return tr('Aucune série cochée. Même 5 minutes comptent : reviens quand tu veux.');
  if (setsDone >= setsPlanned * 0.9) {
    return tr('Séance de posture complète, bravo ! Fais-la 3 à 5 fois par semaine : les effets se voient en 4 à 6 semaines.');
  }
  return tr('Bien joué : $setsDone séries sur $setsPlanned. La régularité compte plus que la durée.');
}
