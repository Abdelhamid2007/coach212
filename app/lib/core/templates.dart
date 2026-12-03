// Bibliothèque de modèles du coach : programmes d'entraînement et plans repas réutilisables.
// Un modèle s'applique à un client en un clic : les calories et les macros sont recalculées
// pour son profil, et les exercices sans le matériel du client sont remplacés.
import 'package:coach212/l10n/l10n.dart';
import 'dishes.dart';
import 'models.dart';
import 'nutrition.dart';
import 'planner.dart';
import 'training.dart';

String _num(double v, {int digits = 1}) {
  final s = v.toStringAsFixed(digits);
  return (s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s).replaceAll('.', ',');
}

// ---------------------------------------------------------------- Plans repas

class NutritionTemplate {
  NutritionTemplate({
    required this.id,
    required this.name,
    this.description = '',
    this.kcalAdjust,
    this.proteinPerKg,
    this.fatPerKg,
    this.mealStructure,
    Map<Slot, List<String>>? pinned,
    this.notes = '',
    this.builtIn = false,
  }) : pinned = pinned ?? {};

  final String id;
  String name;
  String description;
  /// Calories par rapport à la dépense du client (-0.20 = déficit de 20 %). Null = selon son objectif.
  double? kcalAdjust;
  /// Protéines en g par kg (poids de référence). Null = selon son objectif.
  double? proteinPerKg;
  /// Lipides en g par kg. Null = selon son objectif.
  double? fatPerKg;
  MealStructure? mealStructure;
  /// Plats proposés en priorité par créneau (rotation entre eux).
  Map<Slot, List<String>> pinned;
  /// Note pour le client.
  String notes;
  /// Modèle de départ fourni par Coach212 (non supprimable).
  final bool builtIn;

  bool get followsGoal => kcalAdjust == null && proteinPerKg == null && fatPerKg == null;

  /// Règle de calcul pour ce client, ou null si le modèle suit l'objectif du client.
  GoalRule? ruleFor(Profile p) {
    if (followsGoal) return null;
    final base = goalRules[p.goal]!;
    return GoalRule(kcalAdjust ?? base.kcalAdjust, proteinPerKg ?? base.proteinPerKg, fatPerKg ?? base.fatPerKg);
  }

  /// Résumé lisible : « Dépense −20 % · protéines 2 g/kg · lipides 0,8 g/kg ».
  String get ruleLabel {
    if (followsGoal) return tr('Calories et macros selon l\'objectif du client');
    return [
      if (kcalAdjust != null)
        kcalAdjust == 0 ? tr('Calories = dépense') : tr('Dépense ${kcalAdjust! > 0 ? '+' : '−'}${_num((kcalAdjust!.abs() * 100), digits: 0)} %'),
      if (proteinPerKg != null) tr('protéines ${_num(proteinPerKg!)} g/kg'),
      if (fatPerKg != null) tr('lipides ${_num(fatPerKg!)} g/kg'),
    ].join(' · ');
  }

  int get pinnedCount => pinned.values.fold(0, (a, l) => a + l.length);

  Map<String, dynamic> toJson() => {
        'kind': 'nutrition',
        'name': name,
        'description': description,
        'kcalAdjust': kcalAdjust,
        'proteinPerKg': proteinPerKg,
        'fatPerKg': fatPerKg,
        'mealStructure': mealStructure?.name,
        'pinned': {for (final e in pinned.entries) if (e.value.isNotEmpty) e.key.name: e.value},
        'notes': notes,
      };

  factory NutritionTemplate.fromJson(Map<String, dynamic> j, {bool builtIn = false}) => NutritionTemplate(
        id: j['id'] as String,
        name: j['name'] as String? ?? tr('Plan repas'),
        description: j['description'] as String? ?? '',
        kcalAdjust: (j['kcalAdjust'] as num?)?.toDouble(),
        proteinPerKg: (j['proteinPerKg'] as num?)?.toDouble(),
        fatPerKg: (j['fatPerKg'] as num?)?.toDouble(),
        mealStructure: MealStructure.values.where((s) => s.name == j['mealStructure']).firstOrNull,
        pinned: {
          for (final e in ((j['pinned'] as Map?) ?? {}).entries)
            if (Slot.values.any((s) => s.name == e.key)) Slot.values.byName(e.key as String): (e.value as List).cast<String>(),
        },
        notes: j['notes'] as String? ?? '',
        builtIn: builtIn,
      );

