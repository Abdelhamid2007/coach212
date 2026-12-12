// Compléments alimentaires de « Mon assiette » (whey, oméga 3, multivitamines, vitamine C…).
// Le client les ajoute à ses repas comme un aliment : leurs calories, macros, vitamines et minéraux
// comptent dans les totaux. Valeurs par dose : moyennes des produits courants vendus au Maroc
// (étiquettes de pharmacie et de magasins de sport), arrondies (ESTIMATIONS : chaque marque diffère).
//
// Ils ne font pas partie de la base `foods` : ni dans les plats, ni dans les courses, ni dans les idées.
import 'package:coach212/l10n/l10n.dart';

import 'foods.dart';
import 'models.dart';

/// Micronutriments d'une dose (mêmes clés que `Micro` dans plate.dart, par nom pour éviter une dépendance circulaire).
typedef DoseMicros = Map<String, double>;

class Supplement {
  const Supplement(
    this.id,
    this.emoji,
    this.nameFr, {
    required this.doseG,
    required this.tagFr,
    this.kcal = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.fiber = 0,
    this.micros = const {},
    this.allergens = const {},
    this.unitFr,
    this.unitPluralFr,
    this.stepG,
    required this.maxDoses,
    required this.priceDh,
  });

  final String id;
  final String emoji;
  final String nameFr;
  String get name => tr(nameFr);

  /// Poids d'une dose (g) : une dosette de poudre, une gélule, un comprimé.
  final double doseG;
  /// Repère court sur la tuile (une ligne), ex. « Vit. C 500 mg ».
  final String tagFr;
  String get tag => tr(tagFr);

  /// Apports d'une dose.
  final double kcal, protein, carbs, fat, fiber;
  final DoseMicros micros;
  final Set<Allergen> allergens;

  /// Gélules, comprimés : la quantité se compte à l'unité (« 2 gélules ») plutôt qu'en grammes.
  final String? unitFr;
  final String? unitPluralFr;
  bool get counted => unitFr != null;

  /// Pas du réglage en grammes pour les poudres (par défaut une dose).
  final double? stepG;
  double get step => counted ? doseG : (stepG ?? doseG);

  /// Au-delà, l'app conseille de demander l'avis d'un médecin ou d'un pharmacien.
  final int maxDoses;

  /// Prix d'une dose (DH).
  final double priceDh;

  /// Valeurs pour 100 g, comme un aliment de la base.
  Food get asFood {
    final k = 100 / doseG;
    return Food(id, nameFr, kcal * k, protein * k, carbs * k, fat * k,
        fiber: fiber * k, allergens: allergens, unit: counted ? null : '1 dose ≈ ${_n(doseG)} g');
  }

  double get pricePerKgDh => priceDh / doseG * 1000;

  /// Quantité lisible : « 2 gélules » ou « 30 g ».
  String amount(double grams) {
    if (!counted) return '${_n(grams)} g';
    final n = (grams / doseG).round();
    return '$n ${tr(n > 1 ? unitPluralFr! : unitFr!)}';
  }

  /// Message si la quantité dépasse ce qui est conseillé sur une journée.
  String? warning(double grams) {
    if (grams <= maxDoses * doseG + 0.001) return null;
    final max = counted ? '$maxDoses ${tr(maxDoses > 1 ? unitPluralFr! : unitFr!)}' : '${_n(maxDoses * doseG)} g';
    return tr('Au-delà de $max par jour, demande l\'avis d\'un médecin ou d\'un pharmacien.');
  }
}

String _n(double g) => g == g.roundToDouble() ? '${g.round()}' : g.toStringAsFixed(1);

const _lait = {Allergen.lactose};

