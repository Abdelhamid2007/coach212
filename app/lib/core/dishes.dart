// Plats et snacks marocains de départ (portion de base ~500-600 kcal pour un repas).
// Le planificateur ajuste les grammages à l'objectif de chaque client.
import 'package:coach212/l10n/l10n.dart';
import 'foods.dart';
import 'models.dart';

class Ingredient {
  const Ingredient(this.foodId, this.grams, {this.replaces, this.originalGrams, this.aiReason});
  final String foodId;
  final double grams;
  /// Aliment ajouté par le coach IA (protéines, micronutriments) : la raison affichée au client.
  final String? aiReason;
  /// Aliment d'origine quand le client a choisi une alternative (voir food_alternatives.dart).
  final String? replaces;
  final double? originalGrams;
  Food get food => foodById[foodId]!;
  Food? get replacedFood => replaces == null ? null : foodById[replaces];

  Map<String, dynamic> toJson() => {'foodId': foodId, 'grams': grams};
  factory Ingredient.fromJson(Map<String, dynamic> j) => Ingredient(j['foodId'] as String, (j['grams'] as num).toDouble());
}

class Macros {
  const Macros(this.kcal, this.protein, this.carbs, this.fat, this.fiber, this.sodiumMg);
  final double kcal, protein, carbs, fat, fiber, sodiumMg;
  static const zero = Macros(0, 0, 0, 0, 0, 0);
  Macros operator +(Macros o) =>
      Macros(kcal + o.kcal, protein + o.protein, carbs + o.carbs, fat + o.fat, fiber + o.fiber, sodiumMg + o.sodiumMg);
  Macros scale(double k) => Macros(kcal * k, protein * k, carbs * k, fat * k, fiber * k, sodiumMg * k);
  double get saltG => sodiumMg / 400;
}

Macros macrosOf(Food f, double grams) {
  final k = grams / 100;
  return Macros(f.kcal * k, f.protein * k, f.carbs * k, f.fat * k, f.fiber * k, f.sodiumMg * k);
}

class Dish {
  const Dish({
    required this.id,
    required String name,
    required this.slots,
    required this.ingredients,
    String description = '',
    this.photoUrl,
    this.custom = false,
  }) : nameFr = name, descriptionFr = description;
  final String id;
  final String nameFr;
  String get name => tr(nameFr);
  final Set<Slot> slots;
  final List<Ingredient> ingredients;
  final String descriptionFr;
  String get description => tr(descriptionFr);
  final String? photoUrl;
  /// Plat créé par le coach.
  final bool custom;

  Macros get macros => ingredients.fold(Macros.zero, (m, i) => m + macrosOf(i.food, i.grams));
  Set<Allergen> get allergens => {for (final i in ingredients) ...i.food.allergens};
  bool get highFodmap => ingredients.any((i) => i.food.highFodmap && i.grams >= 20);
  bool get refluxTrigger => ingredients.any((i) => i.food.refluxTrigger && i.grams >= 30);
  bool get highGI => ingredients.any((i) => i.food.gi == GI.haut && i.grams >= 40);
  bool get salty => macros.sodiumMg > 900;

  Dish copyWith({String? photoUrl, List<Ingredient>? ingredients, String? name}) => Dish(
        id: id, name: name ?? nameFr, slots: slots, ingredients: ingredients ?? this.ingredients,
        description: descriptionFr, photoUrl: photoUrl ?? this.photoUrl, custom: custom,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'name': nameFr, 'slots': slots.map((s) => s.name).toList(),
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
        'description': descriptionFr, 'photoUrl': photoUrl,
      };
  factory Dish.fromJson(Map<String, dynamic> j) => Dish(
        id: j['id'] as String,
        name: j['name'] as String,
        slots: {for (final s in (j['slots'] as List? ?? [])) ...Slot.values.where((v) => v.name == s)},
        ingredients: (j['ingredients'] as List? ?? [])
            .map((e) => Ingredient.fromJson(e as Map<String, dynamic>))
            .where((i) => foodById.containsKey(i.foodId))
            .toList(),
        description: j['description'] as String? ?? '',
        photoUrl: j['photoUrl'] as String?,
        custom: true,
      );
}

const _main = {Slot.dejeuner, Slot.diner};
const _bf = {Slot.petitDej, Slot.shour};
const _snack = {Slot.snack};


