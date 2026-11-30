// Alternatives aux aliments : quand le client ne trouve pas un produit, il choisit un équivalent
// du même groupe (poulet → dinde, viande hachée, poisson… et l'inverse), avec une quantité
// recalculée pour garder le même apport principal (protéines, glucides ou lipides).
import 'package:coach212/l10n/l10n.dart';
// S'y ajoutent des produits du commerce marocain (skyr, Perly, Raïbi, Vache qui rit Light, son d'avoine…)
// proposés à la place de tout aliment qui apporte le même nutriment principal, fibres comprises.
import 'dishes.dart';
import 'foods.dart';
import 'models.dart';

/// Ce que l'on garde identique en passant d'un aliment à son équivalent.
enum KeyNutrient {
  proteines('mêmes protéines'),
  glucides('mêmes glucides'),
  lipides('mêmes lipides'),
  fibres('mêmes fibres'),
  poids('même poids');

  const KeyNutrient(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);

  double per100(Food f) => switch (this) {
        proteines => f.protein,
        glucides => f.carbs,
        lipides => f.fat,
        fibres => f.fiber,
        poids => 100,
      };
}

enum FoodGroup {
  proteines('Viandes, poissons et œufs', KeyNutrient.proteines),
  laitages('Laitages', KeyNutrient.proteines),
  fromages('Fromages', KeyNutrient.proteines),
  feculents('Féculents et pains', KeyNutrient.glucides),
  legumineuses('Légumineuses', KeyNutrient.proteines),
  legumes('Légumes', KeyNutrient.poids),
  fruits('Fruits', KeyNutrient.glucides),
  grasses('Matières grasses et oléagineux', KeyNutrient.lipides);

  const FoodGroup(this.labelFr, this.key);
  final String labelFr;
  String get label => tr(labelFr);
  final KeyNutrient key;
}

