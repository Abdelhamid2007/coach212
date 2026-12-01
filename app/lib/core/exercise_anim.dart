// Animations d'exercices : 2 images (début / fin du mouvement) jouées en boucle.
// Source : free-exercise-db (domaine public, Unlicense), récupérées par tool/exercise_anim/fetch.py.

/// Exercices qui ont une animation dans assets/exercises.
const exercisesWithAnimation = <String>{
  'pompes',
  'pompes_inclinees',
  'dc_barre',
  'dc_halteres',
  'di_halteres',
  'ecarte_poulie',
  'tractions',
  'tirage_vertical',
  'rowing_halteres',
  'rowing_barre',
  'superman',
  'rowing_serviette',
  'dm_halteres',
  'elevations_lat',
  'face_pull',
  'elevations_lat_poulie',
  'oiseau',
  'curl_halteres',
  'curl_barre',
  'dips_banc',
  'extension_triceps',
  'pompes_serrees',
  'squat',
  'squat_barre',
  'goblet_squat',
  'presse',
  'fentes',
  'bulgare',
  'sdt_roumain',
  'leg_curl',
  'leg_curl_glisse',
  'sdt_une_jambe',
  'pont_fessier',
  'pont_fessier_unilateral',
  'hip_thrust',
  'kb_swing',
  'mollets',
  'mollets_unilateral',
  'gainage',
  'crunch',
  'releve_jambes',
  'dead_bug',
  'marche_rapide',
  'mountain_climbers',
  'velo',
  'tapis',
};

/// Exercices sans animation (on garde la vidéo YouTube).
const exercisesWithoutAnimation = <String>{
  'tirage_elastique',
  'bird_dog',
  'pike_pushup',
  'pike_sureleve',
  'curl_elastique',
  'curl_serviette',
  'jumping_jacks',
  'burpees',
};

bool hasAnimation(String exerciseId) => exercisesWithAnimation.contains(exerciseId);

/// Les images de l'animation, dans l'ordre.
List<String> animationFrames(String exerciseId) =>
    hasAnimation(exerciseId) ? ['assets/exercises/${exerciseId}_0.jpg', 'assets/exercises/${exerciseId}_1.jpg'] : const [];
