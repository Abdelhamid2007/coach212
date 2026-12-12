// « Mon assiette » : l'app calcule seulement les objectifs (calories, macros, vitamines et minéraux) ;
// le client compose lui-même chaque repas avec les aliments de la base, image par image.
// Valeurs des micronutriments pour 100 g : moyennes CIQUAL / USDA arrondies (ESTIMATIONS).
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';

import 'dishes.dart';
import 'food_alternatives.dart';
import 'foods.dart';
import 'models.dart';
import 'nutrition.dart';
import 'prices.dart';
import 'supplements.dart';

/// Rayons du garde-manger.
enum Pantry {
  proteines('Protéines', 0xFFFFB27A),
  laitages('Laitages', 0xFFBFE3FF),
  feculents('Féculents', 0xFFFFE08A),
  legumineuses('Légumineuses', 0xFFE3C9A8),
  legumes('Légumes', 0xFFA8E6A1),
  fruits('Fruits', 0xFFFFA8C5),
  gras('Graines & huiles', 0xFFC3A6FF),
  extras('Extras', 0xFFD9D9D9),
  complements('Compléments', 0xFF9EE6DD);

  const Pantry(this.labelFr, this.color);
  final String labelFr;
  final int color;
  String get label => tr(labelFr);
}

/// Apparence d'un aliment dans le garde-manger : image (emoji rendu en autocollant), rayon,
/// portion proposée au premier ajout et pas du réglage (g).
class FoodLook {
  const FoodLook(this.emoji, this.pantry, this.portion, this.step);
  final String emoji;
  final Pantry pantry;
  final double portion;
  final double step;
}

const _p = Pantry.proteines, _l = Pantry.laitages, _f = Pantry.feculents, _lg = Pantry.legumineuses;
const _v = Pantry.legumes, _fr = Pantry.fruits, _g = Pantry.gras, _x = Pantry.extras;