const foodGroups = <String, FoodGroup>{
  'poulet_blanc': FoodGroup.proteines, 'poulet_cuisse': FoodGroup.proteines, 'dinde': FoodGroup.proteines,
  'boeuf_maigre': FoodGroup.proteines, 'viande_hachee': FoodGroup.proteines, 'agneau': FoodGroup.proteines,
  'foie': FoodGroup.proteines, 'oeuf': FoodGroup.proteines, 'blanc_oeuf': FoodGroup.proteines,
  'sardine': FoodGroup.proteines, 'merlan': FoodGroup.proteines, 'dorade': FoodGroup.proteines,
  'thon_naturel': FoodGroup.proteines, 'crevettes': FoodGroup.proteines, 'khlii': FoodGroup.proteines,
  'cachir': FoodGroup.proteines,
  'lben': FoodGroup.laitages, 'raib': FoodGroup.laitages, 'yaourt_nature': FoodGroup.laitages,
  'yaourt_grec': FoodGroup.laitages, 'lait_demi': FoodGroup.laitages, 'lait_sans_lactose': FoodGroup.laitages,
  'fromage_frais_0': FoodGroup.laitages,
  'jben': FoodGroup.fromages, 'fromage_portion': FoodGroup.fromages, 'edam': FoodGroup.fromages,
  'pain_complet': FoodGroup.feculents, 'pain_orge': FoodGroup.feculents, 'pain_blanc': FoodGroup.feculents,
  'msemen': FoodGroup.feculents, 'baghrir': FoodGroup.feculents, 'harcha': FoodGroup.feculents,
  'avoine': FoodGroup.feculents, 'riz_cru': FoodGroup.feculents, 'riz_complet_cru': FoodGroup.feculents,
  'couscous_cru': FoodGroup.feculents, 'couscous_complet_cru': FoodGroup.feculents, 'pates_crues': FoodGroup.feculents,
  'vermicelle': FoodGroup.feculents, 'pomme_terre': FoodGroup.feculents, 'patate_douce': FoodGroup.feculents,
  'semoule_fine': FoodGroup.feculents, 'quinoa_cru': FoodGroup.feculents,
  'lentilles_crues': FoodGroup.legumineuses, 'pois_chiches_cuits': FoodGroup.legumineuses,
  'haricots_blancs_crus': FoodGroup.legumineuses, 'feves_seches': FoodGroup.legumineuses,
  'tomate': FoodGroup.legumes, 'concombre': FoodGroup.legumes, 'courgette': FoodGroup.legumes,
  'carotte': FoodGroup.legumes, 'poivron': FoodGroup.legumes, 'aubergine': FoodGroup.legumes,
  'haricots_verts': FoodGroup.legumes, 'epinards': FoodGroup.legumes, 'navet': FoodGroup.legumes,
  'chou': FoodGroup.legumes, 'potiron': FoodGroup.legumes, 'petits_pois': FoodGroup.legumes,
  'salade_verte': FoodGroup.legumes, 'artichaut': FoodGroup.legumes,
  'dattes': FoodGroup.fruits, 'banane': FoodGroup.fruits, 'orange': FoodGroup.fruits, 'pomme': FoodGroup.fruits,
  'fraises': FoodGroup.fruits, 'pasteque': FoodGroup.fruits, 'figues': FoodGroup.fruits, 'raisin': FoodGroup.fruits,
  'kiwi': FoodGroup.fruits,
  'huile_olive': FoodGroup.grasses, 'huile_argan': FoodGroup.grasses, 'beurre': FoodGroup.grasses,
  'amandes': FoodGroup.grasses, 'noix': FoodGroup.grasses, 'cacahuetes': FoodGroup.grasses,
  'amlou': FoodGroup.grasses, 'sesame': FoodGroup.grasses, 'avocat': FoodGroup.grasses, 'olives': FoodGroup.grasses,
  // Produits du commerce
  'skyr': FoodGroup.laitages, 'yaourt_proteine': FoodGroup.laitages, 'perly': FoodGroup.laitages, 'cottage': FoodGroup.laitages,
  'raibi': FoodGroup.laitages, 'yaourt_a_boire': FoodGroup.laitages,
  'vache_qui_rit_light': FoodGroup.fromages, 'mozzarella': FoodGroup.fromages,
  'thon_huile': FoodGroup.proteines, 'sardines_boite': FoodGroup.proteines, 'poulet_tranches': FoodGroup.proteines,
  'pain_son': FoodGroup.feculents, 'pain_mie_complet': FoodGroup.feculents, 'biscottes_completes': FoodGroup.feculents,
  'galettes_riz': FoodGroup.feculents, 'belboula': FoodGroup.feculents, 'son_avoine': FoodGroup.feculents, 'muesli': FoodGroup.feculents,
  'beurre_cacahuete': FoodGroup.grasses, 'graines_chia': FoodGroup.grasses, 'graines_lin': FoodGroup.grasses,
  'graines_courge': FoodGroup.grasses, 'huile_tournesol': FoodGroup.grasses,
};

/// Nutriment principal apporté par un aliment, pour le remplacer par un produit d'un autre groupe.
const _roleOverrides = <String, KeyNutrient>{'raibi': KeyNutrient.glucides, 'yaourt_a_boire': KeyNutrient.glucides};

KeyNutrient? _groupRole(FoodGroup? g) => switch (g) {
      FoodGroup.proteines || FoodGroup.laitages || FoodGroup.fromages || FoodGroup.legumineuses => KeyNutrient.proteines,
      FoodGroup.feculents || FoodGroup.fruits => KeyNutrient.glucides,
      FoodGroup.grasses => KeyNutrient.lipides,
      _ => null,
    };

/// Sources que représente un aliment : son nutriment principal, plus les fibres s'il en est riche.
Set<KeyNutrient> sourcesOf(Food f) => {
      ?(_roleOverrides[f.id] ?? _groupRole(foodGroups[f.id])),
      if (f.fiber >= 6) KeyNutrient.fibres,
    };

/// Nutriment à garder égal pour passer de `from` à `to`, ou null si `to` ne peut pas remplacer `from`.
KeyNutrient? replacementKey(Food from, Food to) {
  final g = foodGroups[from.id];
  if (g == null || foodGroups[to.id] == null || from.id == to.id) return null;
  if (foodGroups[to.id] == g) return g.key;
  if (!commercialProducts.contains(to.id) || _neverSuggested.contains(to.id)) return null;
  final a = sourcesOf(from), b = sourcesOf(to);
  for (final k in [KeyNutrient.proteines, KeyNutrient.glucides, KeyNutrient.lipides, KeyNutrient.fibres]) {
    if (a.contains(k) && b.contains(k)) return k;
  }
  return null;
}