const supplements = <Supplement>[
  // --- Protéines et sport (poudres, en grammes) ---
  Supplement('whey', '🥤', 'Whey protéine (poudre)',
      doseG: 30, stepG: 5, tagFr: 'P 24 g', kcal: 118, protein: 24, carbs: 2.5, fat: 1.6,
      micros: {'calcium': 130, 'magnesium': 20, 'potassium': 150}, allergens: _lait, maxDoses: 3, priceDh: 10),
  Supplement('caseine', '🥛', 'Caséine (poudre)',
      doseG: 30, stepG: 5, tagFr: 'P 24 g', kcal: 110, protein: 24, carbs: 1.5, fat: 0.8,
      micros: {'calcium': 420, 'magnesium': 15, 'potassium': 100}, allergens: _lait, maxDoses: 2, priceDh: 12),
  Supplement('gainer', '🍫', 'Gainer (prise de masse)',
      doseG: 100, stepG: 25, tagFr: '380 kcal', kcal: 380, protein: 20, carbs: 72, fat: 2,
      micros: {'calcium': 200, 'fer': 3, 'magnesium': 60, 'vitC': 20, 'vitD': 2, 'b12': 0.5},
      allergens: {Allergen.lactose, Allergen.gluten}, maxDoses: 2, priceDh: 20),
  Supplement('collagene', '✨', 'Collagène (poudre)',
      doseG: 10, stepG: 5, tagFr: 'P 9 g', kcal: 36, protein: 9, maxDoses: 2, priceDh: 4),
  Supplement('creatine', '⚡', 'Créatine monohydrate',
      doseG: 5, stepG: 1, tagFr: '5 g / jour', maxDoses: 2, priceDh: 2),
  Supplement('bcaa', '💪', 'Acides aminés BCAA',
      doseG: 5, stepG: 1, tagFr: 'P 5 g', kcal: 20, protein: 5, maxDoses: 3, priceDh: 2.5),
  Supplement('psyllium', '🌾', 'Psyllium (fibres)',
      doseG: 5, stepG: 5, tagFr: 'Fibres 4 g', kcal: 10, carbs: 0.5, fiber: 4, maxDoses: 3, priceDh: 1),
  // --- Gélules et comprimés (comptés à l'unité) ---
  Supplement('omega3', '🐟', 'Oméga 3 (huile de poisson)',
      doseG: 1, unitFr: 'capsule', unitPluralFr: 'capsules', tagFr: 'ω3 300 mg', kcal: 9, fat: 1,
      micros: {'omega3': 300}, allergens: {Allergen.poisson}, maxDoses: 4, priceDh: 2.5),
  Supplement('multivitamines', '💊', 'Multivitamines',
      doseG: 1.5, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Vit. + minéraux',
      micros: {'calcium': 160, 'fer': 14, 'magnesium': 100, 'zinc': 10, 'vitC': 80, 'vitD': 5, 'b12': 2.5},
      maxDoses: 1, priceDh: 1.5),
  Supplement('vitamine_c', '🍋', 'Vitamine C 500 mg',
      doseG: 1, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Vit. C 500 mg', micros: {'vitC': 500}, maxDoses: 2, priceDh: 1),
  Supplement('vitamine_d', '☀️', 'Vitamine D3 1000 UI',
      doseG: 0.25, unitFr: 'capsule', unitPluralFr: 'capsules', tagFr: 'Vit. D 25 µg', micros: {'vitD': 25}, maxDoses: 4, priceDh: 0.8),
  Supplement('vitamine_b12', '🔴', 'Vitamine B12',
      doseG: 0.5, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'B12 250 µg', micros: {'b12': 250}, maxDoses: 1, priceDh: 1),
  Supplement('magnesium', '💤', 'Magnésium + B6',
      doseG: 1, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Mg 150 mg', micros: {'magnesium': 150}, maxDoses: 2, priceDh: 1),
  Supplement('fer', '🩸', 'Fer',
      doseG: 0.5, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Fer 14 mg', micros: {'fer': 14}, maxDoses: 1, priceDh: 1),
  Supplement('zinc', '🛡️', 'Zinc',
      doseG: 0.5, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Zinc 15 mg', micros: {'zinc': 15}, maxDoses: 1, priceDh: 1),
  Supplement('calcium_d', '🦴', 'Calcium + vitamine D',
      doseG: 1.5, unitFr: 'comprimé', unitPluralFr: 'comprimés', tagFr: 'Ca 500 mg', micros: {'calcium': 500, 'vitD': 10}, maxDoses: 2, priceDh: 1.5),
];

final Map<String, Supplement> supplementById = {for (final s in supplements) s.id: s};

bool isSupplement(String id) => supplementById.containsKey(id);

/// Les compléments vus comme des aliments (pour 100 g).
final List<Food> supplementFoods = [for (final s in supplements) s.asFood];