  /// Crée un modèle à partir du plan actuel d'un client : les grammes fixés deviennent
  /// des règles (écart à la dépense, g/kg) pour pouvoir s'adapter à d'autres clients.
  factory NutritionTemplate.fromClient({
    required String id,
    required String name,
    required Profile profile,
    required TargetOverrides overrides,
    required Map<Slot, List<String>> pinned,
    String notes = '',
  }) {
    double r(double v, int d) => double.parse(v.toStringAsFixed(d));
    final ref = proteinRefWeight(profile);
    return NutritionTemplate(
      id: id,
      name: name,
      kcalAdjust: overrides.kcal == null ? null : r(overrides.kcal! / tdee(profile) - 1, 2),
      proteinPerKg: overrides.proteinG == null ? null : r(overrides.proteinG! / ref, 1),
      fatPerKg: overrides.fatG == null ? null : r(overrides.fatG! / ref, 1),
      mealStructure: overrides.mealStructure,
      pinned: {for (final e in pinned.entries) if (e.value.isNotEmpty) e.key: [...e.value]},
      notes: notes,
    );
  }
}

/// Résultat de l'application d'un plan repas à un client.
class NutritionApplication {
  NutritionApplication(this.overrides, this.pinned, this.notes, this.targets, this.warnings);
  final TargetOverrides overrides;
  final Map<Slot, List<String>> pinned;
  final String notes;
  final Targets targets;
  final List<String> warnings;
}

/// Adapte un plan repas au profil du client. Les réglages eau, sel et pas déjà fixés par le coach sont gardés.
NutritionApplication applyNutritionTemplate(NutritionTemplate t, Profile p, {TargetOverrides? current, List<Dish> dishes = starterDishes}) {
  final rule = t.ruleFor(p);
  final computed = computeTargets(p, rule: rule);
  final o = TargetOverrides(
    kcal: rule == null ? null : computed.kcal,
    proteinG: rule == null ? null : computed.proteinG,
    fatG: rule == null ? null : computed.fatG,
    carbsG: rule == null ? null : computed.carbsG,
    waterMl: current?.waterMl,
    saltG: current?.saltG,
    steps: current?.steps,
    mealStructure: t.mealStructure,
    mealStructureBy: t.mealStructure == null ? null : 'coach',
  );
  final warnings = <String>[...computed.notes];
  final byId = {for (final d in dishes) d.id: d};
  for (final ids in t.pinned.values) {
    for (final id in ids) {
      final d = byId[id];
      if (d == null) {
        warnings.add(tr('Un plat du modèle n\'existe plus ($id) : il est ignoré.'));
      } else if (incompatibilities(d, p) case final issues when issues.isNotEmpty) {
        warnings.add(tr('${d.name} : ${issues.join(', ')}. Ce plat ne sera pas proposé.'));
      }
    }
  }
  return NutritionApplication(o, {for (final e in t.pinned.entries) e.key: [...e.value]}, t.notes, computeTargets(p, overrides: o), warnings);
}

// ---------------------------------------------------------------- Programmes

class ProgramTemplate {
  ProgramTemplate({required this.id, required this.program, this.description = '', this.builtIn = false});
  final String id;
  Program program;
  String description;
  final bool builtIn;

  String get name => program.name;
  set name(String v) => program.name = v;

  Set<Equipment> get equipmentNeeded => {
        for (final w in program.workouts)
          for (final e in w.exercises) ...e.exercise.equipment,
      };

  Map<String, dynamic> toJson() => {'kind': 'training', 'name': name, 'description': description, 'program': program.toJson()};

