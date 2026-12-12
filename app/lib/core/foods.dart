// Base d'aliments vendus au Maroc, tous halal. Valeurs pour 100 g (cuits si précisé),
// moyennes issues des tables de composition (CIQUAL / USDA), arrondies.
import 'package:coach212/l10n/l10n.dart';
import 'models.dart';
import 'supplements.dart';

enum GI { bas, moyen, haut }

class Food {
  const Food(this.id, this.nameFr, this.kcal, this.protein, this.carbs, this.fat,
      {this.fiber = 0, this.sodiumMg = 0, this.allergens = const {}, this.highFodmap = false,
      this.gi = GI.bas, this.refluxTrigger = false, String? unit}) : unitFr = unit;
  final String id;
  final String nameFr;
  String get name => tr(nameFr);
  final double kcal;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;
  final double sodiumMg;
  final Set<Allergen> allergens;
  final bool highFodmap;
  final GI gi;
  final bool refluxTrigger;
  /// Repère pratique, ex. « 1 œuf ≈ 55 g ».
  final String? unitFr;
  String? get unit => unitFr == null ? null : tr(unitFr!);

  /// Très salé : plus de 600 mg de sodium pour 100 g.
  bool get salty => sodiumMg >= 600;
}

const _g = {Allergen.gluten};
const _l = {Allergen.lactose};