const foodLooks = <String, FoodLook>{
  'poulet_blanc': FoodLook('🍗', _p, 120, 10),
  'poulet_cuisse': FoodLook('🍗', _p, 120, 10),
  'dinde': FoodLook('🦃', _p, 120, 10),
  'boeuf_maigre': FoodLook('🥩', _p, 120, 10),
  'viande_hachee': FoodLook('🍔', _p, 120, 10),
  'agneau': FoodLook('🍖', _p, 100, 10),
  'foie': FoodLook('🥩', _p, 100, 10),
  'oeuf': FoodLook('🥚', _p, 110, 55),
  'blanc_oeuf': FoodLook('🍳', _p, 99, 33),
  'sardine': FoodLook('🐟', _p, 120, 10),
  'merlan': FoodLook('🐟', _p, 150, 10),
  'dorade': FoodLook('🐠', _p, 150, 10),
  'thon_naturel': FoodLook('🥫', _p, 100, 10),
  'crevettes': FoodLook('🦐', _p, 120, 10),
  'khlii': FoodLook('🥓', _p, 30, 5),
  'cachir': FoodLook('🌭', _p, 40, 10),
  'thon_huile': FoodLook('🥫', _p, 110, 10),
  'sardines_boite': FoodLook('🥫', _p, 90, 10),
  'poulet_tranches': FoodLook('🥪', _p, 60, 20),
  'lben': FoodLook('🥛', _l, 250, 50),
  'raib': FoodLook('🥣', _l, 110, 10),
  'yaourt_nature': FoodLook('🥣', _l, 110, 10),
  'yaourt_grec': FoodLook('🥣', _l, 140, 10),
  'lait_demi': FoodLook('🥛', _l, 250, 50),
  'lait_sans_lactose': FoodLook('🥛', _l, 250, 50),
  'jben': FoodLook('🧀', _l, 60, 10),
  'fromage_frais_0': FoodLook('🥣', _l, 100, 10),
  'fromage_portion': FoodLook('🧀', _l, 17, 17),
  'edam': FoodLook('🧀', _l, 30, 10),
  'skyr': FoodLook('🥣', _l, 140, 10),
  'yaourt_proteine': FoodLook('🥣', _l, 160, 10),
  'perly': FoodLook('🥣', _l, 80, 10),
  'cottage': FoodLook('🥣', _l, 100, 10),
  'raibi': FoodLook('🥤', _l, 100, 10),
  'yaourt_a_boire': FoodLook('🥤', _l, 180, 10),
  'vache_qui_rit_light': FoodLook('🧀', _l, 16, 16),
  'mozzarella': FoodLook('🧀', _l, 60, 10),
  'pain_complet': FoodLook('🍞', _f, 60, 10),
  'pain_orge': FoodLook('🍞', _f, 60, 10),
  'pain_blanc': FoodLook('🥖', _f, 60, 10),
  'msemen': FoodLook('🫓', _f, 80, 10),
  'baghrir': FoodLook('🥞', _f, 60, 10),
  'harcha': FoodLook('🫓', _f, 70, 10),
  'avoine': FoodLook('🌾', _f, 50, 10),
  'riz_cru': FoodLook('🍚', _f, 60, 10),
  'riz_complet_cru': FoodLook('🍚', _f, 60, 10),
  'couscous_cru': FoodLook('🍚', _f, 70, 10),
  'couscous_complet_cru': FoodLook('🍚', _f, 70, 10),
  'pates_crues': FoodLook('🍝', _f, 70, 10),
  'vermicelle': FoodLook('🍜', _f, 50, 10),
  'pomme_terre': FoodLook('🥔', _f, 200, 20),
  'patate_douce': FoodLook('🍠', _f, 200, 20),
  'semoule_fine': FoodLook('🍚', _f, 50, 10),
  'quinoa_cru': FoodLook('🌾', _f, 60, 10),
  'pain_son': FoodLook('🍞', _f, 60, 10),
  'pain_mie_complet': FoodLook('🍞', _f, 50, 25),
  'biscottes_completes': FoodLook('🍘', _f, 27, 9),
  'galettes_riz': FoodLook('🍘', _f, 27, 9),
  'belboula': FoodLook('🌾', _f, 60, 10),
  'son_avoine': FoodLook('🌾', _f, 20, 10),
  'muesli': FoodLook('🥣', _f, 50, 10),
  'lentilles_crues': FoodLook('🫘', _lg, 70, 10),
  'pois_chiches_cuits': FoodLook('🫛', _lg, 150, 10),
  'haricots_blancs_crus': FoodLook('🫘', _lg, 70, 10),
  'feves_seches': FoodLook('🫛', _lg, 70, 10),
  'tomate': FoodLook('🍅', _v, 120, 20),
  'concombre': FoodLook('🥒', _v, 120, 20),
  'courgette': FoodLook('🥒', _v, 150, 20),
  'carotte': FoodLook('🥕', _v, 100, 20),
  'oignon': FoodLook('🧅', _v, 50, 10),
  'poivron': FoodLook('🫑', _v, 100, 20),
  'aubergine': FoodLook('🍆', _v, 150, 20),
  'haricots_verts': FoodLook('🫛', _v, 150, 20),
  'epinards': FoodLook('🥬', _v, 100, 20),
  'navet': FoodLook('🥔', _v, 100, 20),
  'chou': FoodLook('🥬', _v, 100, 20),
  'potiron': FoodLook('🎃', _v, 150, 20),
  'petits_pois': FoodLook('🫛', _v, 100, 20),
  'salade_verte': FoodLook('🥗', _v, 80, 20),
  'artichaut': FoodLook('🌿', _v, 100, 20),
  'olives': FoodLook('🫒', _v, 40, 10),
  'citron_confit': FoodLook('🍋', _x, 10, 5),
  'dattes': FoodLook('🌴', _fr, 30, 10),
  'banane': FoodLook('🍌', _fr, 120, 20),
  'orange': FoodLook('🍊', _fr, 150, 25),
  'pomme': FoodLook('🍎', _fr, 150, 25),
  'fraises': FoodLook('🍓', _fr, 150, 25),
  'pasteque': FoodLook('🍉', _fr, 250, 50),
  'figues': FoodLook('🍐', _fr, 100, 25),
  'avocat': FoodLook('🥑', _fr, 70, 10),
  'raisin': FoodLook('🍇', _fr, 120, 20),
  'kiwi': FoodLook('🥝', _fr, 75, 25),
  'huile_olive': FoodLook('🫒', _g, 10, 5),
  'huile_argan': FoodLook('🫗', _g, 10, 5),
  'huile_tournesol': FoodLook('🌻', _g, 10, 5),
  'beurre': FoodLook('🧈', _g, 10, 5),
  'amandes': FoodLook('🌰', _g, 24, 6),
  'noix': FoodLook('🌰', _g, 20, 5),
  'cacahuetes': FoodLook('🥜', _g, 25, 5),
  'amlou': FoodLook('🍯', _g, 15, 5),
  'sesame': FoodLook('🌾', _g, 10, 5),
  'beurre_cacahuete': FoodLook('🥜', _g, 15, 5),
  'graines_chia': FoodLook('🌱', _g, 12, 6),
  'graines_lin': FoodLook('🌱', _g, 10, 5),
  'graines_courge': FoodLook('🌱', _g, 20, 5),
  'miel': FoodLook('🍯', _x, 14, 7),
  'sauce_tomate': FoodLook('🥫', _x, 20, 10),
  'bouillon_cube': FoodLook('🧊', _x, 5, 5),
  'epices': FoodLook('🌶️', _x, 3, 1),
  'herbes': FoodLook('🌿', _x, 10, 5),
  'sel': FoodLook('🧂', _x, 1, 1),
  'the_menthe': FoodLook('🍵', _x, 250, 50),
  'cafe': FoodLook('☕', _x, 150, 50),
};