  factory ProgramTemplate.fromJson(Map<String, dynamic> j, {bool builtIn = false}) {
    final p = Program.fromJson(j['program'] as Map<String, dynamic>);
    if ((j['name'] as String?)?.isNotEmpty ?? false) p.name = j['name'] as String;
    return ProgramTemplate(id: j['id'] as String, program: p, description: j['description'] as String? ?? '', builtIn: builtIn);
  }
}

class ProgramApplication {
  ProgramApplication(this.program, this.changes, this.warnings);
  final Program program;
  /// Exercices remplacés ou retirés faute de matériel.
  final List<String> changes;
  final List<String> warnings;
}

/// Copie le programme pour le client et remplace les exercices dont il n'a pas le matériel
/// par un exercice du même muscle (sinon l'exercice est retiré).
ProgramApplication applyProgramTemplate(ProgramTemplate t, Profile p) {
  final eq = clientEquipment(p);
  final changes = <String>[];
  final workouts = <Workout>[];
  for (final w in t.program.workouts) {
    final used = {for (final e in w.exercises) if (e.exercise.availableWith(eq)) e.exerciseId};
    final list = <ProgramExercise>[];
    for (final e in w.exercises) {
      if (e.exercise.availableWith(eq)) {
        list.add(ProgramExercise(e.exerciseId, e.sets, e.reps, e.restSec, note: e.note, videoUrl: e.videoUrl));
        continue;
      }
      final alt = pickExercise(e.exercise.muscle, eq, compound: e.exercise.compound, avoid: used);
      if (alt == null) {
        changes.add(tr('${w.name} : ${e.exercise.name} retiré (matériel absent).'));
        continue;
      }
      used.add(alt.id);
      list.add(ProgramExercise(alt.id, e.sets, e.reps, e.restSec, note: e.note));
      changes.add('${w.name} : ${e.exercise.name} → ${alt.name}.');
    }
    workouts.add(Workout(w.name, list));
  }
  final warnings = <String>[
    if (t.program.workouts.length > p.trainingDaysPerWeek)
      tr('Le modèle a ${t.program.workouts.length} séances, le client prévoit ${p.trainingDaysPerWeek} séance(s) par semaine.'),
    if (p.injuries.trim().isNotEmpty) tr('Blessures signalées : ${p.injuries}. Vérifie les exercices.'),
    if (p.goal == Goal.reprise || p.has(Condition.grossesse)) tr('Reprise ou grossesse : adapte l\'intensité avec un avis médical.'),
  ];
  return ProgramApplication(Program(t.program.name, workouts, notes: t.program.notes, split: t.program.split), changes, warnings);
}

// ---------------------------------------------------------------- Modèles de départ

ProgramExercise _e(String id, int sets, String reps, int rest, [String note = '']) => ProgramExercise(id, sets, reps, rest, note: note);