/// Familles à l'intérieur d'un groupe : on propose d'abord la même famille (poulet → dinde avant le poisson).
const _families = <String, String>{
  'poulet_blanc': 'volaille', 'poulet_cuisse': 'volaille', 'dinde': 'volaille',
  'boeuf_maigre': 'viande', 'viande_hachee': 'viande', 'agneau': 'viande', 'foie': 'viande', 'khlii': 'viande', 'cachir': 'viande',
  'sardine': 'poisson', 'merlan': 'poisson', 'dorade': 'poisson', 'thon_naturel': 'poisson', 'crevettes': 'poisson',
  'thon_huile': 'poisson', 'sardines_boite': 'poisson',
  'oeuf': 'oeuf', 'blanc_oeuf': 'oeuf',
  'huile_olive': 'huile', 'huile_argan': 'huile', 'beurre': 'huile', 'huile_tournesol': 'huile',
  'pain_son': 'pain', 'pain_mie_complet': 'pain',
  'pain_complet': 'pain', 'pain_orge': 'pain', 'pain_blanc': 'pain', 'msemen': 'pain', 'baghrir': 'pain', 'harcha': 'pain',
};

/// Produits transformés ou très salés : on peut les remplacer, mais on ne les propose pas comme alternative.
const _neverSuggested = {'khlii', 'cachir', 'fromage_portion', 'foie'};

/// Raisons pour lesquelles un aliment ne convient pas au client (vide = compatible).
/// Plus strict que pour un plat entier : l'aliment de remplacement est mangé en quantité.
List<String> foodIncompatibilities(Food f, Profile p) {
  final out = <String>[];
  for (final a in f.allergens) {
    if (p.allergies.contains(a)) out.add(tr('Contient : ${a.label}'));
  }
  if (p.has(Condition.coeliaque) && f.allergens.contains(Allergen.gluten)) out.add(tr('Gluten (maladie cœliaque)'));
  if (p.has(Condition.sii) && f.highFodmap) out.add(tr('Riche en FODMAP (SII)'));
  if ((p.has(Condition.reflux) || p.has(Condition.gastrite)) && f.refluxTrigger) out.add(tr('Irritant (reflux / estomac)'));
  if (p.has(Condition.diabete) && f.gi == GI.haut) out.add(tr('Index glycémique élevé (diabète)'));
  if ((p.has(Condition.hypertension) || p.has(Condition.retentionEau)) && f.salty) out.add(tr('Trop salé'));
  final names = [f.nameFr.toLowerCase(), f.name.toLowerCase()];
  for (final refused in p.refusedFoods) {
    final r = refused.trim().toLowerCase();
    if (r.isNotEmpty && names.any((n) => n.contains(r))) out.add(tr('Aliment refusé'));
  }
  return out;
}

/// Libellé d'une source, ex. « source de protéines ».
String sourceLabel(KeyNutrient k) => switch (k) {
      KeyNutrient.proteines => tr('source de protéines'),
      KeyNutrient.glucides => tr('source de glucides'),
      KeyNutrient.lipides => tr('source de lipides'),
      KeyNutrient.fibres => tr('source de fibres'),
      KeyNutrient.poids => tr('légume'),
    };

double _round(double g) => g < 15 ? g.roundToDouble() : (g / 5).round() * 5.0;

double _ratio(Food from, Food to, KeyNutrient key) {
  final a = key.per100(from), b = key.per100(to);
  // Sans nutriment clé exploitable, on garde les mêmes calories.
  return (a > 0.5 && b > 0.5) ? a / b : (to.kcal > 0 ? from.kcal / to.kcal : 1.0);
}

/// Quantité de `to` qui apporte autant que `grams` g de `from` sur le nutriment à garder égal.
double equivalentGrams(Food from, Food to, double grams) {
  final key = replacementKey(from, to) ?? foodGroups[from.id]?.key ?? KeyNutrient.poids;
  return _round(grams * _ratio(from, to, key).clamp(0.2, 5.0));
}