/// Compléments alimentaires : une dose au premier ajout, réglage par dose (ou par grammes pour les poudres).
final Map<String, FoodLook> supplementLooks = {
  for (final s in supplements) s.id: FoodLook(s.emoji, Pantry.complements, s.doseG, s.step),
};

/// Tout ce qu'on peut mettre dans l'assiette : aliments de la base puis compléments.
final Map<String, FoodLook> plateLooks = {...foodLooks, ...supplementLooks};
final List<Food> plateFoods = [...foods, ...supplementFoods];

FoodLook lookOf(String foodId) => plateLooks[foodId] ?? const FoodLook('🍽️', Pantry.extras, 100, 10);

/// Quantité lisible d'un élément de l'assiette : « 2 capsules » pour un complément en gélules, sinon « 120 g ».
String plateAmount(String foodId, double grams) => supplementById[foodId]?.amount(grams) ??
    '${grams >= 10 ? grams.round() : grams.toStringAsFixed(grams == grams.roundToDouble() ? 0 : 1)} g';

/// Image de l'aliment (autocollant rendu depuis Noto Color Emoji, voir tool/foods/render.mjs).
String foodImageAsset(String foodId) => 'assets/foods/$foodId.png';

// ---------------------------------------------------------------------------
// Vitamines et minéraux
// ---------------------------------------------------------------------------

enum Micro {
  fibres('Fibres', 'g'),
  calcium('Calcium', 'mg'),
  fer('Fer', 'mg'),
  magnesium('Magnésium', 'mg'),
  potassium('Potassium', 'mg'),
  zinc('Zinc', 'mg'),
  vitC('Vitamine C', 'mg'),
  vitD('Vitamine D', 'µg'),
  b12('Vitamine B12', 'µg'),
  omega3('Oméga 3 (EPA+DHA)', 'mg');

  const Micro(this.labelFr, this.unit);
  final String labelFr;
  final String unit;
  String get label => tr(labelFr);
}