const foods = <Food>[
  // --- Protéines animales ---
  Food('poulet_blanc', 'Blanc de poulet (cuit)', 165, 31, 0, 3.6, sodiumMg: 74),
  Food('poulet_cuisse', 'Cuisse de poulet sans peau (cuite)', 190, 26, 0, 9, sodiumMg: 90),
  Food('dinde', 'Escalope de dinde (cuite)', 135, 29, 0, 2, sodiumMg: 70),
  Food('boeuf_maigre', 'Bœuf maigre (cuit)', 200, 29, 0, 9, sodiumMg: 65),
  Food('viande_hachee', 'Viande hachée 5 % MG (cuite)', 170, 26, 0, 7, sodiumMg: 70),
  Food('agneau', 'Agneau (cuit)', 260, 25, 0, 17, sodiumMg: 70),
  Food('foie', 'Foie de veau (cuit)', 175, 27, 4, 5, sodiumMg: 75),
  Food('oeuf', 'Œuf entier', 143, 12.6, 0.7, 9.5, sodiumMg: 140, allergens: {Allergen.oeuf}, unit: '1 œuf ≈ 55 g'),
  Food('blanc_oeuf', 'Blanc d\'œuf', 52, 11, 0.7, 0.2, sodiumMg: 166, allergens: {Allergen.oeuf}, unit: '1 blanc ≈ 33 g'),
  Food('sardine', 'Sardine fraîche grillée', 210, 25, 0, 12, sodiumMg: 300, allergens: {Allergen.poisson}),
  Food('merlan', 'Merlan (cuit)', 90, 20, 0, 1, sodiumMg: 90, allergens: {Allergen.poisson}),
  Food('dorade', 'Dorade (cuite)', 130, 24, 0, 4, sodiumMg: 80, allergens: {Allergen.poisson}),
  Food('thon_naturel', 'Thon au naturel (boîte, égoutté)', 116, 26, 0, 1, sodiumMg: 330, allergens: {Allergen.poisson}),
  Food('crevettes', 'Crevettes (cuites)', 99, 24, 0.2, 0.3, sodiumMg: 400, allergens: {Allergen.fruitsMer}),
  Food('khlii', 'Khlii', 450, 30, 0, 36, sodiumMg: 1500, refluxTrigger: true),
  Food('cachir', 'Cachir de dinde (halal)', 180, 14, 4, 12, sodiumMg: 1000),

  // --- Produits laitiers ---
  Food('lben', 'Lben', 40, 3.2, 4.5, 1, sodiumMg: 45, allergens: _l, highFodmap: true, unit: '1 verre ≈ 250 g'),
  Food('raib', 'Raïb nature', 75, 3.3, 10, 2.5, sodiumMg: 45, allergens: _l, highFodmap: true, unit: '1 pot ≈ 110 g'),
  Food('yaourt_nature', 'Yaourt nature', 60, 4, 5, 2.8, sodiumMg: 50, allergens: _l, highFodmap: true, unit: '1 pot ≈ 110 g'),
  Food('yaourt_grec', 'Yaourt type grec / skyr', 65, 10, 4, 0.5, sodiumMg: 40, allergens: _l, unit: '1 pot ≈ 140 g'),
  Food('lait_demi', 'Lait demi-écrémé', 46, 3.3, 4.8, 1.5, sodiumMg: 44, allergens: _l, highFodmap: true),
  Food('lait_sans_lactose', 'Lait sans lactose', 46, 3.3, 4.8, 1.5, sodiumMg: 44),
  Food('jben', 'Jben (fromage frais)', 100, 10, 3, 5.5, sodiumMg: 350, allergens: _l),
  Food('fromage_frais_0', 'Fromage frais 0 %', 50, 8, 4, 0.2, sodiumMg: 40, allergens: _l, highFodmap: true),
  Food('fromage_portion', 'Fromage fondu en portion (La Vache qui rit, Kiri…)', 240, 10, 6, 19, sodiumMg: 900, allergens: _l, unit: '1 portion ≈ 17 g'),
  Food('edam', 'Edam', 330, 26, 0, 25, sodiumMg: 800, allergens: _l),

  // --- Féculents et céréales ---
  Food('pain_complet', 'Pain complet', 245, 9, 41, 3.5, fiber: 7, sodiumMg: 450, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('pain_orge', 'Pain d\'orge (khobz chaïr)', 250, 8, 47, 2.5, fiber: 8, sodiumMg: 400, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('pain_blanc', 'Pain blanc (khobz)', 270, 8.5, 54, 1.5, fiber: 2.5, sodiumMg: 500, allergens: _g, highFodmap: true, gi: GI.haut),
  Food('msemen', 'Msemen', 330, 7, 45, 13, fiber: 2, sodiumMg: 450, allergens: _g, highFodmap: true, gi: GI.haut, refluxTrigger: true, unit: '1 msemen ≈ 80 g'),
  Food('baghrir', 'Baghrir', 190, 6, 38, 1.5, fiber: 2, sodiumMg: 350, allergens: _g, highFodmap: true, gi: GI.haut, unit: '1 baghrir ≈ 60 g'),
  Food('harcha', 'Harcha', 350, 7, 50, 13, fiber: 3, sodiumMg: 380, allergens: _g, gi: GI.haut, unit: '1 harcha ≈ 70 g'),
  Food('avoine', 'Flocons d\'avoine', 370, 13, 60, 7, fiber: 10, sodiumMg: 5, gi: GI.bas),
  Food('riz_cru', 'Riz blanc (cru)', 355, 7, 79, 0.6, fiber: 1, sodiumMg: 2, gi: GI.haut),
  Food('riz_complet_cru', 'Riz complet (cru)', 350, 7.5, 74, 2.7, fiber: 3.5, sodiumMg: 4, gi: GI.moyen),
  Food('couscous_cru', 'Semoule de couscous (crue)', 360, 12, 73, 1.5, fiber: 4, sodiumMg: 10, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('couscous_complet_cru', 'Couscous complet / orge (cru)', 340, 12, 66, 2, fiber: 9, sodiumMg: 10, allergens: _g, highFodmap: true, gi: GI.bas),
  Food('pates_crues', 'Pâtes (crues)', 355, 12, 72, 1.5, fiber: 3, sodiumMg: 5, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('vermicelle', 'Vermicelles (crus)', 355, 12, 73, 1.5, fiber: 3, sodiumMg: 5, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('pomme_terre', 'Pomme de terre (cuite à l\'eau)', 80, 2, 17, 0.1, fiber: 1.8, sodiumMg: 5, gi: GI.haut),
  Food('patate_douce', 'Patate douce (cuite)', 90, 2, 20, 0.2, fiber: 3, sodiumMg: 35, gi: GI.moyen),
  Food('semoule_fine', 'Semoule fine (crue)', 360, 12, 73, 1.2, fiber: 4, sodiumMg: 5, allergens: _g, highFodmap: true, gi: GI.haut),
  Food('quinoa_cru', 'Quinoa (cru)', 368, 14, 64, 6, fiber: 7, sodiumMg: 5, gi: GI.bas),

  // --- Légumineuses ---
  Food('lentilles_crues', 'Lentilles (crues)', 330, 24, 50, 1, fiber: 11, sodiumMg: 6, highFodmap: true, gi: GI.bas),
  Food('pois_chiches_cuits', 'Pois chiches (cuits)', 140, 8, 20, 2.5, fiber: 7, sodiumMg: 10, highFodmap: true, gi: GI.bas),
  Food('haricots_blancs_crus', 'Haricots blancs secs (loubia, crus)', 300, 21, 45, 1.5, fiber: 17, sodiumMg: 15, highFodmap: true, gi: GI.bas),
  Food('feves_seches', 'Fèves sèches (bissara, crues)', 340, 26, 50, 1.5, fiber: 20, sodiumMg: 15, highFodmap: true, gi: GI.bas),

  // --- Légumes ---
  Food('tomate', 'Tomate', 18, 0.9, 3.5, 0.2, fiber: 1.2, sodiumMg: 5, refluxTrigger: true),
  Food('concombre', 'Concombre', 15, 0.7, 3, 0.1, fiber: 0.5, sodiumMg: 2),
  Food('courgette', 'Courgette', 17, 1.2, 3, 0.3, fiber: 1, sodiumMg: 8),
  Food('carotte', 'Carotte', 41, 0.9, 10, 0.2, fiber: 2.8, sodiumMg: 69),
  Food('oignon', 'Oignon', 40, 1.1, 9, 0.1, fiber: 1.7, sodiumMg: 4, highFodmap: true, refluxTrigger: true),
  Food('poivron', 'Poivron', 26, 1, 6, 0.3, fiber: 2, sodiumMg: 4),
  Food('aubergine', 'Aubergine', 25, 1, 6, 0.2, fiber: 3, sodiumMg: 2),
  Food('haricots_verts', 'Haricots verts', 31, 1.8, 7, 0.2, fiber: 3, sodiumMg: 6),
  Food('epinards', 'Épinards', 23, 2.9, 3.6, 0.4, fiber: 2.2, sodiumMg: 79),
  Food('navet', 'Navet', 28, 0.9, 6, 0.1, fiber: 1.8, sodiumMg: 67),
  Food('chou', 'Chou', 25, 1.3, 6, 0.1, fiber: 2.5, sodiumMg: 18, highFodmap: true),
  Food('potiron', 'Potiron (gar3a)', 26, 1, 6.5, 0.1, fiber: 0.5, sodiumMg: 1),
  Food('petits_pois', 'Petits pois', 81, 5.4, 14, 0.4, fiber: 5, sodiumMg: 5, highFodmap: true),
  Food('salade_verte', 'Salade verte (laitue)', 15, 1.4, 2.9, 0.2, fiber: 1.3, sodiumMg: 28),
  Food('artichaut', 'Fond d\'artichaut', 47, 3.3, 10, 0.2, fiber: 5, sodiumMg: 94, highFodmap: true),
  Food('olives', 'Olives vertes', 145, 1, 4, 15, fiber: 3, sodiumMg: 1500, refluxTrigger: false, unit: '10 olives ≈ 40 g'),
  Food('citron_confit', 'Citron confit', 30, 0.5, 5, 0.5, sodiumMg: 2500, refluxTrigger: true),

  // --- Fruits ---
  Food('dattes', 'Dattes (Mejhoul / Boufeggous)', 280, 2.5, 66, 0.4, fiber: 7, sodiumMg: 2, highFodmap: true, gi: GI.moyen, unit: '1 datte ≈ 10 g (Mejhoul ≈ 20 g)'),
  Food('banane', 'Banane', 89, 1.1, 23, 0.3, fiber: 2.6, sodiumMg: 1, gi: GI.moyen, unit: '1 banane ≈ 120 g'),
  Food('orange', 'Orange', 47, 0.9, 12, 0.1, fiber: 2.4, sodiumMg: 0, refluxTrigger: true, unit: '1 orange ≈ 150 g'),
  Food('pomme', 'Pomme', 52, 0.3, 14, 0.2, fiber: 2.4, sodiumMg: 1, highFodmap: true, unit: '1 pomme ≈ 150 g'),
  Food('fraises', 'Fraises', 32, 0.7, 7.7, 0.3, fiber: 2, sodiumMg: 1),
  Food('pasteque', 'Pastèque', 30, 0.6, 7.6, 0.2, fiber: 0.4, sodiumMg: 1, highFodmap: true, gi: GI.haut),
  Food('figues', 'Figues fraîches', 74, 0.8, 19, 0.3, fiber: 3, sodiumMg: 1, highFodmap: true),
  Food('avocat', 'Avocat', 160, 2, 9, 15, fiber: 7, sodiumMg: 7, highFodmap: true),
  Food('raisin', 'Raisin', 69, 0.7, 18, 0.2, fiber: 0.9, sodiumMg: 2, gi: GI.moyen),
  Food('kiwi', 'Kiwi', 61, 1.1, 15, 0.5, fiber: 3, sodiumMg: 3),

  // --- Matières grasses, oléagineux ---
  Food('huile_olive', 'Huile d\'olive', 900, 0, 0, 100, unit: '1 c. à soupe ≈ 10 g'),
  Food('huile_argan', 'Huile d\'argan', 900, 0, 0, 100, unit: '1 c. à soupe ≈ 10 g'),
  Food('beurre', 'Beurre', 745, 0.7, 0.6, 82, sodiumMg: 10, allergens: _l),
  Food('amandes', 'Amandes', 580, 21, 22, 50, fiber: 12, sodiumMg: 1, allergens: {Allergen.fruitsCoque}, unit: '10 amandes ≈ 12 g'),
  Food('noix', 'Noix', 655, 15, 14, 65, fiber: 7, sodiumMg: 2, allergens: {Allergen.fruitsCoque}),
  Food('cacahuetes', 'Cacahuètes nature', 570, 26, 16, 49, fiber: 8, sodiumMg: 6, allergens: {Allergen.arachide}),
  Food('amlou', 'Amlou', 600, 14, 25, 50, fiber: 6, sodiumMg: 5, allergens: {Allergen.fruitsCoque}, unit: '1 c. à soupe ≈ 15 g'),
  Food('sesame', 'Graines de sésame', 570, 18, 23, 50, fiber: 12, sodiumMg: 11, allergens: {Allergen.sesame}),
  Food('miel', 'Miel', 305, 0.3, 82, 0, sodiumMg: 4, highFodmap: true, gi: GI.moyen, unit: '1 c. à café ≈ 7 g'),

  // --- Produits du commerce marocain (valeurs moyennes d'étiquette, à vérifier sur l'emballage) ---
  // Laitages et fromages
  Food('skyr', 'Skyr nature 0 %', 60, 11, 4, 0.2, sodiumMg: 40, allergens: _l, unit: '1 pot ≈ 140 g'),
  Food('yaourt_proteine', 'Yaourt protéiné nature (type HiPRO)', 55, 10, 3.5, 0.2, sodiumMg: 45, allergens: _l, unit: '1 pot ≈ 160 g'),
  Food('perly', 'Perly nature (fromage frais)', 90, 7, 6, 4, sodiumMg: 40, allergens: _l, highFodmap: true, unit: '1 pot ≈ 80 g'),
  Food('cottage', 'Cottage cheese (fromage blanc granulé)', 98, 11, 3.4, 4.3, sodiumMg: 360, allergens: _l, unit: '1 pot ≈ 200 g'),
  Food('raibi', 'Raïbi Jamila', 85, 3, 13.5, 2.2, sodiumMg: 45, allergens: _l, highFodmap: true, gi: GI.moyen, unit: '1 pot ≈ 100 g'),
  Food('yaourt_a_boire', 'Yaourt à boire (Danup, Yawmy…)', 80, 2.8, 13, 1.8, sodiumMg: 45, allergens: _l, highFodmap: true, gi: GI.moyen, unit: '1 bouteille ≈ 180 g'),
  Food('vache_qui_rit_light', 'La Vache qui rit Light', 145, 13, 7, 7, sodiumMg: 800, allergens: _l, unit: '1 portion ≈ 16 g'),
  Food('mozzarella', 'Mozzarella', 250, 18, 2, 19, sodiumMg: 450, allergens: _l, unit: '1 boule ≈ 125 g'),
  // Protéines en conserve et tranches
  Food('thon_huile', 'Thon à l\'huile (boîte, égoutté)', 190, 26, 0, 9.5, sodiumMg: 350, allergens: {Allergen.poisson}, unit: '1 boîte ≈ 110 g égouttée'),
  Food('sardines_boite', 'Sardines en boîte à l\'huile (égouttées)', 210, 24, 0, 12, sodiumMg: 400, allergens: {Allergen.poisson}, unit: '1 boîte ≈ 90 g égouttée'),
  Food('poulet_tranches', 'Blanc de poulet / dinde en tranches (halal)', 110, 20, 2, 2.5, sodiumMg: 900, unit: '1 tranche ≈ 20 g'),
  // Céréales, pains et sources de fibres
  Food('pain_son', 'Pain au son (khobz nkhala)', 230, 9, 40, 3, fiber: 9, sodiumMg: 450, allergens: _g, highFodmap: true, gi: GI.moyen),
  Food('pain_mie_complet', 'Pain de mie complet', 250, 9, 43, 4, fiber: 6, sodiumMg: 450, allergens: _g, highFodmap: true, gi: GI.moyen, unit: '1 tranche ≈ 25 g'),
  Food('biscottes_completes', 'Biscottes complètes', 400, 12, 68, 6, fiber: 10, sodiumMg: 500, allergens: _g, highFodmap: true, gi: GI.moyen, unit: '1 biscotte ≈ 9 g'),
  Food('galettes_riz', 'Galettes de riz soufflé', 385, 8, 80, 3, fiber: 3, sodiumMg: 20, gi: GI.haut, unit: '1 galette ≈ 9 g'),
  Food('belboula', 'Belboula (orge concassée, crue)', 345, 10, 68, 2, fiber: 12, sodiumMg: 10, allergens: _g, highFodmap: true, gi: GI.bas),
  Food('son_avoine', 'Son d\'avoine', 370, 17, 50, 7, fiber: 15, sodiumMg: 5, gi: GI.bas, unit: '1 c. à soupe ≈ 10 g'),
  Food('muesli', 'Muesli sans sucre ajouté', 360, 10, 60, 6, fiber: 8, sodiumMg: 20, allergens: _g, highFodmap: true, gi: GI.moyen),
  // Graines et matières grasses
  Food('beurre_cacahuete', 'Beurre de cacahuète sans sucre', 600, 25, 14, 50, fiber: 7, sodiumMg: 15, allergens: {Allergen.arachide}, unit: '1 c. à soupe ≈ 15 g'),
  Food('graines_chia', 'Graines de chia', 490, 17, 8, 31, fiber: 34, sodiumMg: 15, unit: '1 c. à soupe ≈ 12 g'),
  Food('graines_lin', 'Graines de lin', 530, 18, 2, 42, fiber: 27, sodiumMg: 30, unit: '1 c. à soupe ≈ 10 g'),
  Food('graines_courge', 'Graines de courge', 560, 30, 10, 49, fiber: 6, sodiumMg: 10, unit: '1 poignée ≈ 30 g'),
  Food('huile_tournesol', 'Huile de tournesol', 900, 0, 0, 100, unit: '1 c. à soupe ≈ 10 g'),


  Food('sauce_tomate', 'Concentré de tomate', 80, 4, 15, 0.5, fiber: 4, sodiumMg: 60, refluxTrigger: true),
  Food('bouillon_cube', 'Bouillon cube', 230, 10, 15, 15, sodiumMg: 20000),
  Food('epices', 'Épices (cumin, paprika, curcuma, gingembre)', 300, 12, 50, 12, fiber: 30, sodiumMg: 50),
  Food('herbes', 'Herbes fraîches (coriandre, persil)', 30, 3, 4, 0.7, fiber: 3, sodiumMg: 50),
  Food('sel', 'Sel', 0, 0, 0, 0, sodiumMg: 39000),
  Food('the_menthe', 'Thé à la menthe sans sucre', 1, 0, 0.2, 0, refluxTrigger: true),
  Food('cafe', 'Café noir', 2, 0.1, 0, 0, refluxTrigger: true),
];

/// Produits du commerce marocain : proposés aussi en remplacement d'un aliment d'un autre groupe
/// qui apporte le même nutriment principal (voir food_alternatives.dart).
const commercialProducts = {
  'skyr', 'yaourt_proteine', 'perly', 'cottage', 'raibi', 'yaourt_a_boire', 'vache_qui_rit_light', 'mozzarella',
  'lben', 'raib', 'yaourt_grec', 'jben', 'edam',
  'thon_huile', 'thon_naturel', 'sardines_boite', 'poulet_tranches',
  'pain_son', 'pain_mie_complet', 'biscottes_completes', 'galettes_riz', 'belboula', 'son_avoine', 'muesli', 'avoine',
  'beurre_cacahuete', 'graines_chia', 'graines_lin', 'graines_courge', 'amlou',
};

/// Aliments de la base et compléments alimentaires (voir supplements.dart), par identifiant.
final Map<String, Food> foodById = {for (final f in foods) f.id: f, for (final f in supplementFoods) f.id: f};