class FoodAlternative {
  const FoodAlternative(this.food, this.grams, this.original, this.originalGrams, {required this.key, this.sameGroup = true});
  final Food food;
  final double grams;
  final Food original;
  final double originalGrams;
  /// Nutriment gardé égal.
  final KeyNutrient key;
  /// false : produit du commerce d'un autre groupe, choisi pour le même nutriment principal.
  final bool sameGroup;
  Macros get macros => macrosOf(food, grams);
  /// Écart de calories par rapport à l'aliment d'origine.
  double get kcalDelta => macros.kcal - macrosOf(original, originalGrams).kcal;
}

/// Équivalents compatibles avec le client, du plus proche au plus éloigné (sur l'ensemble des macros).
List<FoodAlternative> alternativesFor(String foodId, double grams, Profile p) {
  final from = foodById[foodId];
  final group = foodGroups[foodId];
  if (from == null || group == null) return const [];
  final ref = macrosOf(from, grams);
  final out = <FoodAlternative>[];
  for (final e in foodGroups.entries) {
    if (e.key == foodId || _neverSuggested.contains(e.key)) continue;
    final to = foodById[e.key];
    if (to == null) continue;
    final key = replacementKey(from, to);
    if (key == null || foodIncompatibilities(to, p).isNotEmpty) continue;
    final same = e.value == group;
    final ratio = _ratio(from, to, key);
    // Un produit d'un autre groupe n'est proposé que pour une quantité raisonnable.
    if (!same && (ratio < 0.2 || ratio > 4)) continue;
    out.add(FoodAlternative(to, equivalentGrams(from, to, grams), from, grams, key: key, sameGroup: same));
  }
  double distance(FoodAlternative a) {
    final m = a.macros;
    return (m.kcal - ref.kcal).abs() / (ref.kcal < 50 ? 50 : ref.kcal) +
        (m.protein - ref.protein).abs() / (ref.protein < 10 ? 10 : ref.protein) +
        (m.carbs - ref.carbs).abs() / (ref.carbs < 10 ? 10 : ref.carbs) +
        (m.fat - ref.fat).abs() / (ref.fat < 10 ? 10 : ref.fat) +
        (m.fiber - ref.fiber).abs() / (ref.fiber < 5 ? 5 : ref.fiber) / 2;
  }

  final family = _families[foodId];
  int rank(FoodAlternative a) => !a.sameGroup ? 2 : (family != null && _families[a.food.id] == family ? 0 : 1);
  out.sort((a, b) {
    final f = rank(a).compareTo(rank(b));
    return f != 0 ? f : distance(a).compareTo(distance(b));
  });
  return out;
}

bool hasAlternatives(String foodId) => foodGroups.containsKey(foodId);

/// Remplace les aliments d'une liste d'ingrédients selon `swaps` (aliment d'origine → remplaçant).
/// Un remplaçant égal à l'aliment d'origine annule le remplacement (ex. « ce repas : je garde le poulet »).
/// Un remplaçant devenu incompatible avec la santé du client est ignoré.
List<Ingredient> applyFoodSwaps(List<Ingredient> ingredients, Map<String, String> swaps, Profile p) {
  if (swaps.isEmpty) return ingredients;
  return [
    for (final i in ingredients)
      () {
        final origin = i.replaces ?? i.foodId;
        final grams = i.replaces == null ? i.grams : i.originalGrams!;
        final to = swaps[origin];
        if (to == null) return i;
        if (to == origin) return Ingredient(origin, grams, aiReason: i.aiReason);
        final from = foodById[origin], target = foodById[to];
        if (from == null || target == null || replacementKey(from, target) == null || foodIncompatibilities(target, p).isNotEmpty) return i;
        return Ingredient(to, equivalentGrams(from, target, grams), replaces: origin, originalGrams: grams, aiReason: i.aiReason);
      }(),
  ];
}

Map<String, String> readSwaps(Object? raw) =>
    raw is Map ? {for (final e in raw.entries) if (e.key is String && e.value is String) e.key as String: e.value as String} : {};