/// Pour 100 g : calcium, fer, magnésium, potassium, zinc (mg), vitamine C (mg), vitamine D (µg), B12 (µg).
const _micros = <String, List<double>>{
  'poulet_blanc': [15, 1.0, 29, 256, 1.0, 0, 0.1, 0.3],
  'poulet_cuisse': [12, 1.1, 23, 240, 2.4, 0, 0.2, 0.3],
  'dinde': [10, 1.0, 30, 300, 1.7, 0, 0.3, 0.4],
  'boeuf_maigre': [8, 2.6, 22, 330, 6.0, 0, 0.1, 2.5],
  'viande_hachee': [10, 2.5, 22, 320, 5.5, 0, 0.1, 2.3],
  'agneau': [10, 1.9, 23, 310, 4.5, 0, 0.1, 2.5],
  'foie': [6, 6.0, 22, 350, 11, 1, 1.2, 60],
  'oeuf': [56, 1.8, 12, 138, 1.3, 0, 2.0, 1.1],
  'blanc_oeuf': [7, 0.1, 11, 163, 0, 0, 0, 0.1],
  'sardine': [85, 2.5, 35, 400, 1.4, 0, 5, 9],
  'merlan': [30, 0.4, 25, 330, 0.5, 0, 1, 1.5],
  'dorade': [40, 0.5, 30, 380, 0.6, 0, 10, 2],
  'thon_naturel': [12, 1.3, 30, 240, 0.8, 0, 2, 2.5],
  'crevettes': [70, 0.5, 35, 170, 1.6, 0, 0, 1.2],
  'khlii': [15, 3, 20, 300, 6, 0, 0, 2],
  'cachir': [20, 1, 15, 250, 1.5, 0, 0, 0.3],
  'lben': [110, 0, 11, 150, 0.4, 1, 0, 0.3],
  'raib': [120, 0.1, 12, 160, 0.5, 1, 0, 0.3],
  'yaourt_nature': [140, 0.1, 13, 170, 0.6, 1, 0, 0.3],
  'yaourt_grec': [110, 0.1, 11, 140, 0.5, 0, 0, 0.6],
  'lait_demi': [120, 0, 11, 150, 0.4, 1, 0, 0.4],
  'lait_sans_lactose': [120, 0, 11, 150, 0.4, 1, 0, 0.4],
  'jben': [90, 0.1, 9, 110, 0.5, 0, 0, 0.3],
  'fromage_frais_0': [110, 0.1, 10, 150, 0.4, 0, 0, 0.5],
  'fromage_portion': [400, 0.2, 18, 150, 2.5, 0, 0.2, 0.6],
  'edam': [730, 0.4, 30, 190, 4, 0, 0.2, 1.5],
  'pain_complet': [50, 2.5, 75, 250, 1.8, 0, 0, 0],
  'pain_orge': [30, 2, 60, 230, 1.6, 0, 0, 0],
  'pain_blanc': [20, 1.0, 25, 120, 0.7, 0, 0, 0],
  'msemen': [20, 1.2, 20, 100, 0.6, 0, 0, 0],
  'baghrir': [30, 1, 20, 100, 0.6, 0, 0, 0.1],
  'harcha': [20, 1.2, 30, 120, 0.8, 0, 0, 0],
  'avoine': [50, 4.5, 130, 360, 3.5, 0, 0, 0],
  'riz_cru': [10, 0.8, 25, 110, 1.1, 0, 0, 0],
  'riz_complet_cru': [20, 1.5, 110, 230, 2, 0, 0, 0],
  'couscous_cru': [25, 1.5, 40, 170, 0.9, 0, 0, 0],
  'couscous_complet_cru': [30, 3, 90, 300, 2, 0, 0, 0],
  'pates_crues': [20, 1.3, 50, 200, 1.3, 0, 0, 0],
  'vermicelle': [20, 1.3, 50, 200, 1.3, 0, 0, 0],
  'pomme_terre': [5, 0.3, 20, 330, 0.3, 10, 0, 0],
  'patate_douce': [30, 0.6, 20, 330, 0.3, 12, 0, 0],
  'semoule_fine': [20, 1.2, 45, 180, 1, 0, 0, 0],
  'quinoa_cru': [47, 4.6, 200, 560, 3, 0, 0, 0],
  'lentilles_crues': [50, 7, 100, 900, 3.5, 4, 0, 0],
  'pois_chiches_cuits': [50, 2.5, 45, 290, 1.5, 1, 0, 0],
  'haricots_blancs_crus': [150, 6, 175, 1400, 3, 0, 0, 0],
  'feves_seches': [100, 6.5, 190, 1060, 3, 1, 0, 0],
  'tomate': [10, 0.3, 10, 240, 0.2, 15, 0, 0],
  'concombre': [15, 0.3, 12, 150, 0.2, 3, 0, 0],
  'courgette': [15, 0.4, 18, 260, 0.3, 17, 0, 0],
  'carotte': [33, 0.3, 12, 320, 0.2, 6, 0, 0],
  'oignon': [23, 0.2, 10, 150, 0.2, 7, 0, 0],
  'poivron': [10, 0.4, 12, 210, 0.2, 120, 0, 0],
  'aubergine': [9, 0.2, 14, 230, 0.2, 2, 0, 0],
  'haricots_verts': [37, 1, 25, 210, 0.2, 12, 0, 0],
  'epinards': [99, 2.7, 79, 560, 0.5, 28, 0, 0],
  'navet': [30, 0.3, 11, 190, 0.3, 21, 0, 0],
  'chou': [40, 0.5, 12, 170, 0.2, 37, 0, 0],
  'potiron': [21, 0.8, 12, 340, 0.3, 9, 0, 0],
  'petits_pois': [25, 1.5, 33, 240, 1.2, 40, 0, 0],
  'salade_verte': [35, 0.9, 13, 190, 0.2, 9, 0, 0],
  'artichaut': [44, 1.3, 60, 370, 0.5, 12, 0, 0],
  'olives': [52, 0.5, 11, 40, 0.2, 0, 0, 0],
  'citron_confit': [30, 0.5, 10, 100, 0.1, 10, 0, 0],
  'dattes': [64, 1, 54, 700, 0.4, 0, 0, 0],
  'banane': [5, 0.3, 27, 360, 0.2, 9, 0, 0],
  'orange': [40, 0.1, 10, 180, 0.1, 53, 0, 0],
  'pomme': [6, 0.1, 5, 107, 0, 5, 0, 0],
  'fraises': [16, 0.4, 13, 153, 0.1, 59, 0, 0],
  'pasteque': [7, 0.2, 10, 112, 0.1, 8, 0, 0],
  'figues': [35, 0.4, 17, 232, 0.2, 2, 0, 0],
  'avocat': [12, 0.6, 29, 485, 0.6, 10, 0, 0],
  'raisin': [10, 0.4, 7, 190, 0.1, 3, 0, 0],
  'kiwi': [34, 0.3, 17, 312, 0.1, 93, 0, 0],
  'huile_olive': [1, 0.6, 0, 1, 0, 0, 0, 0],
  'beurre': [24, 0, 2, 24, 0.1, 0, 1.2, 0.2],
  'amandes': [270, 3.7, 270, 730, 3.1, 0, 0, 0],
  'noix': [98, 2.9, 158, 440, 3.1, 1, 0, 0],
  'cacahuetes': [92, 4.6, 168, 705, 3.3, 0, 0, 0],
  'amlou': [180, 3, 200, 600, 2.5, 0, 0, 0],
  'sesame': [975, 14.6, 350, 470, 7.8, 0, 0, 0],
  'miel': [6, 0.4, 2, 52, 0.2, 0.5, 0, 0],
  'skyr': [150, 0.1, 12, 150, 0.5, 0, 0, 0.5],
  'yaourt_proteine': [130, 0.1, 12, 160, 0.5, 0, 0, 0.5],
  'perly': [100, 0.1, 10, 130, 0.5, 0, 0, 0.3],
  'cottage': [83, 0.1, 8, 104, 0.4, 0, 0.1, 0.4],
  'raibi': [110, 0.1, 11, 150, 0.4, 0, 0, 0.2],
  'yaourt_a_boire': [100, 0.1, 10, 140, 0.4, 0, 0, 0.2],
  'vache_qui_rit_light': [600, 0.2, 20, 150, 2.5, 0, 0, 0.5],
  'mozzarella': [500, 0.4, 20, 76, 2.9, 0, 0.4, 2.3],
  'thon_huile': [13, 1.4, 31, 207, 0.9, 0, 2, 2.2],
  'sardines_boite': [380, 2.9, 39, 397, 1.3, 0, 4.8, 8.9],
  'poulet_tranches': [10, 0.7, 20, 300, 0.8, 0, 0, 0.3],
  'pain_son': [40, 3, 90, 300, 2, 0, 0, 0],
  'pain_mie_complet': [60, 2.5, 70, 250, 1.7, 0, 0, 0],
  'biscottes_completes': [60, 3, 100, 350, 2.5, 0, 0, 0],
  'galettes_riz': [11, 1.5, 130, 290, 3, 0, 0, 0],
  'belboula': [30, 2.5, 80, 280, 2, 0, 0, 0],
  'son_avoine': [58, 5.4, 235, 566, 3.1, 0, 0, 0],
  'muesli': [50, 3.5, 100, 400, 2.5, 1, 0, 0],
  'beurre_cacahuete': [45, 1.9, 160, 560, 2.7, 0, 0, 0],
  'graines_chia': [630, 7.7, 335, 407, 4.6, 1.6, 0, 0],
  'graines_lin': [255, 5.7, 392, 813, 4.3, 0.6, 0, 0],
  'graines_courge': [46, 8.8, 550, 800, 7.8, 2, 0, 0],
  'sauce_tomate': [36, 3, 42, 1000, 0.6, 22, 0, 0],
  'bouillon_cube': [60, 1, 20, 300, 0.2, 0, 0, 0],
  'epices': [300, 30, 250, 1500, 3, 10, 0, 0],
  'herbes': [70, 2, 30, 550, 0.5, 60, 0, 0],
  'sel': [24, 0.3, 1, 8, 0.1, 0, 0, 0],
  'the_menthe': [0, 0, 1, 20, 0, 0, 0, 0],
  'cafe': [2, 0, 3, 50, 0, 0, 0, 0],
};

