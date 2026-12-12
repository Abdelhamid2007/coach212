// Bibliothèque d'exercices et génération de programmes selon l'objectif, le niveau et le matériel.
import 'package:coach212/l10n/l10n.dart';
import 'exercise_shorts.dart';
import 'lifestyle.dart';
import 'models.dart';

export 'exercise_shorts.dart' show exerciseShorts;

/// [posture] : exercices de la rubrique Posture (mobilité, étirements, renforcement postural), jamais placés dans les séances générées.
enum Muscle { pectoraux, dos, epaules, biceps, triceps, quadriceps, ischios, fessiers, mollets, abdos, cardio, corpsEntier, posture }

class Exercise {
  const Exercise(this.id, this.nameFr, this.muscle, this.equipment, {this.compound = false, String howTo = ''}) : howToFr = howTo;
  final String id;
  final String nameFr;
  String get name => tr(nameFr);
  final Muscle muscle;
  /// Matériel nécessaire (un seul suffit). Vide = poids du corps.
  final Set<Equipment> equipment;
  final bool compound;
  final String howToFr;
  String get howTo => tr(howToFr);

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
  Exercise('bird_dog', 'Bird dog', Muscle.dos, {}, howTo: 'À quatre pattes, bras et jambe opposés tendus, dos plat.'),
  Exercise('rowing_serviette', 'Rowing inversé sous une table', Muscle.dos, {}, compound: true),
  // Épaules
  Exercise('dm_halteres', 'Développé militaire haltères', Muscle.epaules, _db, compound: true),
  Exercise('elevations_lat', 'Élévations latérales', Muscle.epaules, {Equipment.halteres, Equipment.elastiques, Equipment.salleComplete}),
  Exercise('pike_pushup', 'Pompes piquées (pike push-up)', Muscle.epaules, {}, compound: true),
  Exercise('face_pull', 'Face pull', Muscle.epaules, {Equipment.elastiques, Equipment.salleComplete}),
  Exercise('elevations_lat_poulie', 'Élévations latérales à la poulie', Muscle.epaules, _gym),
  Exercise('oiseau', 'Oiseau (buste penché)', Muscle.epaules, _db, howTo: 'Buste penché, bras écartés sur les côtés, coudes légèrement fléchis.'),
  // Bras
  Exercise('curl_halteres', 'Curl haltères', Muscle.biceps, {Equipment.halteres, Equipment.salleComplete}),
  Exercise('curl_elastique', 'Curl à l\'élastique', Muscle.biceps, {Equipment.elastiques}),
  Exercise('curl_barre', 'Curl barre', Muscle.biceps, _gym),
  Exercise('curl_serviette', 'Curl à la serviette', Muscle.biceps, {}, howTo: 'Serviette sous un pied, tirer fort avec les bras pendant que la jambe résiste.'),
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
  Exercise('leg_curl_glisse', 'Leg curl glissé au sol', Muscle.ischios, {}, howTo: 'Sur le dos, talons sur une serviette, bassin levé : ramener les talons vers les fesses.'),
  Exercise('sdt_une_jambe', 'Soulevé de terre sur une jambe', Muscle.ischios, {}, howTo: 'Dos plat, pencher le buste en tendant la jambe arrière.'),
  Exercise('pont_fessier', 'Pont fessier', Muscle.fessiers, {}),
  Exercise('pont_fessier_unilateral', 'Pont fessier sur une jambe', Muscle.fessiers, {}),
  Exercise('hip_thrust', 'Hip thrust', Muscle.fessiers, {Equipment.banc, Equipment.halteres, Equipment.salleComplete}, compound: true),
  Exercise('kb_swing', 'Kettlebell swing', Muscle.fessiers, {Equipment.kettlebell}, compound: true),
  Exercise('mollets', 'Mollets debout', Muscle.mollets, {}),
  Exercise('mollets_unilateral', 'Mollets sur une jambe (marche)', Muscle.mollets, {}, howTo: 'Avant du pied sur une marche, descendre le talon puis monter haut.'),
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
  // Posture (rubrique « Posture » de l'onglet Séance, voir posture.dart)
  Exercise('menton_rentre', 'Rentrer le menton (chin tuck)', Muscle.posture, {},
      howTo: 'Dos et tête contre un mur, regard droit : recule la tête sans la pencher (double menton), tiens 5 s, relâche.'),
  Exercise('nuque_isometrique', 'Nuque contre les mains (isométrique)', Muscle.posture, {},
      howTo: 'Assis droit, mains derrière la tête : pousse la tête en arrière contre les mains sans bouger, menton rentré.'),
  Exercise('etirement_trapezes', 'Étirement du haut des trapèzes', Muscle.posture, {},
      howTo: 'Assis, une main tient la chaise : penche l\'oreille opposée vers l\'épaule, menton légèrement rentré.'),
  Exercise('anges_mur', 'Anges au mur (wall angels)', Muscle.posture, {},
      howTo: 'Dos, tête et bras contre le mur, coudes à 90° : monte et descends les bras sans décoller le bas du dos.'),
  Exercise('ytw_sol', 'Y-T-W allongé sur le ventre', Muscle.posture, {},
      howTo: 'Sur le ventre, front sur une serviette : lève les bras en Y, puis en T, puis en W en serrant les omoplates, 2 s en haut.'),
  Exercise('serrer_omoplates', 'Serrer les omoplates', Muscle.posture, {},
      howTo: 'Assis ou debout bien droit : tire les omoplates en arrière et vers le bas, tiens 5 s, sans hausser les épaules.'),
  Exercise('planche_inversee', 'Planche inversée', Muscle.posture, {},
      howTo: 'Assis, mains au sol derrière les hanches, doigts vers les pieds : monte le bassin, ouvre la poitrine et serre les omoplates.'),
  Exercise('chien_tete_bas', 'Chien tête en bas', Muscle.posture, {},
      howTo: 'Mains et pieds au sol, bassin haut : pousse le sol, allonge le dos et laisse la tête entre les bras.'),
  Exercise('livre_ouvert', 'Livre ouvert (rotation du haut du dos)', Muscle.posture, {},
      howTo: 'Couché sur le côté, genoux pliés : ouvre le bras du dessus vers l\'arrière en suivant la main du regard.'),
  Exercise('chat_vache', 'Chat-vache', Muscle.posture, {},
      howTo: 'À quatre pattes : arrondis le dos en rentrant le menton, puis creuse-le en regardant devant, lentement, avec la respiration.'),
  Exercise('posture_enfant', 'Posture de l\'enfant', Muscle.posture, {},
      howTo: 'À genoux, fesses sur les talons : allonge les bras devant toi, front au sol, et respire dans le dos.'),
  Exercise('etirement_psoas', 'Étirement des fléchisseurs de hanche', Muscle.posture, {},
      howTo: 'Un genou au sol, l\'autre pied devant : serre la fesse du côté du genou au sol et avance le bassin, buste droit.'),
  Exercise('bascule_bassin', 'Bascule du bassin au sol', Muscle.posture, {},
      howTo: 'Sur le dos, genoux pliés : plaque le bas du dos au sol en rentrant le ventre, tiens 3 s, relâche.'),
  Exercise('etirement_ischios', 'Étirement des ischio-jambiers', Muscle.posture, {},
      howTo: 'Sur le dos, une serviette sous le pied : monte la jambe tendue jusqu\'à sentir l\'arrière de la cuisse.'),
  Exercise('coquillage', 'Coquillage (clamshell)', Muscle.posture, {},
      howTo: 'Couché sur le côté, genoux pliés, pieds joints : ouvre le genou du dessus sans bouger le bassin.'),
  Exercise('gainage_lateral', 'Gainage latéral', Muscle.posture, {},
      howTo: 'Sur un avant-bras, corps aligné de la tête aux pieds : tiens sans laisser tomber la hanche.'),
  Exercise('cercles_bras', 'Cercles de bras', Muscle.posture, {},
      howTo: 'Bras tendus sur les côtés : petits cercles vers l\'arrière, épaules basses.'),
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

/// Exercices sans vidéo vérifiée pour l'instant (aucun Short convenable trouvé) : le bouton vidéo ouvre
/// une recherche YouTube de l'exercice. À vider en relançant le workflow « Shorts anatomiques » pour ces ids.
const exercisesAwaitingVideo = {
  'oiseau', 'leg_curl_glisse',
  // Posture : vidéos à chercher avec le workflow « Shorts anatomiques ».
  'menton_rentre', 'nuque_isometrique', 'etirement_trapezes', 'anges_mur', 'ytw_sol', 'serrer_omoplates', 'planche_inversee',
  'chien_tete_bas', 'livre_ouvert', 'chat_vache', 'posture_enfant', 'etirement_psoas', 'bascule_bassin', 'etirement_ischios',
  'coquillage', 'gainage_lateral', 'cercles_bras',
};

/// Anciens exercices retirés du catalogue, remplacés par un équivalent (programmes déjà enregistrés).
const retiredExercises = {'pike_sureleve': 'pike_pushup', 'etirement_pecs_porte': 'planche_inversee', 'extension_thoracique': 'chien_tete_bas'};

final exerciseById = {for (final e in exercises) e.id: e};

/// Durée visée d'un exercice en temps (« 30-45 s » → 30 s, « 10 min »), null pour des répétitions (« 8-12 »).
Duration? timedTarget(String reps) {
  final m = RegExp(r'^\s*(\d+)(?:\s*-\s*\d+)?\s*(s|sec|secondes?|min|minutes?)\s*$').firstMatch(reps.toLowerCase());
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  if (n <= 0) return null;
  return m.group(2)!.startsWith('min') ? Duration(minutes: n) : Duration(seconds: n);
}

class ProgramExercise {
  ProgramExercise(this.exerciseId, this.sets, this.reps, this.restSec, {this.note = '', this.videoUrl = '', this.replaces});
  final String exerciseId;
  int sets;
  String reps; // "8-12", "30 s", "20 min"
  int restSec;
  String note;
  /// Vidéo choisie par le coach (lien YouTube). Vide = recherche YouTube automatique.
  String videoUrl;
  /// Exercice du programme que le client a remplacé par celui-ci (appareil absent ou occupé), sinon null.
  final String? replaces;
  Exercise get exercise => exerciseById[exerciseId]!;
  Exercise? get replaced => replaces == null ? null : exerciseById[replaces];

