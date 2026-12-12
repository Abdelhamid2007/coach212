// Prix moyens au Maroc (marché, épicerie, supermarché), en dirhams par kilo (ou par litre).
// Pour un aliment pesé cuit, le prix tient compte de la perte à la cuisson.
// Ce sont des ESTIMATIONS (fin 2026) : les prix varient selon la ville et la saison.
import 'dishes.dart';
import 'supplements.dart';

const pricePerKgDh = <String, double>{
  // Protéines animales
  'poulet_blanc': 95, 'poulet_cuisse': 65, 'dinde': 110, 'boeuf_maigre': 150, 'viande_hachee': 140, 'agneau': 170,
  'foie': 160, 'oeuf': 25, 'blanc_oeuf': 30, 'sardine': 30, 'merlan': 80, 'dorade': 110, 'thon_naturel': 120,
  'crevettes': 160, 'khlii': 250, 'cachir': 90, 'thon_huile': 110, 'sardines_boite': 60, 'poulet_tranches': 140,
  // Laitages
  'lben': 9, 'raib': 22, 'yaourt_nature': 20, 'yaourt_grec': 45, 'lait_demi': 8, 'lait_sans_lactose': 14, 'jben': 60,
  'fromage_frais_0': 40, 'fromage_portion': 90, 'edam': 110, 'skyr': 55, 'yaourt_proteine': 50, 'perly': 45,
  'cottage': 70, 'raibi': 25, 'yaourt_a_boire': 18, 'vache_qui_rit_light': 95, 'mozzarella': 100,
  // Pains et céréales
  'pain_complet': 20, 'pain_orge': 15, 'pain_blanc': 9, 'msemen': 25, 'baghrir': 25, 'harcha': 25, 'avoine': 30,
  'riz_cru': 16, 'riz_complet_cru': 25, 'couscous_cru': 14, 'couscous_complet_cru': 18, 'pates_crues': 14,
  'vermicelle': 15, 'semoule_fine': 10, 'quinoa_cru': 80, 'pain_son': 18, 'pain_mie_complet': 35,
  'biscottes_completes': 45, 'galettes_riz': 60, 'belboula': 14, 'son_avoine': 35, 'muesli': 60,
  // Féculents et légumineuses
  'pomme_terre': 6, 'patate_douce': 12, 'lentilles_crues': 18, 'pois_chiches_cuits': 12, 'haricots_blancs_crus': 20,
  'feves_seches': 16,
  // Légumes
  'tomate': 7, 'concombre': 6, 'courgette': 7, 'carotte': 5, 'oignon': 6, 'poivron': 10, 'aubergine': 7,
  'haricots_verts': 14, 'epinards': 12, 'navet': 5, 'chou': 5, 'potiron': 7, 'petits_pois': 14, 'salade_verte': 8,
  'artichaut': 30, 'olives': 30, 'citron_confit': 40, 'sauce_tomate': 30, 'herbes': 20,
  // Fruits
  'dattes': 70, 'banane': 14, 'orange': 6, 'pomme': 14, 'fraises': 15, 'pasteque': 5, 'figues': 20, 'avocat': 25,
  'raisin': 15, 'kiwi': 30,
  // Matières grasses, fruits secs, graines
  'huile_olive': 80, 'huile_argan': 300, 'beurre': 110, 'amandes': 120, 'noix': 130, 'cacahuetes': 40, 'amlou': 180,
  'sesame': 50, 'beurre_cacahuete': 90, 'graines_chia': 120, 'graines_lin': 50, 'graines_courge': 120,
  'huile_tournesol': 20,
  // Divers
  'miel': 200, 'bouillon_cube': 40, 'epices': 120, 'sel': 3, 'the_menthe': 5, 'cafe': 10,
};

/// Prix d'un aliment pour la quantité donnée (DH).
double ingredientCostDh(String foodId, double grams) => (pricePerKgDh[foodId] ?? supplementById[foodId]?.pricePerKgDh ?? 30) * grams / 1000;

/// Coût estimé d'un repas (DH).
double mealCostDh(List<Ingredient> ingredients) => ingredients.fold(0.0, (s, i) => s + ingredientCostDh(i.foodId, i.grams));

/// Coût d'un plat ramené à 500 kcal, pour comparer des plats de tailles différentes.
double dishCostPer500Kcal(Dish d) {
  final kcal = d.macros.kcal;
  return kcal <= 0 ? 0 : mealCostDh(d.ingredients) * 500 / kcal;
}

/// Niveau des prix au souk de la ville, comparé à la moyenne marocaine des prix ci-dessus.
/// Grandes villes et Sud un peu plus chers, villes de l'intérieur un peu moins.
/// Villes de la diaspora : panier équivalent converti en dirhams (ESTIMATIONS, fin 2026).
const cityPriceFactors = <String, double>{
  'Casablanca': 1.1, 'Rabat': 1.1, 'Tanger': 1.05, 'Marrakech': 1.05, 'Agadir': 1.05, 'Kénitra': 1.0,
  'Tétouan': 1.0, 'Nador': 1.0, 'Fès': 0.95, 'Meknès': 0.95, 'Oujda': 0.95, 'El Jadida': 0.95, 'Safi': 0.95,
  'Béni Mellal': 0.9, 'Errachidia': 0.95, 'Ouarzazate': 1.0, 'Laâyoune': 1.1, 'Dakhla': 1.15,
  'Paris': 2.4, 'Lyon': 2.2, 'Marseille': 2.2, 'Bruxelles': 2.3, 'Amsterdam': 2.4, 'Madrid': 1.9, 'Barcelone': 2.0,
  'Milan': 2.2, 'Londres': 2.5, 'Montréal': 2.4, 'Dubaï': 2.2, 'Doha': 2.3, 'Riyad': 1.9,
};

double cityPriceFactor(String city) => cityPriceFactors[city] ?? 1.0;

/// Coût d'un repas au souk de la ville du client (DH).
double mealCostInCity(List<Ingredient> ingredients, String city) => mealCostDh(ingredients) * cityPriceFactor(city);

/// Budget repas par jour proposé dans le profil (DH).
const foodBudgetPresets = [30, 50, 80, 120];

/// Affichage : « 12 DH ».
String fmtDh(double dh) => '${dh < 10 ? dh.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',') : dh.round()} DH';