/// Oméga 3 à longue chaîne (EPA + DHA), mg pour 100 g : surtout les poissons gras.
const _omega3 = <String, double>{
  'sardine': 1500, 'sardines_boite': 1000, 'dorade': 600, 'merlan': 250, 'thon_naturel': 250, 'thon_huile': 200,
  'crevettes': 300, 'oeuf': 50,
};

/// Apports en vitamines et minéraux d'une quantité d'aliment ou de complément.
Map<Micro, double> microsOf(String foodId, double grams) {
  final f = foodById[foodId];
  final k = grams / 100;
  final s = supplementById[foodId];
  if (s != null) {
    final doses = grams / s.doseG;
    return {
      Micro.fibres: (f?.fiber ?? 0) * k,
      for (final m in Micro.values.skip(1)) m: (s.micros[m.name] ?? 0) * doses,
    };
  }
  final v = _micros[foodId] ?? const [0, 0, 0, 0, 0, 0, 0, 0];
  return {
    Micro.fibres: (f?.fiber ?? 0) * k,
    for (var i = 0; i < 8; i++) Micro.values[i + 1]: v[i] * k,
    Micro.omega3: (_omega3[foodId] ?? 0) * k,
  };
}

/// Références nutritionnelles pour un adulte (ANSES / EFSA), selon le sexe et l'âge.
Map<Micro, double> microTargets(Profile p) {
  final man = p.sex == Sex.homme;
  final pregnant = p.has(Condition.grossesse);
  return {
    Micro.fibres: 30,
    Micro.calcium: p.age < 25 ? 1000 : 950,
    Micro.fer: man || p.age >= 50 ? 11 : 16,
    Micro.magnesium: man ? 420 : 360,
    Micro.potassium: 3500,
    Micro.zinc: man ? 11 : (pregnant ? 11 : 8),
    Micro.vitC: 110,
    Micro.vitD: 15,
    Micro.b12: pregnant ? 4.5 : 4,
    // ANSES : 250 mg d'EPA + 250 mg de DHA par jour.
    Micro.omega3: 500,
  };
}