final starterProgramTemplates = <ProgramTemplate>[
  ProgramTemplate(
    id: 'starter_maison_debutant',
    builtIn: true,
    description: 'Débutant, sans matériel. 3 séances corps entier par semaine, 35 à 45 min.',
    program: Program('Débutant maison · corps entier 3 j', [
      Workout('Corps entier A', [
        _e('squat', 3, '12-15', 60), _e('pompes_inclinees', 3, '8-12', 60), _e('rowing_serviette', 3, '8-12', 60),
        _e('pont_fessier', 3, '15', 45), _e('gainage', 3, '30 s', 45), _e('jumping_jacks', 1, '5 min', 0, 'Retour au calme'),
      ]),
      Workout('Corps entier B', [
        _e('fentes', 3, '10 par jambe', 60), _e('pompes', 3, '6-10', 60), _e('superman', 3, '12', 45),
        _e('pike_pushup', 3, '6-10', 60), _e('dead_bug', 3, '10 par côté', 45), _e('marche_rapide', 1, '20 min', 0),
      ]),
      Workout('Corps entier C', [
        _e('bulgare', 3, '8-10 par jambe', 60), _e('dips_banc', 3, '8-12', 60), _e('rowing_serviette', 3, '10-12', 60),
        _e('mollets', 3, '15-20', 45), _e('releve_jambes', 3, '10-12', 45), _e('burpees', 3, '8', 60),
      ]),
    ], notes: 'Garder 2 répétitions en réserve. Ajouter 1 à 2 répétitions chaque semaine avant d\'ajouter une série.'),
  ),
  ProgramTemplate(
    id: 'starter_salle_haut_bas',
    builtIn: true,
    description: 'Intermédiaire, salle complète. Haut / bas du corps, 4 séances par semaine.',
    program: Program('Salle · haut / bas 4 j', [
      Workout('Haut du corps A', [
        _e('dc_barre', 4, '6-8', 150), _e('rowing_barre', 4, '6-8', 150), _e('dm_halteres', 3, '8-10', 90),
        _e('tirage_vertical', 3, '10-12', 90), _e('curl_halteres', 3, '10-12', 60), _e('extension_triceps', 3, '10-12', 60),
      ]),
      Workout('Bas du corps A', [
        _e('squat_barre', 4, '6-8', 180), _e('sdt_roumain', 3, '8-10', 120), _e('presse', 3, '10-12', 90),
        _e('leg_curl', 3, '10-12', 75), _e('mollets', 4, '12-15', 60), _e('gainage', 3, '45 s', 45),
      ]),
      Workout('Haut du corps B', [
        _e('tractions', 4, '6-10', 120), _e('di_halteres', 4, '8-10', 120), _e('rowing_halteres', 3, '10-12', 90),
        _e('elevations_lat', 3, '12-15', 60), _e('face_pull', 3, '15', 60), _e('pompes_serrees', 2, 'max', 60),
      ]),
      Workout('Bas du corps B', [
        _e('hip_thrust', 4, '8-10', 120), _e('bulgare', 3, '8-10 par jambe', 90), _e('goblet_squat', 3, '12', 75),
        _e('leg_curl', 3, '12-15', 60), _e('releve_jambes', 3, '12', 45),
      ]),
    ], notes: 'Charge : augmenter dès que le haut de la fourchette est atteint sur toutes les séries.', split: TrainingSplit.upperLower),
  ),
  ProgramTemplate(
    id: 'starter_salle_ppl',
    builtIn: true,
    description: 'Prise de muscle, salle complète. Poussée / tirage / jambes, 3 séances par semaine.',
    program: Program('Salle · poussée / tirage / jambes 3 j', [
      Workout('Poussée', [
        _e('dc_barre', 4, '6-10', 120), _e('di_halteres', 3, '8-12', 90), _e('dm_halteres', 3, '8-12', 90),
        _e('ecarte_poulie', 3, '12-15', 60), _e('elevations_lat', 3, '12-15', 60), _e('extension_triceps', 3, '10-15', 60),
      ]),
      Workout('Tirage', [
        _e('tractions', 4, '6-10', 120), _e('rowing_barre', 3, '8-10', 120), _e('tirage_vertical', 3, '10-12', 90),
        _e('face_pull', 3, '15', 60), _e('curl_halteres', 3, '10-12', 60),
      ]),
      Workout('Jambes', [
        _e('squat_barre', 4, '6-10', 150), _e('sdt_roumain', 3, '8-10', 120), _e('presse', 3, '10-12', 90),
        _e('leg_curl', 3, '10-12', 75), _e('mollets', 4, '12-15', 60), _e('releve_jambes', 3, '12', 45),
      ]),
    ], notes: 'Progression : +2,5 kg sur les gros exercices quand toutes les séries sont réussies.', split: TrainingSplit.ppl),
  ),
  ProgramTemplate(
    id: 'starter_halteres_perte_gras',
    builtIn: true,
    description: 'Perte de gras à la maison avec haltères. 3 séances avec cardio en fin de séance.',
    program: Program('Perte de gras · haltères maison 3 j', [
      Workout('Circuit A', [
        _e('goblet_squat', 3, '12-15', 60), _e('dc_halteres', 3, '10-12', 60), _e('rowing_halteres', 3, '10-12', 60),
        _e('sdt_roumain', 3, '12', 60), _e('mountain_climbers', 3, '30 s', 30), _e('marche_rapide', 1, '20 min', 0, 'Cardio modéré'),
      ]),
      Workout('Circuit B', [
        _e('fentes', 3, '10 par jambe', 60), _e('dm_halteres', 3, '10-12', 60), _e('rowing_halteres', 3, '12', 60),
        _e('pont_fessier', 3, '15', 45), _e('burpees', 3, '10', 45), _e('marche_rapide', 1, '20 min', 0, 'Cardio modéré'),
      ]),
      Workout('Circuit C', [
        _e('bulgare', 3, '10 par jambe', 60), _e('pompes', 3, '8-12', 60), _e('curl_halteres', 3, '12', 45),
        _e('elevations_lat', 3, '15', 45), _e('jumping_jacks', 3, '45 s', 30), _e('gainage', 3, '40 s', 30),
      ]),
    ], notes: 'Enchaîner les exercices avec peu de repos. Viser 10 000 pas les autres jours.'),
  ),
  ProgramTemplate(
    id: 'starter_fessiers',
    builtIn: true,
    description: 'Bas du corps et fessiers, salle complète. 3 séances par semaine (dont une haut du corps).',
    program: Program('Salle · fessiers et bas du corps 3 j', [
      Workout('Fessiers et ischios', [
        _e('hip_thrust', 4, '8-12', 120), _e('sdt_roumain', 3, '8-10', 120), _e('bulgare', 3, '10 par jambe', 90),
        _e('leg_curl', 3, '12-15', 60), _e('pont_fessier', 2, '20', 45),
      ]),
      Workout('Haut du corps', [
        _e('tirage_vertical', 3, '10-12', 90), _e('dm_halteres', 3, '10-12', 90), _e('rowing_halteres', 3, '10-12', 75),
        _e('elevations_lat', 3, '12-15', 60), _e('dead_bug', 3, '10 par côté', 45),
      ]),
      Workout('Quadriceps et fessiers', [
        _e('squat_barre', 4, '8-10', 150), _e('presse', 3, '12', 90), _e('fentes', 3, '12 par jambe', 75),
        _e('hip_thrust', 3, '12-15', 75), _e('mollets', 3, '15', 45), _e('tapis', 1, '15 min', 0, 'Marche inclinée'),
      ]),
    ]),
  ),
  ProgramTemplate(
    id: 'starter_ramadan',
    builtIn: true,
    description: 'Ramadan : séances courtes (30 min) à faire 1 h 30 après le ftour, intensité modérée.',
    program: Program('Ramadan · séances courtes 3 j', [
      Workout('Ramadan A', [
        _e('goblet_squat', 3, '10-12', 90), _e('pompes', 3, '8-12', 90), _e('rowing_halteres', 3, '10-12', 90),
        _e('gainage', 2, '30 s', 60),
      ]),
      Workout('Ramadan B', [
        _e('fentes', 3, '10 par jambe', 90), _e('dm_halteres', 3, '10', 90), _e('pont_fessier', 3, '15', 60),
        _e('dead_bug', 2, '10 par côté', 60),
      ]),
      Workout('Ramadan C', [
        _e('sdt_roumain', 3, '10', 90), _e('pompes_inclinees', 3, '10-12', 75), _e('superman', 3, '12', 60),
        _e('marche_rapide', 1, '20 min', 0, 'Après le ftour, rythme tranquille'),
      ]),
    ], notes: 'Pas de séance à jeun en fin de journée. Boire 500 ml d\'eau pendant la séance.'),
  ),
];

