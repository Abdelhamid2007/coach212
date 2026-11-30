// Bibliothèque d'exercices et génération de programmes selon l'objectif, le niveau et le matériel.
import 'models.dart';

enum Muscle { pectoraux, dos, epaules, biceps, triceps, quadriceps, ischios, fessiers, mollets, abdos, cardio, corpsEntier }

class Exercise {
  const Exercise(this.id, this.name, this.muscle, this.equipment, {this.compound = false, this.howTo = ''});
  final String id;
  final String name;
  final Muscle muscle;
  /// Matériel nécessaire (un seul suffit). Vide = poids du corps.
  final Set<Equipment> equipment;
  final bool compound;
  final String howTo;

  bool availableWith(Set<Equipment> eq) =>
      equipment.isEmpty || equipment.any(eq.contains) || eq.contains(Equipment.salleComplete) && !equipment.contains(Equipment.elastiques);
}

const _gym = {Equipment.salleComplete};
const _db = {Equipment.halteres, Equipment.salleComplete};

const exercises = <Exercise>[
  // Pectoraux
  Exercise('pompes', 'Pompes', Muscle.pectoraux, {}, compound: true, howTo: 'Corps gainé, poitrine jusqu\'au sol.'),
  Exercise('pompes_inclinees', 'Pompes mains surélevées', Muscle.pectoraux, {}, compound: true),
  Exercise('dc_barre', 'Développé couché barre', Muscle.pectoraux, _gym, compound: true),
  Exercise('dc_halteres', 'Développé couché haltères', Muscle.pectoraux, {Equipment.halteres, Equipment.banc, Equipment.salleComplete}, compound: true),
  Exercise('di_halteres', 'Développé incliné haltères', Muscle.pectoraux, _db, compound: true),
  Exercise('ecarte_poulie', 'Écarté à la poulie', Muscle.pectoraux, _gym),
  // Dos
  Exercise('tractions', 'Tractions', Muscle.dos, {Equipment.barreTraction, Equipment.salleComplete}, compound: true),
  Exercise('tirage_vertical', 'Tirage vertical', Muscle.dos, _gym, compound: true),
  Exercise('rowing_halteres', 'Rowing haltère un bras', Muscle.dos, _db, compound: true),
  Exercise('rowing_barre', 'Rowing barre', Muscle.dos, _gym, compound: true),
  Exercise('tirage_elastique', 'Tirage horizontal à l\'élastique', Muscle.dos, {Equipment.elastiques}, compound: true),
  Exercise('superman', 'Superman au sol', Muscle.dos, {}),
  Exercise('rowing_serviette', 'Rowing inversé sous une table', Muscle.dos, {}, compound: true),
  // Épaules
  Exercise('dm_halteres', 'Développé militaire haltères', Muscle.epaules, _db, compound: true),
  Exercise('elevations_lat', 'Élévations latérales', Muscle.epaules, {Equipment.halteres, Equipment.elastiques, Equipment.salleComplete}),
  Exercise('pike_pushup', 'Pompes piquées (pike push-up)', Muscle.epaules, {}, compound: true),
  Exercise('face_pull', 'Face pull', Muscle.epaules, {Equipment.elastiques, Equipment.salleComplete}),
  // Bras
  Exercise('curl_halteres', 'Curl haltères', Muscle.biceps, {Equipment.halteres, Equipment.salleComplete}),
  Exercise('curl_elastique', 'Curl à l\'élastique', Muscle.biceps, {Equipment.elastiques}),
  Exercise('dips_banc', 'Dips entre deux chaises', Muscle.triceps, {}),
  Exercise('extension_triceps', 'Extension triceps à la poulie', Muscle.triceps, _gym),
  Exercise('pompes_serrees', 'Pompes mains serrées', Muscle.triceps, {}),
  // Jambes
  Exercise('squat', 'Squat poids du corps', Muscle.quadriceps, {}, compound: true),
  Exercise('squat_barre', 'Squat barre', Muscle.quadriceps, _gym, compound: true),
  Exercise('goblet_squat', 'Goblet squat', Muscle.quadriceps, {Equipment.halteres, Equipment.kettlebell, Equipment.salleComplete}, compound: true),
  Exercise('presse', 'Presse à cuisses', Muscle.quadriceps, _gym, compound: true),
  Exercise('fentes', 'Fentes alternées', Muscle.quadriceps, {}, compound: true),
  Exercise('bulgare', 'Squat bulgare', Muscle.quadriceps, {}, compound: true),
  Exercise('sdt_roumain', 'Soulevé de terre roumain', Muscle.ischios, {Equipment.halteres, Equipment.kettlebell, Equipment.salleComplete}, compound: true),
  Exercise('leg_curl', 'Leg curl', Muscle.ischios, _gym),
  Exercise('pont_fessier', 'Pont fessier', Muscle.fessiers, {}),
  Exercise('hip_thrust', 'Hip thrust', Muscle.fessiers, {Equipment.banc, Equipment.halteres, Equipment.salleComplete}, compound: true),
  Exercise('kb_swing', 'Kettlebell swing', Muscle.fessiers, {Equipment.kettlebell}, compound: true),
  Exercise('mollets', 'Mollets debout', Muscle.mollets, {}),
  // Abdos
  Exercise('gainage', 'Gainage (planche)', Muscle.abdos, {}, howTo: 'Tenir en secondes au lieu de répétitions.'),
  Exercise('crunch', 'Crunch', Muscle.abdos, {}),
  Exercise('releve_jambes', 'Relevés de jambes', Muscle.abdos, {}),
  Exercise('dead_bug', 'Dead bug', Muscle.abdos, {}),
  // Cardio
  Exercise('marche_rapide', 'Marche rapide', Muscle.cardio, {}),
  Exercise('jumping_jacks', 'Jumping jacks', Muscle.cardio, {}),
  Exercise('burpees', 'Burpees', Muscle.corpsEntier, {}, compound: true),
  Exercise('mountain_climbers', 'Mountain climbers', Muscle.cardio, {}),
  Exercise('velo', 'Vélo / elliptique', Muscle.cardio, _gym),
  Exercise('tapis', 'Tapis de course (inclinaison)', Muscle.cardio, _gym),
];