/// Aliments les plus riches pour un micronutriment (pour 100 kcal), utilisés dans les idées.
double microDensity(String foodId, Micro m) {
  final f = foodById[foodId];
  if (f == null || f.kcal < 5) return 0;
  return microsOf(foodId, 100)[m]! / f.kcal * 100;
}

// ---------------------------------------------------------------------------
// Assiette
// ---------------------------------------------------------------------------

class PlateItem {
  const PlateItem(this.foodId, this.grams);
  final String foodId;
  final double grams;
  Food get food => foodById[foodId]!;
  FoodLook get look => lookOf(foodId);
  Macros get macros => macrosOf(food, grams);
  PlateItem withGrams(double g) => PlateItem(foodId, g);

  Map<String, dynamic> toJson() => {'f': foodId, 'g': grams};
  static PlateItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['f'];
    final g = j['g'];
    if (id is! String || g is! num || !foodById.containsKey(id) || g <= 0) return null;
    return PlateItem(id, g.toDouble());
  }
}

/// Assiettes du jour gardées dans le journal du jour : `plates: {'0': [{f, g}, ...]}` (index du repas).
Map<int, List<PlateItem>> readPlates(Object? raw) {
  final out = <int, List<PlateItem>>{};
  if (raw is! Map) return out;
  for (final e in raw.entries) {
    final i = int.tryParse('${e.key}');
    if (i == null || e.value is! List) continue;
    out[i] = [for (final j in e.value as List) ?PlateItem.fromJson(j)];
  }
  return out;
}

Map<String, dynamic> writePlates(Map<int, List<PlateItem>> plates) => {
      for (final e in plates.entries)
        if (e.value.isNotEmpty) '${e.key}': [for (final i in e.value) i.toJson()],
    };

Macros plateMacros(List<PlateItem> items) => items.fold(Macros.zero, (m, i) => m + i.macros);

Map<Micro, double> plateMicros(Iterable<PlateItem> items) {
  final out = {for (final m in Micro.values) m: 0.0};
  for (final i in items) {
    microsOf(i.foodId, i.grams).forEach((k, v) => out[k] = out[k]! + v);
  }
  return out;
}