final starterNutritionTemplates = <NutritionTemplate>[
  NutritionTemplate(
    id: 'starter_perte_gras',
    builtIn: true,
    name: 'Perte de gras · 3 repas + 1 snack',
    description: 'Déficit de 20 %, protéines élevées, plats marocains légers.',
    kcalAdjust: -0.20,
    proteinPerKg: 2.0,
    fatPerKg: 0.8,
    mealStructure: MealStructure.troisPlusSnack,
    pinned: {
      Slot.petitDej: ['bf_omelette_pain', 'bf_skyr_fruits', 'bf_avoine_lben'],
      Slot.dejeuner: ['tajine_poulet_citron', 'poulet_riz_salade', 'tajine_poisson', 'adas'],
      Slot.diner: ['zaalouk_poulet', 'thon_salade', 'sardines_pdt'],
      Slot.snack: ['sn_lben', 'sn_oeufs', 'sn_skyr'],
    },
    notes: 'Légumes à volonté. Huile d\'olive mesurée (1 c. à soupe par repas). Thé sans sucre. Pain d\'orge ou complet plutôt que pain blanc.',
  ),
  NutritionTemplate(
    id: 'starter_prise_muscle',
    builtIn: true,
    name: 'Prise de muscle · 3 repas + 2 snacks',
    description: 'Léger surplus (+10 %), glucides autour des séances.',
    kcalAdjust: 0.10,
    proteinPerKg: 1.8,
    fatPerKg: 1.0,
    mealStructure: MealStructure.troisPlusDeuxSnacks,
    pinned: {
      Slot.petitDej: ['bf_avoine_lben', 'bf_patate_oeufs', 'bf_bissara'],
      Slot.dejeuner: ['couscous_poulet', 'tajine_legumes_boeuf', 'poulet_patate', 'pates_poulet'],
      Slot.diner: ['dinde_quinoa', 'dorade_riz', 'tajine_kefta'],
      Slot.snack: ['sn_amlou', 'sn_banane_cacahuetes', 'sn_dattes_amandes', 'sn_thon_galette'],
    },
    notes: 'Un snack 1 h avant la séance (banane, dattes). Viser une prise de 0,25 à 0,5 kg par semaine.',
  ),
  NutritionTemplate(
    id: 'starter_recomposition',
    builtIn: true,
    name: 'Recomposition · 3 repas',
    description: 'Léger déficit (−5 %), protéines très élevées.',
    kcalAdjust: -0.05,
    proteinPerKg: 2.2,
    fatPerKg: 0.9,
    mealStructure: MealStructure.trois,
    pinned: {
      Slot.petitDej: ['bf_omelette_pain', 'bf_jben_pain', 'bf_skyr_fruits'],
      Slot.dejeuner: ['poulet_patate', 'tajine_poisson', 'couscous_orge_boeuf', 'dinde_quinoa'],
      Slot.diner: ['taktouka_kefta', 'adas', 'thon_salade'],
    },
    notes: 'Protéines à chaque repas. Garder les féculents surtout au déjeuner et les jours d\'entraînement.',
  ),
  NutritionTemplate(
    id: 'starter_ramadan',
    builtIn: true,
    name: 'Ramadan · ftour, snack, shour',
    description: 'Suit l\'objectif du client. Ftour en deux temps, shour rassasiant.',
    mealStructure: MealStructure.deuxPlusSnack,
    pinned: {
      Slot.ftour: ['ftour_harira', 'ftour_chorba'],
      Slot.snack: ['sn_dattes_amandes', 'sn_lben', 'sn_raib_noix'],
      Slot.shour: ['bf_bissara', 'bf_avoine_lben', 'bf_omelette_pain'],
    },
    notes: 'Rompre le jeûne avec dattes et eau, puis la soupe. Limiter chebakia et friture. Boire 2 L entre ftour et shour.',
  ),
  NutritionTemplate(
    id: 'starter_estomac_sensible',
    builtIn: true,
    name: 'Estomac sensible · 5 petits repas',
    description: 'Suit l\'objectif du client. Plats doux et low-FODMAP, petites portions.',
    mealStructure: MealStructure.cinqPetits,
    pinned: {
      Slot.petitDej: ['bf_avoine_lait_sl', 'bf_patate_oeufs'],
      Slot.dejeuner: ['poulet_pdt_doux', 'boeuf_riz_lowfodmap'],
      Slot.diner: ['boeuf_riz_lowfodmap', 'poulet_pdt_doux'],
      Slot.snack: ['sn_kiwi_noix', 'sn_orange', 'sn_lait_sl_banane'],
    },
    notes: 'Manger lentement, dîner au moins 3 h avant le coucher. Éviter épices fortes, friture et boissons gazeuses. Ne remplace pas l\'avis d\'un médecin.',
  ),
];