/// Vidéo YouTube de démonstration par défaut de chaque exercice (identifiant de 11 caractères).
/// La vidéo choisie par le coach dans le programme reste prioritaire.
/// Vérifiées chaque semaine par .github/workflows/videos.yml (vidéo en ligne et intégrable).
const exerciseVideos = <String, String>{
  'pompes': '50Yr6Mm78u0',
  'pompes_inclinees': 'uy2BfYGo0os',
  'dc_barre': '3SYtuwH_eqQ',
  'dc_halteres': 'HBXn_SAlPw0',
  'di_halteres': '2pVSWJUuX3g',
  'ecarte_poulie': 'MdsqKFkgC3k',
  'tractions': 'zvPlgGeeeN0',
  'tirage_vertical': 'aXbVHcFYiL0',
  'rowing_halteres': '6eqgQl9tyFw',
  'rowing_barre': 'ogca9EFIOes',
  'tirage_elastique': 'iHk47Ot8WL4',
  'superman': 'w0E3J_sGA0E',
  'rowing_serviette': '5i7zfFO9RH4',
  'dm_halteres': '_axdCY5FFAs',
  'elevations_lat': 'phPRurX-roQ',
  'pike_pushup': 'bFAeJ662S3c',
  'face_pull': 'JiMQk5X9-q8',
  'curl_halteres': '8wvflicHXXw',
  'curl_elastique': 'L2QhFSJ-Jb4',
  'dips_banc': 'R7ZA9QckpM4',
  'extension_triceps': 'T0V3FZkPIow',
  'pompes_serrees': '5QH97LnIXgo',
  'squat': 'EMfbjJWIllU',
  'squat_barre': 'E4UDinUvGp8',
  'goblet_squat': 'mKREc_xl_j8',
  'presse': 'rAyf09C6rkQ',
  'fentes': 'cPsUg1IbC-o',
  'bulgare': 'z0meGj_UsPM',
  'sdt_roumain': 'Iy3J5_qzUdo',
  'leg_curl': 'KXp8tO341Tc',
  'pont_fessier': '9Wma4mC8wpw',
  'hip_thrust': 'qlgV5d3tE70',
  'kb_swing': 'RkcZ1BzYl_M',
  'mollets': 'jevKoGaDpLQ',
  'gainage': 'hoPwUu8vvvw',
  'crunch': 'LEb7Juw9tMo',
  'releve_jambes': 'NyHJP_vlIkg',
  'dead_bug': 'zJMNbNYYrsY',
  'marche_rapide': 'xn_eqM2bJbs',
  'jumping_jacks': '9iEXXCgbAJQ',
  'burpees': 'pUlEXvanmA4',
  'mountain_climbers': 'UNBiOYnQLRo',
  'velo': 'lVB0JbGb7qc',
  'tapis': 'GyCVtVqTAbA',
};