double plateCostDh(List<PlateItem> items, String city) =>
    items.fold(0.0, (s, i) => s + ingredientCostDh(i.foodId, i.grams)) * cityPriceFactor(city);

/// Nom du repas composé pour le journal, ex. « Mon assiette : Blanc de poulet, Riz, Tomate ».
/// Gardé en français (le coach le lit aussi).
String plateLogName(List<PlateItem> items) {
  final names = <String>[];
  for (final i in [...items]..sort((a, b) => b.macros.kcal.compareTo(a.macros.kcal))) {
    final n = i.food.nameFr.replaceAll(RegExp(r' \(.*\)'), '');
    if (!names.contains(n)) names.add(n);
  }
  return 'Mon assiette : ${names.take(4).join(', ')}${names.length > 4 ? '…' : ''}';
}

/// Objectif d'un repas : part des objectifs du jour.
class MealGoal {
  const MealGoal(this.slot, this.share, this.kcal, this.protein, this.carbs, this.fat, this.budgetDh);
  final Slot slot;
  final double share;
  final double kcal, protein, carbs, fat;
  /// Part du budget repas du jour (null : pas de limite).
  final double? budgetDh;
}

List<MealGoal> mealGoals(Targets t, List<(Slot, double)> slots, {int? dailyBudgetDh}) {
  final total = slots.fold(0.0, (a, s) => a + s.$2);
  return [
    for (final (slot, share) in slots)
      () {
        final k = total <= 0 ? 0.0 : share / total;
        return MealGoal(slot, k, t.kcal * k, t.proteinG * k, t.carbsG * k, t.fatG * k, dailyBudgetDh == null ? null : dailyBudgetDh * k);
      }(),
  ];
}

/// Un aliment compatible avec la santé, les allergies et les aliments refusés du client.
bool foodAllowed(String foodId, Profile p) {
  final f = foodById[foodId];
  return f != null && foodIncompatibilities(f, p).isEmpty;
}

/// Idée pour compléter l'assiette : aliment, quantité proposée et raison.
class PlateIdea {
  const PlateIdea(this.foodId, this.grams, this.reason);
  final String foodId;
  final double grams;
  final String reason;
}

double _roundTo(double g, double step) => math.max(step, (g / step).round() * step);

