// Exercices de remplacement : quand un appareil manque ou est occupé, le client choisit un exercice
// qui travaille les mêmes muscles avec le matériel dont il dispose (ex. presse à cuisses → goblet squat).
import 'package:coach212/l10n/l10n.dart';
import 'models.dart';
import 'training.dart';

/// Geste de chaque exercice : deux exercices du même geste se remplacent le mieux.
enum Movement {
  pousseeHorizontale, ecarte, pousseeVerticale, elevationLaterale, arriereEpaule,
  tirageVertical, tirageHorizontal, lombaires,
  curl, extensionTriceps,
  squat, fente, charniere, flexionJambe, fessiers, mollets,
  gainage, cardio,
  // Posture
  cou, omoplates, ouverture, bassin,
}

const exerciseMovement = <String, Movement>{
  'pompes': Movement.pousseeHorizontale,
  'pompes_inclinees': Movement.pousseeHorizontale,
  'dc_barre': Movement.pousseeHorizontale,
  'dc_halteres': Movement.pousseeHorizontale,
  'di_halteres': Movement.pousseeHorizontale,
  'ecarte_poulie': Movement.ecarte,
  'tractions': Movement.tirageVertical,
  'tirage_vertical': Movement.tirageVertical,
  'rowing_halteres': Movement.tirageHorizontal,
  'rowing_barre': Movement.tirageHorizontal,
  'tirage_elastique': Movement.tirageHorizontal,
  'rowing_serviette': Movement.tirageHorizontal,
  'superman': Movement.lombaires,
  'bird_dog': Movement.lombaires,
  'dm_halteres': Movement.pousseeVerticale,
  'pike_pushup': Movement.pousseeVerticale,
  'elevations_lat_poulie': Movement.elevationLaterale,
  'oiseau': Movement.arriereEpaule,
  'elevations_lat': Movement.elevationLaterale,
  'face_pull': Movement.arriereEpaule,
  'curl_halteres': Movement.curl,
  'curl_elastique': Movement.curl,
  'curl_barre': Movement.curl,
  'curl_serviette': Movement.curl,
  'dips_banc': Movement.extensionTriceps,
  'extension_triceps': Movement.extensionTriceps,
  'pompes_serrees': Movement.extensionTriceps,
  'squat': Movement.squat,
  'squat_barre': Movement.squat,
  'goblet_squat': Movement.squat,
  'presse': Movement.squat,
  'fentes': Movement.fente,
  'bulgare': Movement.fente,
  'sdt_roumain': Movement.charniere,
  'kb_swing': Movement.charniere,
  'leg_curl': Movement.flexionJambe,
  'leg_curl_glisse': Movement.flexionJambe,
  'sdt_une_jambe': Movement.charniere,
  'pont_fessier': Movement.fessiers,
  'hip_thrust': Movement.fessiers,
  'pont_fessier_unilateral': Movement.fessiers,
  'mollets': Movement.mollets,
  'mollets_unilateral': Movement.mollets,
  'gainage': Movement.gainage,
  'crunch': Movement.gainage,
  'releve_jambes': Movement.gainage,
  'dead_bug': Movement.gainage,
  'marche_rapide': Movement.cardio,
  'jumping_jacks': Movement.cardio,
  'burpees': Movement.cardio,
  'mountain_climbers': Movement.cardio,
  'velo': Movement.cardio,
  'tapis': Movement.cardio,
  // Posture
  'menton_rentre': Movement.cou,
  'nuque_isometrique': Movement.cou,
  'etirement_trapezes': Movement.cou,
  'anges_mur': Movement.omoplates,
  'ytw_sol': Movement.omoplates,
  'serrer_omoplates': Movement.omoplates,
  'cercles_bras': Movement.omoplates,
  'etirement_pecs_porte': Movement.ouverture,
  'extension_thoracique': Movement.ouverture,
  'livre_ouvert': Movement.ouverture,
  'chat_vache': Movement.ouverture,
  'posture_enfant': Movement.ouverture,
  'etirement_psoas': Movement.bassin,
  'bascule_bassin': Movement.bassin,
  'etirement_ischios': Movement.bassin,
  'coquillage': Movement.bassin,
  'gainage_lateral': Movement.gainage,
};

/// Gestes proches (mêmes muscles principaux, autre façon de les travailler).
const _close = <Movement, Set<Movement>>{
  Movement.pousseeHorizontale: {Movement.ecarte},
  Movement.ecarte: {Movement.pousseeHorizontale},
  Movement.pousseeVerticale: {Movement.elevationLaterale},
  Movement.elevationLaterale: {Movement.pousseeVerticale},
  Movement.arriereEpaule: {Movement.tirageHorizontal},
  Movement.tirageVertical: {Movement.tirageHorizontal},
  Movement.tirageHorizontal: {Movement.tirageVertical},
  Movement.lombaires: {Movement.charniere},
  Movement.squat: {Movement.fente},
  Movement.fente: {Movement.squat},
  Movement.charniere: {Movement.flexionJambe, Movement.fessiers},
  Movement.flexionJambe: {Movement.charniere},
  Movement.fessiers: {Movement.charniere},
  Movement.cou: {Movement.omoplates},
  Movement.omoplates: {Movement.cou, Movement.ouverture},
  Movement.ouverture: {Movement.omoplates},
};