final exerciseById = {for (final e in exercises) e.id: e};

class ProgramExercise {
  ProgramExercise(this.exerciseId, this.sets, this.reps, this.restSec, {this.note = '', this.videoUrl = ''});
  final String exerciseId;
  int sets;
  String reps; // "8-12", "30 s", "20 min"
  int restSec;
  String note;
  /// Vidéo choisie par le coach (lien YouTube). Vide = recherche YouTube automatique.
  String videoUrl;
  Exercise get exercise => exerciseById[exerciseId]!;

  /// Vidéo YouTube à lire dans l'app : celle du coach, sinon la vidéo par défaut de l'exercice.
  String? get youtubeId => youtubeVideoId(videoUrl) ?? exerciseVideos[exerciseId];

  /// Lien à ouvrir hors de l'app (lien non YouTube du coach, ou à défaut une recherche YouTube).
  Uri get videoUri => parseVideoUrl(videoUrl) ?? youtubeSearchUri(exercise);

  Map<String, dynamic> toJson() =>
      {'exerciseId': exerciseId, 'sets': sets, 'reps': reps, 'restSec': restSec, 'note': note, if (videoUrl.isNotEmpty) 'videoUrl': videoUrl};
  factory ProgramExercise.fromJson(Map<String, dynamic> j) => ProgramExercise(
        j['exerciseId'] as String, (j['sets'] as num).toInt(), j['reps'] as String, (j['restSec'] as num).toInt(),
        note: j['note'] as String? ?? '', videoUrl: j['videoUrl'] as String? ?? '');
}

/// Recherche YouTube de l'exercice (en français, centrée sur la technique).
Uri youtubeSearchUri(Exercise e) =>
    Uri.https('www.youtube.com', '/results', {'search_query': '${e.name} exercice bonne exécution'});

/// Identifiant d'une vidéo YouTube (11 caractères) tiré d'un lien, ou null si ce n'est pas une vidéo YouTube.
/// Accepte youtu.be/ID, youtube.com/watch?v=ID, /shorts/ID, /embed/ID, /live/ID (www., m., music.).
String? youtubeVideoId(String raw) {
  final u = parseVideoUrl(raw);
  if (u == null) return null;
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|music)\.'), '');
  String? id;
  if (host == 'youtu.be') {
    id = u.pathSegments.isEmpty ? null : u.pathSegments.first;
  } else if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
    final seg = u.pathSegments;
    if (seg.length == 1 && seg.first == 'watch') {
      id = u.queryParameters['v'];
    } else if (seg.length >= 2 && const {'shorts', 'embed', 'live', 'v'}.contains(seg.first)) {
      id = seg[1];
    }
  }
  return id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
}