const starterDishes = <Dish>[
  // ---------- Petit-déjeuner / shour ----------
  Dish(id: 'bf_omelette_pain', name: 'Omelette aux herbes, pain complet et tomate', slots: _bf, ingredients: [
    Ingredient('oeuf', 110), Ingredient('blanc_oeuf', 66), Ingredient('pain_complet', 60), Ingredient('tomate', 80), Ingredient('herbes', 10), Ingredient('huile_olive', 5),
  ]),
  Dish(id: 'bf_avoine_lben', name: 'Avoine au lben, banane et amandes', slots: _bf, ingredients: [
    Ingredient('avoine', 60), Ingredient('lben', 250), Ingredient('banane', 100), Ingredient('amandes', 15),
  ]),
  Dish(id: 'bf_avoine_lait_sl', name: 'Porridge d\'avoine au lait sans lactose et fraises', slots: _bf, ingredients: [
    Ingredient('avoine', 60), Ingredient('lait_sans_lactose', 250), Ingredient('fraises', 120), Ingredient('noix', 10),
  ]),
  Dish(id: 'bf_jben_pain', name: 'Pain d\'orge, jben, olives et concombre', slots: _bf, ingredients: [
    Ingredient('pain_orge', 80), Ingredient('jben', 80), Ingredient('olives', 20), Ingredient('concombre', 100), Ingredient('huile_olive', 5),
  ]),
  Dish(id: 'bf_msemen_light', name: 'Msemen (1), œufs durs et thé sans sucre', slots: _bf, ingredients: [
    Ingredient('msemen', 80), Ingredient('oeuf', 110), Ingredient('the_menthe', 200),
  ]),
  Dish(id: 'bf_baghrir', name: 'Baghrir, fromage frais 0 % et miel', slots: _bf, ingredients: [
    Ingredient('baghrir', 120), Ingredient('fromage_frais_0', 150), Ingredient('miel', 10),
  ]),
  Dish(id: 'bf_bissara', name: 'Bissara, filet d\'huile d\'olive et pain d\'orge', slots: {Slot.petitDej, Slot.shour, Slot.diner}, ingredients: [
    Ingredient('feves_seches', 80), Ingredient('huile_olive', 10), Ingredient('pain_orge', 50), Ingredient('epices', 2), Ingredient('sel', 1),
  ]),
  Dish(id: 'bf_skyr_fruits', name: 'Yaourt grec, kiwi et flocons d\'avoine', slots: _bf, ingredients: [
    Ingredient('yaourt_grec', 200), Ingredient('kiwi', 150), Ingredient('avoine', 40), Ingredient('noix', 10),
  ]),
  Dish(id: 'bf_patate_oeufs', name: 'Œufs brouillés, patate douce et épinards', slots: _bf, ingredients: [
    Ingredient('oeuf', 110), Ingredient('blanc_oeuf', 66), Ingredient('patate_douce', 150), Ingredient('epinards', 80), Ingredient('huile_olive', 5),
  ]),

  // ---------- Repas principaux ----------
  Dish(id: 'tajine_poulet_citron', name: 'Tajine de poulet, citron confit et olives (version légère)', slots: _main, ingredients: [
    Ingredient('poulet_cuisse', 180), Ingredient('oignon', 60), Ingredient('olives', 25), Ingredient('citron_confit', 10), Ingredient('huile_olive', 10), Ingredient('epices', 3), Ingredient('pain_complet', 60),
  ]),
  Dish(id: 'tajine_kefta', name: 'Tajine kefta aux œufs et tomates', slots: _main, ingredients: [
    Ingredient('viande_hachee', 150), Ingredient('oeuf', 55), Ingredient('tomate', 200), Ingredient('oignon', 30), Ingredient('huile_olive', 5), Ingredient('epices', 3), Ingredient('pain_complet', 60),
  ]),
  Dish(id: 'tajine_poisson', name: 'Tajine de merlan aux légumes et chermoula', slots: _main, ingredients: [
    Ingredient('merlan', 200), Ingredient('pomme_terre', 150), Ingredient('poivron', 80), Ingredient('tomate', 100), Ingredient('carotte', 60), Ingredient('herbes', 15), Ingredient('huile_olive', 10), Ingredient('epices', 3),
  ]),
  Dish(id: 'tajine_legumes_boeuf', name: 'Tajine de bœuf aux légumes de saison', slots: _main, ingredients: [
    Ingredient('boeuf_maigre', 150), Ingredient('carotte', 100), Ingredient('courgette', 100), Ingredient('navet', 80), Ingredient('pomme_terre', 120), Ingredient('huile_olive', 8), Ingredient('epices', 3),
  ]),
  Dish(id: 'couscous_poulet', name: 'Couscous au poulet et sept légumes', slots: _main, ingredients: [
    Ingredient('couscous_cru', 70), Ingredient('poulet_blanc', 150), Ingredient('carotte', 80), Ingredient('courgette', 80), Ingredient('navet', 60), Ingredient('potiron', 80), Ingredient('chou', 50), Ingredient('pois_chiches_cuits', 30), Ingredient('huile_olive', 5), Ingredient('epices', 3),
  ]),
  Dish(id: 'couscous_orge_boeuf', name: 'Couscous d\'orge (belboula) au bœuf et légumes', slots: _main, ingredients: [
    Ingredient('couscous_complet_cru', 70), Ingredient('boeuf_maigre', 130), Ingredient('carotte', 80), Ingredient('courgette', 80), Ingredient('potiron', 80), Ingredient('huile_olive', 5), Ingredient('epices', 3),
  ]),
  Dish(id: 'loubia', name: 'Loubia (haricots blancs à la tomate) et pain d\'orge', slots: _main, ingredients: [
    Ingredient('haricots_blancs_crus', 80), Ingredient('tomate', 150), Ingredient('sauce_tomate', 15), Ingredient('oignon', 30), Ingredient('huile_olive', 8), Ingredient('epices', 3), Ingredient('pain_orge', 40), Ingredient('sel', 1),
  ]),
  Dish(id: 'adas', name: 'Lentilles (adas) aux carottes et œuf dur', slots: _main, ingredients: [
    Ingredient('lentilles_crues', 80), Ingredient('carotte', 80), Ingredient('tomate', 100), Ingredient('oignon', 30), Ingredient('huile_olive', 8), Ingredient('oeuf', 55), Ingredient('epices', 3), Ingredient('sel', 1),
  ]),
  Dish(id: 'poulet_riz_salade', name: 'Poulet grillé, riz et salade marocaine', slots: _main, ingredients: [
    Ingredient('poulet_blanc', 160), Ingredient('riz_cru', 70), Ingredient('tomate', 100), Ingredient('concombre', 100), Ingredient('oignon', 20), Ingredient('huile_olive', 10), Ingredient('herbes', 10),
  ]),
  Dish(id: 'poulet_patate', name: 'Poulet chermoula, patate douce rôtie et haricots verts', slots: _main, ingredients: [
    Ingredient('poulet_blanc', 160), Ingredient('patate_douce', 200), Ingredient('haricots_verts', 150), Ingredient('herbes', 15), Ingredient('huile_olive', 10), Ingredient('epices', 3),
  ]),
  Dish(id: 'dinde_quinoa', name: 'Brochettes de dinde, quinoa et courgettes grillées', slots: _main, ingredients: [
    Ingredient('dinde', 170), Ingredient('quinoa_cru', 70), Ingredient('courgette', 150), Ingredient('poivron', 80), Ingredient('huile_olive', 10), Ingredient('epices', 3),
  ]),
  Dish(id: 'sardines_pdt', name: 'Sardines grillées, pommes de terre et salade', slots: _main, ingredients: [
    Ingredient('sardine', 150), Ingredient('pomme_terre', 200), Ingredient('salade_verte', 80), Ingredient('tomate', 80), Ingredient('huile_olive', 5), Ingredient('herbes', 10),
  ]),
  Dish(id: 'dorade_riz', name: 'Dorade au four, riz complet et légumes', slots: _main, ingredients: [
    Ingredient('dorade', 200), Ingredient('riz_complet_cru', 70), Ingredient('carotte', 80), Ingredient('courgette', 100), Ingredient('huile_olive', 10), Ingredient('herbes', 10),
  ]),
  Dish(id: 'thon_salade', name: 'Grande salade marocaine au thon et pommes de terre', slots: _main, ingredients: [
    Ingredient('thon_naturel', 130), Ingredient('pomme_terre', 200), Ingredient('tomate', 120), Ingredient('concombre', 100), Ingredient('oeuf', 55), Ingredient('huile_olive', 10), Ingredient('olives', 15),
  ]),
  Dish(id: 'zaalouk_poulet', name: 'Zaalouk, blanc de poulet et pain d\'orge', slots: _main, ingredients: [
    Ingredient('aubergine', 200), Ingredient('tomate', 120), Ingredient('huile_olive', 10), Ingredient('epices', 3), Ingredient('poulet_blanc', 140), Ingredient('pain_orge', 60),
  ]),
  Dish(id: 'taktouka_kefta', name: 'Taktouka et kefta grillée', slots: _main, ingredients: [
    Ingredient('poivron', 200), Ingredient('tomate', 150), Ingredient('huile_olive', 8), Ingredient('viande_hachee', 150), Ingredient('pain_complet', 50), Ingredient('epices', 3),
  ]),
  Dish(id: 'pates_poulet', name: 'Pâtes au poulet, courgettes et tomate', slots: _main, ingredients: [
    Ingredient('pates_crues', 80), Ingredient('poulet_blanc', 140), Ingredient('courgette', 150), Ingredient('sauce_tomate', 20), Ingredient('huile_olive', 8),
  ]),
  Dish(id: 'boeuf_riz_lowfodmap', name: 'Bœuf sauté, riz et carottes (low-FODMAP)', slots: _main, ingredients: [
    Ingredient('boeuf_maigre', 150), Ingredient('riz_cru', 70), Ingredient('carotte', 120), Ingredient('courgette', 120), Ingredient('huile_olive', 10), Ingredient('herbes', 10),
  ]),
  Dish(id: 'poulet_pdt_doux', name: 'Poulet vapeur, pommes de terre et haricots verts (estomac sensible)', slots: _main, ingredients: [
    Ingredient('poulet_blanc', 160), Ingredient('pomme_terre', 220), Ingredient('haricots_verts', 150), Ingredient('huile_olive', 8), Ingredient('herbes', 10),
  ]),
  Dish(id: 'foie_chermoula', name: 'Foie de veau chermoula et salade', slots: _main, ingredients: [
    Ingredient('foie', 150), Ingredient('salade_verte', 100), Ingredient('tomate', 100), Ingredient('pain_complet', 60), Ingredient('huile_olive', 8), Ingredient('epices', 3),
  ]),

  // ---------- Ftour ----------
  Dish(id: 'ftour_harira', name: 'Ftour : harira, dattes et œuf dur', slots: {Slot.ftour}, ingredients: [
    Ingredient('lentilles_crues', 25), Ingredient('pois_chiches_cuits', 40), Ingredient('tomate', 150), Ingredient('vermicelle', 15), Ingredient('viande_hachee', 50), Ingredient('herbes', 15), Ingredient('dattes', 30), Ingredient('oeuf', 55), Ingredient('huile_olive', 5), Ingredient('sel', 1.5),
  ]),
  Dish(id: 'ftour_chorba', name: 'Ftour : chorba de légumes, poulet et dattes', slots: {Slot.ftour}, ingredients: [
    Ingredient('poulet_blanc', 100), Ingredient('carotte', 80), Ingredient('courgette', 80), Ingredient('vermicelle', 20), Ingredient('dattes', 30), Ingredient('lben', 200), Ingredient('herbes', 10),
  ]),
  Dish(id: 'ftour_doux', name: 'Ftour doux : soupe de potiron, poulet et riz', slots: {Slot.ftour}, ingredients: [
    Ingredient('potiron', 250), Ingredient('carotte', 80), Ingredient('poulet_blanc', 120), Ingredient('riz_cru', 40), Ingredient('huile_olive', 5), Ingredient('dattes', 20),
  ]),

  // ---------- Snacks ----------
  Dish(id: 'sn_dattes_amandes', name: 'Dattes et amandes', slots: _snack, ingredients: [Ingredient('dattes', 30), Ingredient('amandes', 20)]),
  Dish(id: 'sn_lben', name: 'Verre de lben', slots: _snack, ingredients: [Ingredient('lben', 250)]),
  Dish(id: 'sn_raib_noix', name: 'Raïb nature et noix', slots: _snack, ingredients: [Ingredient('raib', 110), Ingredient('noix', 15)]),
  Dish(id: 'sn_skyr', name: 'Yaourt grec et fraises', slots: _snack, ingredients: [Ingredient('yaourt_grec', 150), Ingredient('fraises', 100)]),
  Dish(id: 'sn_oeufs', name: 'Deux œufs durs et concombre', slots: _snack, ingredients: [Ingredient('oeuf', 110), Ingredient('concombre', 100)]),
  Dish(id: 'sn_banane_cacahuetes', name: 'Banane et cacahuètes', slots: _snack, ingredients: [Ingredient('banane', 120), Ingredient('cacahuetes', 20)]),
  Dish(id: 'sn_pain_jben', name: 'Pain complet et jben', slots: _snack, ingredients: [Ingredient('pain_complet', 40), Ingredient('jben', 50)]),
  Dish(id: 'sn_orange', name: 'Orange et amandes', slots: _snack, ingredients: [Ingredient('orange', 150), Ingredient('amandes', 15)]),
  Dish(id: 'sn_kiwi_noix', name: 'Kiwi et noix (low-FODMAP)', slots: _snack, ingredients: [Ingredient('kiwi', 150), Ingredient('noix', 15)]),
  Dish(id: 'sn_thon_galette', name: 'Thon et pain d\'orge', slots: _snack, ingredients: [Ingredient('thon_naturel', 60), Ingredient('pain_orge', 40), Ingredient('tomate', 60)]),
  Dish(id: 'sn_amlou', name: 'Pain d\'orge et amlou', slots: _snack, ingredients: [Ingredient('pain_orge', 40), Ingredient('amlou', 15)]),
  Dish(id: 'sn_lait_sl_banane', name: 'Smoothie lait sans lactose et banane', slots: _snack, ingredients: [Ingredient('lait_sans_lactose', 250), Ingredient('banane', 100)]),
];