Map<Muscle, String> get muscleLabels => <Muscle, String>{
  Muscle.pectoraux: 'pectoraux',
  Muscle.dos: 'dos',
  Muscle.epaules: tr('épaules'),
  Muscle.biceps: 'biceps',
  Muscle.triceps: 'triceps',
  Muscle.quadriceps: 'quadriceps',
  Muscle.ischios: 'ischio-jambiers',
  Muscle.fessiers: 'fessiers',
  Muscle.mollets: 'mollets',
  Muscle.abdos: 'abdos',
  Muscle.cardio: 'cardio',
  Muscle.corpsEntier: tr('corps entier'),
  Muscle.posture: 'posture',
};

/// Un exercice de remplacement proposé, avec la raison affichée au client.
class Alternative {
  const Alternative(this.exercise, this.score, this.reason);
  final Exercise exercise;
  /// 3 = même geste, 2 = geste proche, 1 = mêmes muscles.
  final int score;
  final String reason;
}

int _similarity(Exercise from, Exercise to) {
  final a = exerciseMovement[from.id], b = exerciseMovement[to.id];
  if (a != null && a == b) return 3;
  if (a != null && b != null && (_close[a]?.contains(b) ?? false)) return 2;
  if (from.muscle == to.muscle) return 1;
  return 0;
}

/// Exercices qui remplacent [exerciseId] avec le matériel [eq], du plus proche au moins proche.
/// À ressemblance égale : même type (polyarticulaire ou non), puis même type de charge (matériel ou poids du corps).
List<Alternative> exerciseAlternatives(String exerciseId, Set<Equipment> eq, {int limit = 6}) {
  final from = exerciseById[exerciseId];
  if (from == null) return const [];
  final out = <Alternative>[];
  for (final e in exercises) {
    if (e.id == from.id || !e.availableWith(eq)) continue;
    final s = _similarity(from, e);
    if (s == 0) continue;
    final muscles = muscleLabels[e.muscle] ?? e.muscle.name;
    out.add(Alternative(e, s, switch (s) {
      3 => tr('Même mouvement'),
      2 => tr('Mouvement proche · $muscles'),
      _ => tr('Mêmes muscles · $muscles'),
    }));
  }
  int tie(Exercise e) => (e.compound == from.compound ? 2 : 0) + (e.equipment.isEmpty == from.equipment.isEmpty ? 1 : 0);
  out.sort((a, b) => a.score != b.score ? b.score - a.score : tie(b.exercise) - tie(a.exercise));
  return out.take(limit).toList();
}

/// Remplace un exercice d'une séance : mêmes séries, répétitions et repos. La vidéo choisie par le coach
/// concernait l'ancien exercice, on passe donc à la vidéo du nouveau. Revenir à l'exercice d'origine annule le remplacement.
ProgramExercise swapExercise(ProgramExercise pe, String newId) {
  final original = pe.replaces ?? pe.exerciseId;
  if (newId == original) {
    return ProgramExercise(original, pe.sets, pe.reps, pe.restSec, note: pe.note, videoUrl: pe.replaces == null ? pe.videoUrl : '');
  }
  return ProgramExercise(newId, pe.sets, pe.reps, pe.restSec, note: pe.note, replaces: original);
}

/// Applique les remplacements gardés par le client (exercice du programme → exercice choisi) à une séance.
/// Un remplacement qui n'est plus possible (exercice inconnu) est ignoré.
Workout applySwaps(Workout w, Map<String, String> swaps) {
  if (swaps.isEmpty) return w;
  return Workout(w.name, [
    for (final e in w.exercises)
      if (e.replaces == null && exerciseById.containsKey(swaps[e.exerciseId])) swapExercise(e, swaps[e.exerciseId]!) else e,
  ]);
}

/// Remplacements faits pendant une séance enregistrée : [(exercice du programme, exercice fait)].
List<(String, String)> sessionSwaps(Map<String, dynamic>? data) => [
      for (final s in (data?['swaps'] as List? ?? const []))
        if (s is Map && s['from'] is String && s['to'] is String) (s['from'] as String, s['to'] as String),
    ];

/// « Presse à cuisses → Goblet squat ».
String swapLabel(String from, String to) => '${exerciseById[from]?.name ?? from} → ${exerciseById[to]?.name ?? to}';
