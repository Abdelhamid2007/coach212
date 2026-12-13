import 'package:coach212/l10n/l10n.dart';
// Modèles de données partagés par l'espace client et l'espace coach.

import 'schedule.dart';
import 'gym.dart';
import 'lifestyle.dart';

enum Sex { homme, femme }

enum Goal {
  perteGras('Perte de gras'),
  priseMuscle('Prise de muscle'),
  recomposition('Recomposition corporelle'),
  maintien('Maintien'),
  force('Force et performance'),
  endurance('Endurance (course, cardio)'),
  sante('Santé et bien-être'),
  seche('Sèche / préparation compétition'),
  reprise('Reprise (grossesse, blessure, arrêt)'),
  prisePoids('Prise de poids saine');

  const Goal(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum ActivityLevel {
  sedentaire('Sédentaire (bureau, peu de marche)', 1.2),
  leger('Légèrement actif (1-3 séances/sem.)', 1.375),
  modere('Modérément actif (3-5 séances/sem.)', 1.55),
  actif('Très actif (6-7 séances/sem.)', 1.725),
  extreme('Extrêmement actif (travail physique + sport)', 1.9);

  const ActivityLevel(this.labelFr, this.factor);
  final String labelFr;
  String get label => tr(labelFr);
  final double factor;
}

enum Level { debutant('Débutant'), intermediaire('Intermédiaire'), avance('Avancé');
  const Level(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

/// Situation du jour choisie par le client (« mode du jour »).
enum DayMode {
  bureau('Bureau'),
  teletravail('Télétravail'),
  jeune('Jeûne / Ramadan'),
  repos('Repos'),
  voyage('Voyage');

  const DayMode(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum TrainingPlace { salle('Salle'), maison('Maison'), aucun('Pas de séance');
  const TrainingPlace(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum MealStructure {
  deux('2 repas'),
  deuxPlusSnack('2 repas + 1 snack'),
  trois('3 repas'),
  troisPlusSnack('3 repas + 1 snack'),
  troisPlusDeuxSnacks('3 repas + 2 snacks'),
  cinqPetits('4 à 5 petits repas');

  const MealStructure(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

/// Créneaux de repas.
enum Slot {
  petitDej('Petit-déjeuner'),
  dejeuner('Déjeuner'),
  diner('Dîner'),
  snack('Snack'),
  ftour('Ftour'),
  shour('Shour');

  const Slot(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum Allergen {
  gluten('Gluten'),
  lactose('Lactose / lait'),
  oeuf('Œuf'),
  arachide('Arachide'),
  fruitsCoque('Fruits à coque (amandes, noix…)'),
  poisson('Poisson'),
  fruitsMer('Fruits de mer'),
  sesame('Sésame'),
  soja('Soja');

  const Allergen(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum Condition {
  sii('Syndrome de l\'intestin irritable (low-FODMAP)'),
  reflux('Reflux gastro-œsophagien'),
  gastrite('Gastrite / estomac sensible'),
  diabete('Diabète / résistance à l\'insuline'),
  hypertension('Hypertension'),
  cholesterol('Cholestérol'),
  sopk('SOPK'),
  thyroide('Hypothyroïdie'),
  coeliaque('Maladie cœliaque'),
  retentionEau('Rétention d\'eau'),
  grossesse('Grossesse / allaitement'),
  renal('Maladie rénale');

  const Condition(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum Equipment {
  aucun('Aucun (poids du corps)'),
  halteres('Haltères'),
  elastiques('Élastiques'),
  barreTraction('Barre de traction'),
  banc('Banc'),
  kettlebell('Kettlebell'),
  salleComplete('Salle complète (barres, machines)');

  const Equipment(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

T? _enumByName<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

List<T> _enumList<T extends Enum>(List<T> values, Object? raw) =>
    (raw is List ? raw : const []).map((e) => _enumByName(values, e)).whereType<T>().toList();

/// Profil complet rempli par le client dans le formulaire d'accueil.
class Profile {
  Profile({
    this.sex = Sex.homme,
    this.age = 30,
    this.heightCm = 175,
    this.weightKg = 75,
    this.targetWeightKg,
    this.targetDate,
    this.goal = Goal.perteGras,
    this.secondaryGoal,
    this.activity = ActivityLevel.leger,
    this.level = Level.debutant,
    this.trainingDaysPerWeek = 3,
    this.trainingSplit = 'auto',
    this.cardio = 'auto',
    this.place = TrainingPlace.salle,
    List<Equipment>? equipment,
    List<Allergen>? allergies,
    List<Condition>? conditions,
    this.injuries = '',
    this.medications = '',
    this.otherConditions = '',
    List<String>? refusedFoods,
    this.mealStructure,
    this.wakeTime = '07:00',
    this.sleepHours = 7.5,
    this.workStart = '09:00',
    this.workEnd = '17:00',
    List<int>? officeDays,
    this.preferredTrainingTime = '18:30',
    this.city = 'Casablanca',
    this.fastsRamadan = true,
    this.detailsDone = true,
    this.checkinDay = DateTime.friday,
    this.lastPeriodStart,
    this.cycleLength = 28,
    this.budget = false,
    this.foodBudgetDh,
    this.ramadanActive = false,
    this.ramadanTraining = 'apres',
    this.stepsGoal,
    Map<String, String>? foodSwaps,
    this.weekPlan,
    this.bodyFat,
    this.lifestyle,
    this.gym,
  })  : foodSwaps = foodSwaps ?? {},
        equipment = equipment ?? [Equipment.aucun],
        allergies = allergies ?? [],
        conditions = conditions ?? [],
        refusedFoods = refusedFoods ?? [],
        officeDays = officeDays ?? [1, 2, 3, 4, 5];

  Sex sex;
  int age;
  double heightCm;
  double weightKg;
  double? targetWeightKg;
  String? targetDate;
  Goal goal;
  Goal? secondaryGoal;
  ActivityLevel activity;
  Level level;
  int trainingDaysPerWeek;
  /// Système d'entraînement choisi par le client (nom de TrainingSplit, « auto » par défaut).
  String trainingSplit;
  /// Cardio dans les séances (nom de CardioChoice : auto, intense, modere, sans).
  String cardio;
  TrainingPlace place;
  List<Equipment> equipment;
  List<Allergen> allergies;
  List<Condition> conditions;
  String injuries;
  String medications;
  String otherConditions;
  List<String> refusedFoods;
  /// null = laisser l'app choisir selon le profil et le jour.
  MealStructure? mealStructure;
  String wakeTime;
  double sleepHours;
  String workStart;
  String workEnd;
  /// Jours au bureau (1 = lundi … 7 = dimanche). Les autres jours ouvrés sont en télétravail.
  List<int> officeDays;
  String preferredTrainingTime;
  String city;
  bool fastsRamadan;
  /// Questionnaire express : false tant que le client n'a pas complété son profil (horaires, matériel, repas…).
  bool detailsDone;
  /// Jour du bilan de la semaine (1 = lundi … 7 = dimanche), vendredi par défaut.
  int checkinDay;
  /// Suivi du cycle (facultatif) : premier jour des dernières règles (AAAA-MM-JJ) et durée du cycle.
  String? lastPeriodStart;
  int cycleLength;
  /// Petit budget : le plan privilégie les plats les moins chers.
  bool budget;
  /// Budget repas par jour (DH) : le plan choisit des plats dont le coût au souk de [city] tient dedans.
  /// null = pas encore demandé, 0 = pas de limite.
  int? foodBudgetDh;

  /// Budget repas à respecter (null si pas de limite ou pas encore renseigné).
  int? get dailyFoodBudget => foodBudgetDh != null && foodBudgetDh! > 0 ? foodBudgetDh : null;
  /// Le client est actuellement en période de Ramadan (proposé en mode jeûne chaque jour).
  bool ramadanActive;
  /// Séance pendant le Ramadan : 'apres' (1 h 30 après le ftour) ou 'avant' (finie juste avant le ftour).
  String ramadanTraining;
  /// Cible de pas par jour choisie par le client (sinon calculée selon l'objectif et le jour).
  int? stepsGoal;
  /// Alternatives choisies par le client pour tous ses repas (aliment introuvable → remplaçant).
  Map<String, String> foodSwaps;
  /// Planning de la semaine choisi dans les réglages (null = jours répartis automatiquement).
  WeekPlan? weekPlan;
  /// % de masse grasse mesuré (DEXA, plis cutanés, InBody) et accepté par le client : les calories
  /// partent alors de la masse maigre (Katch-McArdle) tant que la mesure a moins de 180 jours.
  MeasuredBodyFat? bodyFat;
  /// Hygiène de vie déclarée au questionnaire d'accueil (sommeil, énergie, stress, travail, eau, signes).
  Lifestyle? lifestyle;
  /// Salle de sport du client et ses horaires (onglet Séance : ouverte ou fermée).
  Gym? gym;

  bool has(Condition c) => conditions.contains(c);

  Map<String, dynamic> toJson() => {
        'sex': sex.name,
        'age': age,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'targetWeightKg': targetWeightKg,
        'targetDate': targetDate,
        'goal': goal.name,
        'secondaryGoal': secondaryGoal?.name,
        'activity': activity.name,
        'level': level.name,
        'trainingDaysPerWeek': trainingDaysPerWeek,
        'trainingSplit': trainingSplit,
        'cardio': cardio,
        'place': place.name,
        'equipment': equipment.map((e) => e.name).toList(),
        'allergies': allergies.map((e) => e.name).toList(),
        'conditions': conditions.map((e) => e.name).toList(),
        'injuries': injuries,
        'medications': medications,
        'otherConditions': otherConditions,
        'refusedFoods': refusedFoods,
        'mealStructure': mealStructure?.name,
        'wakeTime': wakeTime,
        'sleepHours': sleepHours,
        'workStart': workStart,
        'workEnd': workEnd,
        'officeDays': officeDays,
        'preferredTrainingTime': preferredTrainingTime,
        'city': city,
        'fastsRamadan': fastsRamadan,
        'detailsDone': detailsDone,
        'checkinDay': checkinDay,
        'lastPeriodStart': lastPeriodStart,
        'cycleLength': cycleLength,
        if (budget) 'budget': true,
        if (foodBudgetDh != null) 'foodBudgetDh': foodBudgetDh,
        'ramadanActive': ramadanActive,
        if (ramadanTraining != 'apres') 'ramadanTraining': ramadanTraining,
        if (stepsGoal != null) 'stepsGoal': stepsGoal,
        if (foodSwaps.isNotEmpty) 'foodSwaps': foodSwaps,
        if (weekPlan != null) 'weekPlan': weekPlan!.toJson(),
        if (bodyFat != null) 'bodyFat': bodyFat!.toJson(),
        if (lifestyle != null) 'lifestyle': lifestyle!.toJson(),
        if (gym != null) 'gym': gym!.toJson(),
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        sex: _enumByName(Sex.values, j['sex']) ?? Sex.homme,
        age: (j['age'] as num?)?.toInt() ?? 30,
        heightCm: (j['heightCm'] as num?)?.toDouble() ?? 175,
        weightKg: (j['weightKg'] as num?)?.toDouble() ?? 75,
        targetWeightKg: (j['targetWeightKg'] as num?)?.toDouble(),
        targetDate: j['targetDate'] as String?,
        goal: _enumByName(Goal.values, j['goal']) ?? Goal.perteGras,
        secondaryGoal: _enumByName(Goal.values, j['secondaryGoal']),
        activity: _enumByName(ActivityLevel.values, j['activity']) ?? ActivityLevel.leger,
        level: _enumByName(Level.values, j['level']) ?? Level.debutant,
        trainingDaysPerWeek: (j['trainingDaysPerWeek'] as num?)?.toInt() ?? 3,
        trainingSplit: j['trainingSplit'] as String? ?? 'auto',
        cardio: j['cardio'] as String? ?? 'auto',
        place: _enumByName(TrainingPlace.values, j['place']) ?? TrainingPlace.salle,
        equipment: _enumList(Equipment.values, j['equipment']),
        allergies: _enumList(Allergen.values, j['allergies']),
        conditions: _enumList(Condition.values, j['conditions']),
        injuries: j['injuries'] as String? ?? '',
        medications: j['medications'] as String? ?? '',
        otherConditions: j['otherConditions'] as String? ?? '',
        refusedFoods: (j['refusedFoods'] as List?)?.cast<String>() ?? [],
        mealStructure: _enumByName(MealStructure.values, j['mealStructure']),
        wakeTime: j['wakeTime'] as String? ?? '07:00',
        sleepHours: (j['sleepHours'] as num?)?.toDouble() ?? 7.5,
        workStart: j['workStart'] as String? ?? '09:00',
        workEnd: j['workEnd'] as String? ?? '17:00',
        officeDays: (j['officeDays'] as List?)?.map((e) => (e as num).toInt()).toList(),
        preferredTrainingTime: j['preferredTrainingTime'] as String? ?? '18:30',
        city: j['city'] as String? ?? 'Casablanca',
        fastsRamadan: j['fastsRamadan'] as bool? ?? true,
        detailsDone: j['detailsDone'] as bool? ?? true,
        checkinDay: ((j['checkinDay'] as num?)?.toInt() ?? DateTime.friday).clamp(1, 7),
        lastPeriodStart: j['lastPeriodStart'] as String?,
        cycleLength: ((j['cycleLength'] as num?)?.toInt() ?? 28).clamp(21, 40),
        budget: j['budget'] as bool? ?? false,
        foodBudgetDh: (j['foodBudgetDh'] as num?)?.round().clamp(0, 5000),
        ramadanActive: j['ramadanActive'] as bool? ?? false,
        ramadanTraining: j['ramadanTraining'] as String? ?? 'apres',
        stepsGoal: (j['stepsGoal'] as num?)?.toInt(),
        foodSwaps: {
          for (final e in ((j['foodSwaps'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is String) e.key as String: e.value as String,
        },
        weekPlan: WeekPlan.fromJson(j['weekPlan']),
        bodyFat: MeasuredBodyFat.fromJson(j['bodyFat']),
        lifestyle: j['lifestyle'] is Map ? Lifestyle.fromJson((j['lifestyle'] as Map).cast<String, dynamic>()) : null,
        gym: Gym.fromJson(j['gym']),
      );
}

/// Masse grasse mesurée : % , méthode (dexa, plis, inbody) et date du test (AAAA-MM-JJ).
class MeasuredBodyFat {
  const MeasuredBodyFat({required this.pct, required this.source, required this.date});
  final double pct;
  final String source;
  final String date;

  Map<String, dynamic> toJson() => {'pct': pct, 'source': source, 'date': date};

  static MeasuredBodyFat? fromJson(Object? j) {
    if (j is! Map || j['pct'] is! num || j['date'] is! String) return null;
    return MeasuredBodyFat(pct: (j['pct'] as num).toDouble(), source: j['source'] as String? ?? '', date: j['date'] as String);
  }
}

/// Contexte d'une journée : mode choisi + séance prévue.
class DayContext {
  DayContext({required this.mode, this.place = TrainingPlace.aucun, this.fasting = false});
  DayMode mode;
  TrainingPlace place;
  bool fasting;

  bool get training => place != TrainingPlace.aucun;

  Map<String, dynamic> toJson() => {'mode': mode.name, 'place': place.name, 'fasting': fasting};
  factory DayContext.fromJson(Map<String, dynamic> j) => DayContext(
        mode: _enumByName(DayMode.values, j['mode']) ?? DayMode.bureau,
        place: _enumByName(TrainingPlace.values, j['place']) ?? TrainingPlace.aucun,
        fasting: j['fasting'] as bool? ?? false,
      );
}

/// Objectifs personnalisés par le coach (null = valeur calculée).
class TargetOverrides {
  TargetOverrides({this.kcal, this.proteinG, this.fatG, this.carbsG, this.waterMl, this.saltG, this.steps, this.mealStructure, this.mealStructureBy});
  int? kcal;
  int? proteinG;
  int? fatG;
  int? carbsG;
  int? waterMl;
  double? saltG;
  int? steps;
  MealStructure? mealStructure;
  /// Qui a fixé [mealStructure] : 'ai' (coach IA) ou 'coach' (coach humain). Null sur les anciens réglages.
  String? mealStructureBy;

  Map<String, dynamic> toJson() => {
        'kcal': kcal, 'proteinG': proteinG, 'fatG': fatG, 'carbsG': carbsG,
        'waterMl': waterMl, 'saltG': saltG, 'steps': steps, 'mealStructure': mealStructure?.name,
        if (mealStructureBy != null) 'mealStructureBy': mealStructureBy,
      };
  factory TargetOverrides.fromJson(Map<String, dynamic>? j) => j == null
      ? TargetOverrides()
      : TargetOverrides(
          kcal: (j['kcal'] as num?)?.toInt(),
          proteinG: (j['proteinG'] as num?)?.toInt(),
          fatG: (j['fatG'] as num?)?.toInt(),
          carbsG: (j['carbsG'] as num?)?.toInt(),
          waterMl: (j['waterMl'] as num?)?.toInt(),
          saltG: (j['saltG'] as num?)?.toDouble(),
          steps: (j['steps'] as num?)?.toInt(),
          mealStructure: _enumByName(MealStructure.values, j['mealStructure']),
          mealStructureBy: j['mealStructureBy'] as String?,
        );
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
