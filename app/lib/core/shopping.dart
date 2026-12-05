// Liste de courses automatique : tous les ingrédients des repas prévus sur une période,
// regroupés par rayon, convertis en quantités à acheter (poids cru, pièces, pots, boîtes, litres)
// avec un prix indicatif au Maroc, au souk ou au supermarché.
// Les prix restent des ESTIMATIONS (voir prices.dart) : ils varient selon la ville et la saison.
import 'package:coach212/l10n/l10n.dart';
import 'dishes.dart';
import 'foods.dart';
import 'models.dart';
import 'prices.dart';

/// Où le client fait ses courses : change le prix indicatif.
enum ShopPlace {
  souk('Souk et hanout'),
  supermarche('Supermarché');

  const ShopPlace(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

/// Rayons, dans l'ordre d'un passage au marché.
enum Aisle {
  legumes('Légumes', 'Souk ou marchand de légumes'),
  fruits('Fruits', 'Souk ou marchand de fruits'),
  viandes('Viandes et volailles', 'Boucher ou volailler'),
  poissons('Poissons et fruits de mer', 'Marché au poisson'),
  oeufsLaitages('Œufs et laitages', 'Hanout ou supermarché'),
  pain('Pain', 'Boulangerie ou ferran'),
  feculents('Céréales, féculents et légumineuses', 'Hanout, attar ou supermarché'),
  conserves('Conserves et tranches', 'Hanout ou supermarché'),
  grainesHuiles('Huiles, fruits secs et graines', 'Attar, souk ou supermarché'),
  divers('Divers', 'Hanout ou supermarché');

  const Aisle(this.labelFr, this.whereFr);
  final String labelFr;
  final String whereFr;
  String get label => tr(labelFr);
  String get where => tr(whereFr);
}

const _aisleOf = <String, Aisle>{
  'poulet_blanc': Aisle.viandes, 'poulet_cuisse': Aisle.viandes, 'dinde': Aisle.viandes, 'boeuf_maigre': Aisle.viandes,
  'viande_hachee': Aisle.viandes, 'agneau': Aisle.viandes, 'foie': Aisle.viandes, 'khlii': Aisle.viandes,
  'sardine': Aisle.poissons, 'merlan': Aisle.poissons, 'dorade': Aisle.poissons, 'crevettes': Aisle.poissons,
  'oeuf': Aisle.oeufsLaitages, 'blanc_oeuf': Aisle.oeufsLaitages,
  'thon_naturel': Aisle.conserves, 'thon_huile': Aisle.conserves, 'sardines_boite': Aisle.conserves,
  'poulet_tranches': Aisle.conserves, 'cachir': Aisle.conserves, 'pois_chiches_cuits': Aisle.conserves,
  'sauce_tomate': Aisle.conserves, 'olives': Aisle.conserves, 'citron_confit': Aisle.conserves,
  'pain_complet': Aisle.pain, 'pain_orge': Aisle.pain, 'pain_blanc': Aisle.pain, 'pain_son': Aisle.pain,
  'pain_mie_complet': Aisle.pain, 'msemen': Aisle.pain, 'baghrir': Aisle.pain, 'harcha': Aisle.pain,
  'pomme_terre': Aisle.legumes, 'patate_douce': Aisle.legumes, 'herbes': Aisle.legumes,
  'huile_olive': Aisle.grainesHuiles, 'huile_argan': Aisle.grainesHuiles, 'huile_tournesol': Aisle.grainesHuiles,
  'beurre': Aisle.oeufsLaitages, 'amandes': Aisle.grainesHuiles, 'noix': Aisle.grainesHuiles,
  'cacahuetes': Aisle.grainesHuiles, 'amlou': Aisle.grainesHuiles, 'sesame': Aisle.grainesHuiles,
  'beurre_cacahuete': Aisle.grainesHuiles, 'graines_chia': Aisle.grainesHuiles, 'graines_lin': Aisle.grainesHuiles,
  'graines_courge': Aisle.grainesHuiles, 'dattes': Aisle.fruits,
  'avoine': Aisle.feculents, 'riz_cru': Aisle.feculents, 'riz_complet_cru': Aisle.feculents, 'couscous_cru': Aisle.feculents,
  'couscous_complet_cru': Aisle.feculents, 'pates_crues': Aisle.feculents, 'vermicelle': Aisle.feculents,
  'semoule_fine': Aisle.feculents, 'quinoa_cru': Aisle.feculents, 'lentilles_crues': Aisle.feculents,
  'haricots_blancs_crus': Aisle.feculents, 'feves_seches': Aisle.feculents, 'belboula': Aisle.feculents,
  'son_avoine': Aisle.feculents, 'muesli': Aisle.feculents, 'biscottes_completes': Aisle.feculents,
  'galettes_riz': Aisle.feculents,
  'miel': Aisle.divers, 'bouillon_cube': Aisle.divers,
};

const _fruits = {'banane', 'orange', 'pomme', 'fraises', 'pasteque', 'figues', 'avocat', 'raisin', 'kiwi'};
const _dairy = {
  'lben', 'raib', 'yaourt_nature', 'yaourt_grec', 'lait_demi', 'lait_sans_lactose', 'jben', 'fromage_frais_0',
  'fromage_portion', 'edam', 'skyr', 'yaourt_proteine', 'perly', 'cottage', 'raibi', 'yaourt_a_boire',
  'vache_qui_rit_light', 'mozzarella',
};

/// Produits « du placard » qu'on ne rachète pas chaque semaine : signalés à part, sans quantité.
const pantryFoods = {'sel', 'epices', 'the_menthe', 'cafe'};

Aisle aisleOf(String foodId) =>
    _aisleOf[foodId] ?? (_fruits.contains(foodId) ? Aisle.fruits : _dairy.contains(foodId) ? Aisle.oeufsLaitages : Aisle.legumes);

/// Poids cru à acheter pour 1 g pesé cuit (perte d'eau et parures à la cuisson).
const _rawFactor = <String, double>{
  'poulet_blanc': 1.35, 'poulet_cuisse': 1.35, 'dinde': 1.35, 'boeuf_maigre': 1.4, 'viande_hachee': 1.3,
  'agneau': 1.4, 'foie': 1.3, 'sardine': 1.6, 'merlan': 1.5, 'dorade': 1.7, 'crevettes': 1.6,
};

/// Unités d'achat : grammes par unité, singulier, pluriel.
const _units = <String, (double, String, String)>{
  'oeuf': (55, 'œuf', 'œufs'),
  'blanc_oeuf': (33, 'œuf (blanc seulement)', 'œufs (blancs seulement)'),
  'banane': (120, 'banane', 'bananes'),
  'orange': (150, 'orange', 'oranges'),
  'pomme': (150, 'pomme', 'pommes'),
  'avocat': (200, 'avocat', 'avocats'),
  'kiwi': (75, 'kiwi', 'kiwis'),
  'raib': (110, 'pot', 'pots'),
  'yaourt_nature': (110, 'pot', 'pots'),
  'yaourt_grec': (140, 'pot', 'pots'),
  'skyr': (140, 'pot', 'pots'),
  'yaourt_proteine': (160, 'pot', 'pots'),
  'raibi': (110, 'pot', 'pots'),
  'perly': (80, 'pot', 'pots'),
  'fromage_portion': (17, 'portion', 'portions'),
  'vache_qui_rit_light': (17, 'portion', 'portions'),
  'thon_naturel': (112, 'boîte', 'boîtes'),
  'thon_huile': (112, 'boîte', 'boîtes'),
  'sardines_boite': (90, 'boîte', 'boîtes'),
  'pain_complet': (250, 'pain', 'pains'),
  'pain_orge': (250, 'pain', 'pains'),
  'pain_blanc': (250, 'pain (khobz)', 'pains (khobz)'),
  'pain_son': (250, 'pain', 'pains'),
  'msemen': (80, 'msemen', 'msemens'),
  'baghrir': (60, 'baghrir', 'baghrirs'),
  'harcha': (70, 'harcha', 'harchas'),
  'herbes': (80, 'botte', 'bottes'),
  'bouillon_cube': (10, 'cube', 'cubes'),
};

/// Vendus au litre (1 g ≈ 1 ml).
const _liquids = {'lait_demi', 'lait_sans_lactose', 'lben', 'yaourt_a_boire', 'huile_olive', 'huile_argan', 'huile_tournesol'};

/// Prix au supermarché comparé au souk / hanout, par rayon (estimation).
const _supermarketFactor = <Aisle, double>{
  Aisle.legumes: 1.35, Aisle.fruits: 1.3, Aisle.viandes: 1.15, Aisle.poissons: 1.25, Aisle.pain: 1.1,
  Aisle.grainesHuiles: 1.1,
};

double placeFactor(Aisle a, ShopPlace place) => place == ShopPlace.souk ? 1 : (_supermarketFactor[a] ?? 1);

String _num(double v, int decimals) {
  final s = v.toStringAsFixed(decimals);
  final t = decimals == 0 ? s : s.replaceFirst(RegExp(r'\.?0+$'), '');
  return t.replaceAll('.', ',');
}

/// Poids arrondi à une quantité qu'on peut demander : 10 g, 50 g puis 100 g près.
String fmtBuyWeight(double g, {bool liquid = false}) {
  if (liquid) {
    if (g >= 1000) return '${_num((g / 100).ceil() / 10, 1)} L';
    return '${(g / 50).ceil() * 50} ml';
  }
  if (g >= 1000) return '${_num((g / 100).ceil() / 10, 1)} kg';
  if (g >= 100) return '${(g / 50).ceil() * 50} g';
  return '${(g / 10).ceil() * 10} g';
}

class ShoppingItem {
  ShoppingItem(this.food);
  final Food food;
  /// Total pesé comme dans les repas (cuit si l'aliment est pesé cuit).
  double grams = 0;
  /// Nombre de repas qui l'utilisent.
  int meals = 0;
  /// Prix au souk / hanout de la ville (DH).
  double costDh = 0;

  Aisle get aisle => aisleOf(food.id);
  /// Poids à acheter (cru pour les viandes et poissons pesés cuits).
  double get buyGrams => grams * (_rawFactor[food.id] ?? 1);
  bool get raw => _rawFactor.containsKey(food.id);

  /// Nombre d'unités à acheter (œufs, pots, boîtes, pains…), ou null si l'aliment se vend au poids.
  int? get units {
    final u = _units[food.id];
    if (u == null) return null;
    final n = buyGrams / u.$1;
    // Une petite marge (10 %) évite d'acheter une unité de plus pour quelques grammes.
    return n - n.floor() <= 0.1 && n >= 1 ? n.floor() : n.ceil();
  }

  /// Quantité à acheter, ex. « 12 œufs », « 1,4 kg », « 6 pots ».
  String get quantity {
    final u = _units[food.id];
    final n = units;
    if (u != null && n != null) return '$n ${tr(n > 1 ? u.$3 : u.$2)}';
    return fmtBuyWeight(buyGrams, liquid: _liquids.contains(food.id));
  }

  double cost(ShopPlace place) => costDh * placeFactor(aisle, place);
}

class ShoppingList {
  ShoppingList(this.items, this.pantry, this.days, this.mealCount);
  /// Articles triés par rayon puis par nom.
  final List<ShoppingItem> items;
  /// Produits du placard rencontrés (sel, épices, thé, café).
  final List<Food> pantry;
  final int days;
  final int mealCount;

  Map<Aisle, List<ShoppingItem>> get byAisle {
    final out = <Aisle, List<ShoppingItem>>{};
    for (final a in Aisle.values) {
      final l = items.where((i) => i.aisle == a).toList();
      if (l.isNotEmpty) out[a] = l;
    }
    return out;
  }

  double total(ShopPlace place, {Set<String> skip = const {}}) =>
      items.where((i) => !skip.contains(i.food.id)).fold(0.0, (s, i) => s + i.cost(place));

  /// Texte à partager (WhatsApp, notes) : rayons, quantités et budget.
  String shareText(ShopPlace place, {Set<String> skip = const {}, String title = ''}) {
    final b = StringBuffer();
    b.writeln(title.isEmpty ? tr('Liste de courses Coach212 ($days jours)') : title);
    for (final e in byAisle.entries) {
      final left = e.value.where((i) => !skip.contains(i.food.id)).toList();
      if (left.isEmpty) continue;
      b.writeln();
      b.writeln('*${e.key.label}*');
      for (final i in left) {
        b.writeln('- ${i.food.name} : ${i.quantity}');
      }
    }
    b.writeln();
    b.write(tr('Budget estimé (${place.label}) : ${fmtDh(total(place, skip: skip))}'));
    return b.toString();
  }
}

/// Liste de courses pour les repas donnés (un élément par repas).
/// Les prix suivent le souk de [city] (ville du profil).
ShoppingList buildShoppingList(Iterable<List<Ingredient>> meals, {int days = 7, String? city}) {
  final cityFactor = city == null ? 1.0 : cityPriceFactor(city);
  final byId = <String, ShoppingItem>{};
  final pantry = <String, Food>{};
  var count = 0;
  for (final m in meals) {
    count++;
    final seen = <String>{};
    for (final i in m) {
      if (i.grams <= 0) continue;
      if (pantryFoods.contains(i.foodId)) {
        pantry[i.foodId] = i.food;
        continue;
      }
      final item = byId.putIfAbsent(i.foodId, () => ShoppingItem(i.food));
      item.grams += i.grams;
      item.costDh += ingredientCostDh(i.foodId, i.grams) * cityFactor;
      if (seen.add(i.foodId)) item.meals++;
    }
  }
  final items = byId.values.toList()
    ..sort((a, b) {
      final c = a.aisle.index.compareTo(b.aisle.index);
      return c != 0 ? c : a.food.name.compareTo(b.food.name);
    });
  return ShoppingList(items, pantry.values.toList(), days, count);
}

/// Périodes proposées pour la liste.
enum ShoppingPeriod {
  threeDays('3 jours'),
  week('7 jours'),
  untilSunday('Jusqu\'à dimanche');

  const ShoppingPeriod(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);

  /// Nombre de jours à partir de `from` (dimanche compris pour « jusqu'à dimanche »).
  int daysFrom(DateTime from) => switch (this) {
        ShoppingPeriod.threeDays => 3,
        ShoppingPeriod.week => 7,
        ShoppingPeriod.untilSunday => DateTime.sunday - from.weekday + 1,
      };
}

/// Clé locale des articles déjà achetés ou déjà à la maison, par date de début.
String shoppingPrefKey(DateTime from) => 'coach212_courses_${isoDate(from)}';