/// Lien vidéo valide (http/https avec un domaine), ou null. Ajoute https:// s'il manque.
Uri? parseVideoUrl(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null || (u.scheme != 'https' && u.scheme != 'http') || !u.host.contains('.')) return null;
  return u;
}

class Workout {
  Workout(this.name, this.exercises);
  String name;
  List<ProgramExercise> exercises;
  Map<String, dynamic> toJson() => {'name': name, 'exercises': exercises.map((e) => e.toJson()).toList()};
  factory Workout.fromJson(Map<String, dynamic> j) => Workout(
        j['name'] as String,
        (j['exercises'] as List).map((e) => ProgramExercise.fromJson(e as Map<String, dynamic>)).where((e) => exerciseById.containsKey(e.exerciseId)).toList());
}

class Program {
  Program(this.name, this.workouts, {this.notes = ''});
  String name;
  List<Workout> workouts;
  String notes;
  Map<String, dynamic> toJson() => {'name': name, 'workouts': workouts.map((w) => w.toJson()).toList(), 'notes': notes};
  factory Program.fromJson(Map<String, dynamic> j) => Program(
        j['name'] as String, (j['workouts'] as List).map((w) => Workout.fromJson(w as Map<String, dynamic>)).toList(),
        notes: j['notes'] as String? ?? '');
}

({int sets, String reps, int rest}) _scheme(Goal g, Level l, bool compound) {
  final extra = l == Level.avance ? 1 : 0;
  return switch (g) {
    Goal.force => compound ? (sets: 4 + extra, reps: '3-5', rest: 180) : (sets: 3, reps: '6-8', rest: 120),
    Goal.priseMuscle || Goal.prisePoids || Goal.recomposition => (sets: 3 + extra, reps: compound ? '6-10' : '10-15', rest: compound ? 120 : 75),
    Goal.perteGras || Goal.seche => (sets: 3 + extra, reps: compound ? '8-12' : '12-15', rest: 75),
    Goal.endurance => (sets: 3, reps: '15-20', rest: 45),
    Goal.reprise => (sets: 2, reps: '10-12', rest: 90),
    Goal.maintien || Goal.sante => (sets: 3, reps: '8-12', rest: 90),
  };
}

Exercise? _pick(Muscle m, Set<Equipment> eq, {bool compound = true, Set<String> avoid = const {}}) {
  final options = exercises.where((e) => e.muscle == m && e.availableWith(eq) && !avoid.contains(e.id)).toList();
  options.sort((a, b) {
    // On préfère le matériel le plus « lourd » disponible, puis les polyarticulaires.
    int score(Exercise e) => (e.equipment.isEmpty ? 0 : 2) + (e.compound == compound ? 1 : 0);
    return score(b) - score(a);
  });
  return options.isEmpty ? null : options.first;
}

/// Exercice de remplacement pour un muscle avec le matériel disponible (modèles de programmes).
Exercise? pickExercise(Muscle m, Set<Equipment> eq, {bool compound = true, Set<String> avoid = const {}}) =>
    _pick(m, eq, compound: compound, avoid: avoid);

/// Matériel réellement disponible pour le client (salle = salle complète).
Set<Equipment> clientEquipment(Profile p) => {...p.equipment, if (p.place == TrainingPlace.salle) Equipment.salleComplete};

