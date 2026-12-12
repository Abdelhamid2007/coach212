// Animations 3D des exercices : vidéos Brick (brickgym.app), utilisées avec l'accord de Brick
// (mail du 1er décembre 2026). Récupérées par tool/exercise_anim/brick_match.py puis fetch_brick.py.

/// Exercices qui ont une animation dans assets/exercises_brick.
const exercisesWithAnimation = <String>{
  // Mouvement proche : Band Biceps Curl (élastique sous le pied).
  'curl_serviette',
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
  'tirage_elastique',
  'superman',
  'bird_dog',
  'rowing_serviette',
  'dm_halteres',
  'elevations_lat',
  'pike_pushup',
  'face_pull',
  'elevations_lat_poulie',
  'oiseau',
  'curl_halteres',
  'curl_elastique',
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
  'jumping_jacks',
  'burpees',
  'mountain_climbers',
  'velo',
  'tapis',
  // Posture
  'nuque_isometrique',
  'chat_vache',
  'posture_enfant',
  'etirement_psoas',
  'etirement_ischios',
  'coquillage',
  'gainage_lateral',
  'cercles_bras',
  // Posture, mouvement proche : même position ou mêmes muscles (pas de fiche exacte chez Brick).
  'menton_rentre',
  'etirement_trapezes',
  'anges_mur',
  'ytw_sol',
  'serrer_omoplates',
  'planche_inversee',
  'chien_tete_bas',
  'livre_ouvert',
  'bascule_bassin',
};

/// Exercices sans animation (on garde la vidéo YouTube).
const exercisesWithoutAnimation = <String>{};

bool hasAnimation(String exerciseId) => exercisesWithAnimation.contains(exerciseId);

/// Vidéo en boucle (MP4 carré, sans son).
String animationVideo(String exerciseId) => 'assets/exercises_brick/$exerciseId.mp4';

/// Image fixe du mouvement (miniatures, attente du chargement de la vidéo).
String animationPoster(String exerciseId) => 'assets/exercises_brick/$exerciseId.webp';