  /// Durée d'une série pour un exercice en temps (gainage, échauffement, cardio, fractionné), null pour des répétitions.
  Duration? get duration => timedTarget(reps);

  /// Fractionné : plusieurs efforts en temps séparés par une récupération (cardio intense).
  bool get isInterval => duration != null && sets > 1 && restSec > 0;

  /// Vidéo YouTube à lire dans l'app : celle du coach, sinon le Short anatomique, sinon la vidéo par défaut.
  String? get youtubeId => youtubeVideoId(videoUrl) ?? exerciseShorts[exerciseId] ?? exerciseVideos[exerciseId];

  /// Vidéo verticale (Short) : lien /shorts/ du coach, ou Short anatomique par défaut.
  bool get isShortVideo {
    if (youtubeVideoId(videoUrl) != null) return isYoutubeShortUrl(videoUrl);
    return exerciseShorts.containsKey(exerciseId);
  }

  /// Lien à ouvrir hors de l'app (lien non YouTube du coach, ou à défaut une recherche YouTube).
  Uri get videoUri => parseVideoUrl(videoUrl) ?? youtubeSearchUri(exercise);

  Map<String, dynamic> toJson() =>
      {'exerciseId': exerciseId, 'sets': sets, 'reps': reps, 'restSec': restSec, 'note': note, if (videoUrl.isNotEmpty) 'videoUrl': videoUrl, if (replaces != null) 'replaces': replaces};
  factory ProgramExercise.fromJson(Map<String, dynamic> j) => ProgramExercise(
        retiredExercises[j['exerciseId']] ?? j['exerciseId'] as String, (j['sets'] as num).toInt(), j['reps'] as String, (j['restSec'] as num).toInt(),
        note: j['note'] as String? ?? '', videoUrl: j['videoUrl'] as String? ?? '', replaces: j['replaces'] as String?);
}

/// Recherche YouTube de l'exercice (en français, centrée sur la technique).
Uri youtubeSearchUri(Exercise e) =>
    Uri.https('www.youtube.com', '/results', {'search_query': tr('${e.name} exercice bonne exécution')});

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

/// Lien YouTube au format Short (youtube.com/shorts/ID).
bool isYoutubeShortUrl(String raw) {
  final u = parseVideoUrl(raw);
  return u != null && u.pathSegments.length >= 2 && u.pathSegments.first == 'shorts' && youtubeVideoId(raw) != null;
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

/// Système d'entraînement choisi par le coach pour un client.
enum TrainingSplit {
  auto('Automatique', 'Auto', 'Selon le nombre de séances par semaine : corps entier (1 à 3), haut / bas (4), poussée / tirage / jambes (5 et 6).',
      0, 'selon tes jours', '45 à 60 min'),
  fullBody('Full body (corps entier)', 'Full body', 'Tout le corps à chaque séance. Idéal quand on a peu de jours : chaque muscle travaille 2 à 3 fois par semaine.',
      3, '2 à 3 j/sem.', '60 à 75 min'),
  upperLower('Haut / bas du corps', 'Haut / bas', 'Alternance haut du corps et bas du corps. Cycle de 2 séances, en A / B à partir de 4 séances par semaine.',
      2, '4 j/sem.', '50 à 60 min'),
  ppl('Push / Pull / Legs', 'PPL', 'Poussée (pecs, épaules, triceps), tirage (dos, biceps), jambes. Cycle de 3 séances, en A / B à partir de 6 séances par semaine.',
      3, '3 ou 6 j/sem.', '45 à 60 min'),
  pplArms('Push / Pull / Legs + Bras', 'PPL + Bras', 'Poussée (pecs, épaules, triceps), tirage (dos, biceps), jambes, puis une séance bras. Cycle de 4 séances.',
      4, '4 j/sem.', '45 à 60 min'),
  broSplit('Un muscle par jour', 'Un muscle / jour', 'Pectoraux, dos, épaules, bras, jambes : un groupe musculaire par séance. Séances courtes mais plus de jours.',
      5, '5 j/sem.', '40 à 50 min');

  const TrainingSplit(this.labelFr, this.shortFr, this.descriptionFr, this.cycle, this.daysFr, this.durationFr);
  final String labelFr;
  String get label => tr(labelFr);
  final String shortFr;
  String get short => tr(shortFr);
  final String descriptionFr;
  String get description => tr(descriptionFr);
  /// Nombre de séances différentes du cycle (0 = dépend du nombre de séances par semaine).
  final int cycle;
  /// Jours d'entraînement conseillés par semaine.
  final String daysFr;
  String get days => tr(daysFr);
  /// Durée conseillée d'une séance.
  final String durationFr;
  String get duration => tr(durationFr);

  /// « 2 à 3 j/sem. · 60 à 75 min par séance ».
  String get timeLabel => tr('$days · $duration par séance');

  /// Valeur enregistrée (API, programme, profil). Inconnue ou absente = automatique.
  static TrainingSplit parse(Object? s) => values.where((v) => v.name == s).firstOrNull ?? auto;
}

/// Cardio choisi par le client dans son profil, placé dans chaque séance générée.
enum CardioChoice {
  auto('Selon mon objectif', 'Cardio modéré en fin de séance seulement si ton objectif est la perte de gras, la sèche ou l\'endurance.'),
  intense('Cardio intense', 'Échauffement de 5 min, puis fractionné (HIIT) en fin de séance : efforts courts à fond et récupération. 10 à 15 min.'),
  modere('Cardio modéré', 'Échauffement de 5 min, puis 20 à 30 min à allure régulière en fin de séance : tu peux parler sans être essoufflé.'),
  sans('Sans cardio', 'Seulement de la musculation, sans cardio dans la séance.');

  const CardioChoice(this.labelFr, this.descriptionFr);
  final String labelFr;
  String get label => tr(labelFr);
  final String descriptionFr;
  String get description => tr(descriptionFr);

  /// Valeur enregistrée dans le profil. Inconnue ou absente = selon l'objectif.
  static CardioChoice parse(Object? s) => values.where((v) => v.name == s).firstOrNull ?? auto;
}

/// Système suivi par le client : celui fixé par le coach, sinon celui choisi par le client.
TrainingSplit effectiveSplit(TrainingSplit coach, Profile p) => coach != TrainingSplit.auto ? coach : TrainingSplit.parse(p.trainingSplit);

class Program {
  Program(this.name, this.workouts, {this.notes = '', this.split});
  String name;
  List<Workout> workouts;
  String notes;
  /// Système utilisé pour générer le programme (null = programme libre ou ancien programme).
  TrainingSplit? split;
  Map<String, dynamic> toJson() =>
      {'name': name, 'workouts': workouts.map((w) => w.toJson()).toList(), 'notes': notes, if (split != null) 'split': split!.name};
  factory Program.fromJson(Map<String, dynamic> j) => Program(
        j['name'] as String, (j['workouts'] as List).map((w) => Workout.fromJson(w as Map<String, dynamic>)).toList(),
        notes: j['notes'] as String? ?? '',
        split: TrainingSplit.values.where((v) => v.name == j['split']).firstOrNull);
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

/// Matériel du jour : à la maison, seulement le matériel déclaré par le client (pas les machines de la salle).
Set<Equipment> dayEquipment(Profile p, TrainingPlace place) =>
    place == TrainingPlace.maison ? {...p.equipment.where((e) => e != Equipment.salleComplete), Equipment.aucun} : clientEquipment(p);

/// Génère un programme hebdomadaire selon le système choisi par le coach. Le coach peut ensuite le modifier.
Program generateProgram(Profile p, {TrainingSplit split = TrainingSplit.auto}) =>
    split == TrainingSplit.auto ? _generateAuto(p) : _generateSplit(p, split);

/// Un emplacement d'exercice dans une séance : un muscle, avec des exercices préférés si disponibles.
class _Slot {
  const _Slot(this.muscle, {this.compound = true, this.prefer = const [], this.only = false});
  final Muscle muscle;
  final bool compound;
  final List<String> prefer;
  /// Seulement les exercices préférés (ex. pas de développé militaire à la place d'un face pull un jour de tirage).
  final bool only;
}

const _pecs = _Slot(Muscle.pectoraux);
const _pecsIso = _Slot(Muscle.pectoraux, compound: false, prefer: ['ecarte_poulie', 'di_halteres', 'pompes_inclinees']);
const _dos = _Slot(Muscle.dos);
const _dosRow = _Slot(Muscle.dos, prefer: ['rowing_barre', 'rowing_halteres', 'tirage_elastique', 'rowing_serviette']);
const _dosIso = _Slot(Muscle.dos, compound: false);
const _epaules = _Slot(Muscle.epaules, prefer: ['dm_halteres', 'pike_pushup']);
const _lateraux = _Slot(Muscle.epaules, compound: false, prefer: ['elevations_lat'], only: true);
const _arriere = _Slot(Muscle.epaules, compound: false, prefer: ['face_pull'], only: true);
const _biceps = _Slot(Muscle.biceps, compound: false);
const _triceps = _Slot(Muscle.triceps, compound: false);
const _quadri = _Slot(Muscle.quadriceps);
const _quadriIso = _Slot(Muscle.quadriceps, prefer: ['presse', 'fentes', 'bulgare']);
const _ischios = _Slot(Muscle.ischios);
const _fessiers = _Slot(Muscle.fessiers, prefer: ['hip_thrust', 'pont_fessier']);
const _mollets = _Slot(Muscle.mollets, compound: false);
const _abdos = _Slot(Muscle.abdos, compound: false);

/// Séances de chaque système (variante A, et B quand le client s'entraîne assez souvent).
List<(String, List<_Slot>)> _splitWorkouts(TrainingSplit split, int days) {
  final push = ('Poussée', [_pecs, _epaules, _pecsIso, _lateraux, _triceps, _triceps]);
  final pushB = ('Poussée', [_pecs, _pecsIso, _epaules, _lateraux, _triceps]);
  final pull = ('Tirage', [_dos, _dosRow, _dos, _arriere, _biceps, _biceps]);
  final pullB = ('Tirage', [_dosRow, _dos, _dosIso, _arriere, _biceps]);
  final legs = ('Jambes', [_quadri, _ischios, _fessiers, _quadriIso, _mollets, _abdos]);
  final legsB = ('Jambes', [_fessiers, _quadri, _ischios, _quadriIso, _mollets, _abdos]);
  final upper = ('Haut du corps', [_pecs, _dos, _epaules, _dosRow, _biceps, _triceps]);
  final upperB = ('Haut du corps', [_dos, _pecs, _epaules, _pecsIso, _triceps, _biceps]);
  final lower = ('Bas du corps', [_quadri, _ischios, _fessiers, _mollets, _abdos]);
  final lowerB = ('Bas du corps', [_fessiers, _quadri, _ischios, _quadriIso, _abdos]);
  List<(String, List<_Slot>)> ab(List<(String, List<_Slot>)> a, List<(String, List<_Slot>)> b) =>
      [for (final w in a) ('${w.$1} A', w.$2), for (final w in b) ('${w.$1} B', w.$2)];
  return switch (split) {
    TrainingSplit.ppl => days >= 6 ? ab([push, pull, legs], [pushB, pullB, legsB]) : [push, pull, legs],
    TrainingSplit.fullBody => [
        ('Corps entier A', [_quadri, _pecs, _dos, _epaules, _ischios, _abdos]),
        ('Corps entier B', [_fessiers, _dosRow, _pecs, _quadriIso, _biceps, _triceps, _abdos]),
        if (days >= 3) ('Corps entier C', [_quadri, _dos, _pecsIso, _lateraux, _ischios, _abdos]),
      ],
    TrainingSplit.pplArms => [
        push, pull, legs,
        ('Bras', [_biceps, _triceps, _biceps, _triceps, _lateraux, _abdos]),
      ],
    TrainingSplit.upperLower => days >= 4 ? ab([upper, lower], [upperB, lowerB]) : [upper, lower],
    TrainingSplit.broSplit => [
        ('Pectoraux', [_pecs, _pecs, _pecsIso, _pecsIso, _abdos]),
        ('Dos', [_dos, _dosRow, _dos, _dosIso, _arriere]),
        ('Épaules', [_epaules, _lateraux, _arriere, _epaules, _abdos]),
        ('Bras', [_biceps, _triceps, _biceps, _triceps, _biceps, _triceps]),
        ('Jambes', [_quadri, _ischios, _fessiers, _quadriIso, _mollets, _abdos]),
      ],
    TrainingSplit.auto => const [],
  };
}

Exercise? _pickSlot(_Slot s, Set<Equipment> eq, Set<String> avoid) {
  for (final id in s.prefer) {
    final e = exerciseById[id];
    if (e != null && e.muscle == s.muscle && e.availableWith(eq) && !avoid.contains(id)) return e;
  }
  if (s.only) return null;
  return _pick(s.muscle, eq, compound: s.compound, avoid: avoid);
}

ProgramExercise _prescribe(Exercise ex, Profile p) {
  final s = _scheme(p.goal, p.level, ex.compound);
  final reps = ex.id == 'gainage' ? '30-45 s' : (ex.muscle == Muscle.cardio ? '10 min' : s.reps);
  return ProgramExercise(ex.id, ex.muscle == Muscle.cardio ? 1 : s.sets, reps, s.rest);
}

const _postureNote = 'Posture : 2 exercices courts en début de séance (dos, épaules, nuque ou bassin selon la séance).';

bool _addsCardio(Profile p) => p.goal == Goal.perteGras || p.goal == Goal.seche || p.goal == Goal.endurance;

ProgramExercise _finisher(Set<Equipment> eq) =>
    ProgramExercise(eq.contains(Equipment.salleComplete) ? 'tapis' : 'marche_rapide', 1, '20 min', 0, note: 'Cardio modéré en fin de séance');

/// Cardio réellement programmé : le choix du client, sauf le fractionné pendant une grossesse ou une reprise (remplacé par du modéré).
CardioChoice plannedCardio(Profile p) {
  final c = CardioChoice.parse(p.cardio);
  if (c == CardioChoice.intense && (p.has(Condition.grossesse) || p.goal == Goal.reprise)) return CardioChoice.modere;
  return c;
}

/// Place le cardio choisi dans une séance : échauffement au début, cardio modéré ou fractionné à la fin.
/// « Selon mon objectif » garde le comportement d'origine (cardio modéré de 20 min pour perte de gras, sèche, endurance).
List<ProgramExercise> _withCardio(List<ProgramExercise> list, Profile p, Set<Equipment> eq) {
  final choice = plannedCardio(p);
  if (choice == CardioChoice.auto) return [...list, if (_addsCardio(p)) _finisher(eq)];
  // Le cardio de la séance vient du choix du client : on retire celui que le programme avait mis.
  final strength = list.where((e) => e.exercise.muscle != Muscle.cardio).toList();
  if (choice == CardioChoice.sans) return strength;
  final gym = eq.contains(Equipment.salleComplete);
  final used = {for (final e in strength) e.exerciseId};
  final warmup = ProgramExercise(gym ? 'velo' : 'jumping_jacks', 1, gym ? '5 min' : '3 min', 0, note: 'Échauffement : rythme facile, monte doucement en intensité');
  final ProgramExercise finish;
  if (choice == CardioChoice.modere) {
    final minutes = p.level == Level.debutant ? 20 : (p.goal == Goal.endurance ? 30 : (_addsCardio(p) ? 25 : 20));
    finish = ProgramExercise(gym ? 'tapis' : 'marche_rapide', 1, '$minutes min', 0,
        note: gym ? 'Cardio modéré en fin de séance : marche rapide inclinée, tu peux parler sans être essoufflé' : 'Cardio modéré en fin de séance : allure régulière, tu peux parler sans être essoufflé');
  } else {
    final rounds = switch (p.level) { Level.debutant => 6, Level.intermediaire => 8, Level.avance => 10 };
    final home = ['burpees', 'mountain_climbers'].firstWhere((id) => !used.contains(id), orElse: () => 'mountain_climbers');
    finish = gym
        ? ProgramExercise('tapis', rounds, '30 s', 60, note: 'Fractionné : 30 s de course rapide, puis 60 s de marche lente (temps de repos)')
        : ProgramExercise(home, rounds, '20 s', 40, note: 'Fractionné : 20 s à fond, puis 40 s de récupération (temps de repos)');
  }
  return [warmup, ...strength, finish];
}

/// Exercices de posture placés en début de séance (après l'échauffement cardio), 2 par séance :
/// bassin et hanches les jours de jambes, sinon nuque et omoplates pour qui travaille assis, sinon haut du dos.
List<String> posturePicks(List<ProgramExercise> list, Profile p) {
  const lowerBody = {Muscle.quadriceps, Muscle.ischios, Muscle.fessiers, Muscle.mollets};
  final strength = list.where((e) => e.exercise.muscle != Muscle.cardio && e.exercise.muscle != Muscle.posture).toList();
  final lower = strength.where((e) => lowerBody.contains(e.exercise.muscle)).length * 2 > strength.length;
  if (lower) return const ['etirement_psoas', 'bascule_bassin'];
  if (p.lifestyle?.workType == WorkType.assis) return const ['menton_rentre', 'serrer_omoplates'];
  return const ['anges_mur', 'chat_vache'];
}

const _postureReps = {'etirement_psoas': '30 s', 'chat_vache': '8'};

/// Ajoute la posture au début de la séance, juste après l'échauffement cardio s'il y en a un.
List<ProgramExercise> _withPosture(List<ProgramExercise> list, Profile p) {
  final posture = [
    for (final id in posturePicks(list, p))
      if (!list.any((e) => e.exerciseId == id))
        ProgramExercise(id, 2, _postureReps[id] ?? '10', 20,
            note: id == 'etirement_psoas' ? 'Posture : un côté puis l\'autre' : 'Posture : avant la muscu'),
  ];
  final at = list.isNotEmpty && list.first.exercise.muscle == Muscle.cardio ? 1 : 0;
  return [...list.take(at), ...posture, ...list.skip(at)];
}

/// Notes du programme sur le cardio choisi.
List<String> _cardioNotes(Profile p) {
  final asked = CardioChoice.parse(p.cardio);
  final planned = plannedCardio(p);
  return [
    if (planned == CardioChoice.intense) 'Cardio intense : échauffement de 5 min au début, fractionné en fin de séance.',
    if (planned == CardioChoice.modere) 'Cardio modéré : échauffement de 5 min au début, cardio à allure régulière en fin de séance.',
    if (planned == CardioChoice.sans) 'Sans cardio : séances de musculation seulement.',
    if (asked == CardioChoice.intense && planned != asked) 'Grossesse ou reprise : le fractionné est remplacé par du cardio modéré.',
    if (planned == CardioChoice.intense && (p.has(Condition.hypertension) || p.level == Level.debutant))
      'Fractionné : garde un effort que tu contrôles et arrête en cas de malaise, vertige ou douleur à la poitrine.',
  ];
}

List<String> _profileNotes(Profile p) => [
      if (p.level == Level.debutant) 'Débutant : garder 2 répétitions en réserve, apprendre la technique.',
      if (p.goal == Goal.reprise) 'Reprise : intensité basse, augmenter progressivement. Avis médical si blessure.',
      if (p.injuries.trim().isNotEmpty) 'Blessures signalées : ${p.injuries}. Le coach doit vérifier les exercices.',
    ];

Program _generateSplit(Profile p, TrainingSplit split) {
  final eq = clientEquipment(p);
  final days = p.trainingDaysPerWeek.clamp(1, 6);
  final plan = _splitWorkouts(split, days);
  // Exercices déjà donnés à chaque type de séance (Poussée, Tirage…) : la variante B en choisit d'autres si possible.
  final usedByKind = <String, Set<String>>{};
  final workouts = <Workout>[];
  var limited = false;
  for (final (name, slots) in plan) {
    final kind = name.replaceFirst(RegExp(r' [ABC]$'), '');
    final earlier = usedByKind.putIfAbsent(kind, () => {});
    final used = <String>{};
    final list = <ProgramExercise>[];
    for (final slot in slots) {
      final ex = _pickSlot(slot, eq, {...used, ...earlier}) ?? _pickSlot(slot, eq, used);
      if (ex == null) continue;
      used.add(ex.id);
      list.add(_prescribe(ex, p));
    }
    // Matériel trop limité pour ce groupe musculaire : on complète avec du gainage et du poids du corps.
    for (final id in const ['gainage', 'dead_bug', 'burpees']) {
      if (list.length >= 4) break;
      if (used.add(id)) {
        list.add(_prescribe(exerciseById[id]!, p));
        limited = true;
      }
    }
    earlier.addAll(used);
    workouts.add(Workout(name, _withPosture(_withCardio(list, p, eq), p)));
  }
  final notes = [
    if (plan.length > days)
      'Cycle de ${plan.length} séances pour $days séance${days > 1 ? 's' : ''} par semaine : les séances s\'enchaînent dans l\'ordre, d\'une semaine à l\'autre.',
    if (limited) 'Matériel limité : certaines séances sont complétées par du gainage et du poids du corps.',
    _postureNote,
    ..._profileNotes(p),
    ..._cardioNotes(p),
  ].join('\n');
  return Program('Programme ${p.goal.labelFr.toLowerCase()} · ${split.shortFr} · $days j/sem.', workouts, notes: notes, split: split);
}

/// Système automatique (comportement d'origine) : dépend du nombre de séances par semaine.
Program _generateAuto(Profile p) {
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
    workouts.add(Workout(name, _withPosture(_withCardio(list, p, eq), p)));
  }
  return Program('Programme ${p.goal.labelFr.toLowerCase()} · $days j/sem.', workouts,
      notes: [..._profileNotes(p), ..._cardioNotes(p), _postureNote].join('\n'), split: TrainingSplit.auto);
}

/// Adapte une séance au jour : jeûne = volume réduit d'environ 30 %, pas de séries lourdes.
Workout adaptWorkoutForDay(Workout w, DayContext day) {
  if (!day.fasting) return w;
  return Workout('${w.name} (adaptée jeûne)', [
    for (final e in w.exercises)
      ProgramExercise(e.exerciseId, e.sets > 2 ? e.sets - 1 : e.sets, e.reps == '3-5' ? '6-8' : e.reps, e.restSec + 30,
          note: 'Jeûne : intensité modérée${e.note.isEmpty ? '' : ' · ${e.note}'}', videoUrl: e.videoUrl, replaces: e.replaces),
  ]);
}

/// 1RM estimé (Epley).
double estimated1RM(double weight, int reps) => reps <= 1 ? weight : weight * (1 + reps / 30);