/// Génère un programme hebdomadaire. Le coach peut ensuite le modifier.
Program generateProgram(Profile p) {
  final eq = clientEquipment(p);
  final days = p.trainingDaysPerWeek.clamp(1, 6);
  final List<(String, List<Muscle>)> split;
  if (days <= 3) {
    split = [
      for (var i = 0; i < days; i++)
        ('Corps entier ${String.fromCharCode(65 + i)}', i.isEven
            ? [Muscle.quadriceps, Muscle.pectoraux, Muscle.dos, Muscle.epaules, Muscle.ischios, Muscle.abdos]
            : [Muscle.fessiers, Muscle.dos, Muscle.pectoraux, Muscle.quadriceps, Muscle.biceps, Muscle.triceps, Muscle.abdos]),
    ];
  } else if (days == 4) {
    split = [
      ('Haut du corps A', [Muscle.pectoraux, Muscle.dos, Muscle.epaules, Muscle.biceps, Muscle.triceps]),
      ('Bas du corps A', [Muscle.quadriceps, Muscle.ischios, Muscle.fessiers, Muscle.mollets, Muscle.abdos]),
      ('Haut du corps B', [Muscle.dos, Muscle.pectoraux, Muscle.epaules, Muscle.triceps, Muscle.biceps]),
      ('Bas du corps B', [Muscle.fessiers, Muscle.quadriceps, Muscle.ischios, Muscle.abdos]),
    ];
  } else {
    split = [
      ('Poussée', [Muscle.pectoraux, Muscle.epaules, Muscle.triceps, Muscle.pectoraux]),
      ('Tirage', [Muscle.dos, Muscle.dos, Muscle.biceps, Muscle.epaules]),
      ('Jambes', [Muscle.quadriceps, Muscle.ischios, Muscle.fessiers, Muscle.mollets, Muscle.abdos]),
      ('Haut du corps', [Muscle.pectoraux, Muscle.dos, Muscle.epaules, Muscle.biceps, Muscle.triceps]),
      ('Bas du corps', [Muscle.fessiers, Muscle.quadriceps, Muscle.ischios, Muscle.abdos]),
      ('Cardio et gainage', [Muscle.cardio, Muscle.abdos, Muscle.corpsEntier]),
    ].take(days).toList();
  }

  final workouts = <Workout>[];
  for (final (name, muscles) in split) {
    final used = <String>{};
    final list = <ProgramExercise>[];
    for (var i = 0; i < muscles.length; i++) {
      final ex = _pick(muscles[i], eq, compound: i < 3, avoid: used);
      if (ex == null) continue;
      used.add(ex.id);
      final s = _scheme(p.goal, p.level, ex.compound);
      final reps = ex.id == 'gainage' ? '30-45 s' : (ex.muscle == Muscle.cardio ? '10 min' : s.reps);
      list.add(ProgramExercise(ex.id, ex.muscle == Muscle.cardio ? 1 : s.sets, reps, s.rest));
    }
    if (p.goal == Goal.perteGras || p.goal == Goal.seche || p.goal == Goal.endurance) {
      list.add(ProgramExercise(eq.contains(Equipment.salleComplete) ? 'tapis' : 'marche_rapide', 1, '20 min', 0, note: 'Cardio modéré en fin de séance'));
    }
    workouts.add(Workout(name, list));
  }
  final notes = [
    if (p.level == Level.debutant) 'Débutant : garder 2 répétitions en réserve, apprendre la technique.',
    if (p.goal == Goal.reprise) 'Reprise : intensité basse, augmenter progressivement. Avis médical si blessure.',
    if (p.injuries.trim().isNotEmpty) 'Blessures signalées : ${p.injuries}. Le coach doit vérifier les exercices.',
  ].join('\n');
  return Program('Programme ${p.goal.label.toLowerCase()} · $days j/sem.', workouts, notes: notes);
}

/// Adapte une séance au jour : jeûne = volume réduit d'environ 30 %, pas de séries lourdes.
Workout adaptWorkoutForDay(Workout w, DayContext day) {
  if (!day.fasting) return w;
  return Workout('${w.name} (adaptée jeûne)', [
    for (final e in w.exercises)
      ProgramExercise(e.exerciseId, e.sets > 2 ? e.sets - 1 : e.sets, e.reps == '3-5' ? '6-8' : e.reps, e.restSec + 30,
          note: 'Jeûne : intensité modérée${e.note.isEmpty ? '' : ' · ${e.note}'}', videoUrl: e.videoUrl),
  ]);
}

/// 1RM estimé (Epley).
double estimated1RM(double weight, int reps) => reps <= 1 ? weight : weight * (1 + reps / 30);