/// Ce qui manque à l'assiette pour atteindre l'objectif du repas, et les aliments qui le comblent
/// (les moins chers d'abord quand le client a un budget). Ce ne sont que des idées : le client choisit.
List<PlateIdea> plateIdeas(List<PlateItem> items, MealGoal goal, Profile p, {Map<Micro, double>? dayMicros, int max = 6}) {
  final m = plateMacros(items);
  final kcalLeft = goal.kcal - m.kcal;
  if (kcalLeft < 40) return const [];
  final protLeft = goal.protein - m.protein;
  final carbLeft = goal.carbs - m.carbs;
  final fatLeft = goal.fat - m.fat;
  final inPlate = {for (final i in items) i.foodId};
  final allowed = foods.where((f) => !inPlate.contains(f.id) && foodLooks.containsKey(f.id) && lookOf(f.id).pantry != Pantry.extras && foodAllowed(f.id, p)).toList();
  final cheap = p.dailyFoodBudget != null;
  final ideas = <PlateIdea>[];
  // Petit-déjeuner, snack, shour : laitages, œufs et protéines prêtes à manger plutôt que viande ou légumineuses.
  final light = goal.slot == Slot.petitDej || goal.slot == Slot.snack || goal.slot == Slot.shour;

  void pick(Iterable<Food> pool, double Function(Food) score, double Function(Food) grams, String Function(Food) reason, int n) {
    final sorted = pool.toList()..sort((a, b) => score(a).compareTo(score(b)));
    for (final f in sorted.take(n)) {
      final look = lookOf(f.id);
      final g = _roundTo(grams(f).clamp(look.step, math.max(look.step, look.portion * 2)), look.step);
      ideas.add(PlateIdea(f.id, g, reason(f)));
    }
  }

  // Protéines d'abord (ce qui manque le plus souvent), au meilleur prix si budget.
  if (protLeft >= 8) {
    const ready = {'oeuf', 'blanc_oeuf', 'poulet_tranches', 'thon_naturel', 'thon_huile'};
    final pool = allowed.where((f) => f.kcal > 0 && f.protein * 4 >= 0.3 * f.kcal && (!light || lookOf(f.id).pantry == Pantry.laitages || ready.contains(f.id)));
    pick(
      pool,
      (f) => cheap ? (pricePerKgDh[f.id] ?? 50) / f.protein : -f.protein * 4 / f.kcal,
      (f) => math.min(protLeft / f.protein * 100, kcalLeft * 0.6 / f.kcal * 100),
      (f) => cheap ? tr('+${math.min(protLeft, kcalLeft * 0.6 / f.kcal * f.protein).round()} g de protéines, pas cher') : tr('Il manque ${protLeft.round()} g de protéines'),
      3,
    );
  }
  // Légumes s'il n'y en a pas (fibres, vitamines) — sauf au petit-déjeuner et au snack.
  if (!items.any((i) => i.look.pantry == Pantry.legumes) && !light) {
    pick(
      allowed.where((f) => lookOf(f.id).pantry == Pantry.legumes && f.id != 'olives'),
      (f) => -(microDensity(f.id, Micro.vitC) + microDensity(f.id, Micro.magnesium) / 10),
      (f) => lookOf(f.id).portion,
      (_) => tr('Fibres et vitamines'),
      2,
    );
  }
  if (carbLeft >= 15) {
    final pool = allowed.where((f) => f.kcal > 0 && f.carbs * 4 >= 0.6 * f.kcal && (lookOf(f.id).pantry == Pantry.feculents || lookOf(f.id).pantry == Pantry.fruits || (!light && lookOf(f.id).pantry == Pantry.legumineuses)));
    pick(
      pool,
      (f) => -(f.fiber / math.max(1, f.carbs)) + (f.gi == GI.haut ? 0.2 : 0),
      (f) => math.min(carbLeft / f.carbs * 100, kcalLeft / f.kcal * 100),
      (_) => tr('Il manque ${carbLeft.round()} g de glucides'),
      2,
    );
  }
  if (fatLeft >= 6) {
    pick(
      allowed.where((f) => lookOf(f.id).pantry == Pantry.gras),
      (f) => f.id.startsWith('huile') ? 0 : 1,
      (f) => math.min(fatLeft / f.fat * 100, kcalLeft / f.kcal * 100),
      (_) => tr('Il manque ${fatLeft.round()} g de lipides'),
      1,
    );
  }
  // Micronutriment le plus en retard sur la journée.
  if (dayMicros != null && ideas.length < max) {
    final t = microTargets(p);
    final worst = [Micro.magnesium, Micro.fer, Micro.calcium, Micro.vitC, Micro.potassium]
      ..sort((a, b) => (dayMicros[a]! / t[a]!).compareTo(dayMicros[b]! / t[b]!));
    final w = worst.first;
    if (dayMicros[w]! < t[w]! * 0.8) {
      pick(
        allowed.where((f) => !ideas.any((i) => i.foodId == f.id) && microDensity(f.id, w) > 0),
        (f) => -microDensity(f.id, w),
        (f) => math.min(lookOf(f.id).portion, kcalLeft / math.max(1, f.kcal) * 100),
        (_) => tr('Riche en : ${w.label}'),
        1,
      );
    }
  }
  final seen = <String>{};
  return [for (final i in ideas) if (seen.add(i.foodId)) i].take(max).toList();
}

/// Nom court d'une assiette pour l'onglet Jour et le widget, ex. « Blanc de poulet, Riz, Tomate ».
String plateShortName(List<PlateItem> items) {
  final names = <String>[];
  for (final i in [...items]..sort((a, b) => b.macros.kcal.compareTo(a.macros.kcal))) {
    final n = i.food.name.replaceAll(RegExp(r' \(.*\)'), '');
    if (!names.contains(n)) names.add(n);
  }
  return names.take(3).join(', ');
}

/// Repas du jour pour l'onglet Jour et le widget : l'assiette composée, sinon « à composer ».
List<(Slot, String, int)> dayMealsSummary(List<(Slot, int)> slots, Object? rawPlates) {
  final plates = readPlates(rawPlates);
  return [
    for (var i = 0; i < slots.length; i++)
      plates[i]?.isNotEmpty == true
          ? (slots[i].$1, plateShortName(plates[i]!), plateMacros(plates[i]!).kcal.round())
          : (slots[i].$1, tr('à composer'), slots[i].$2),
  ];
}
