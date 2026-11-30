// Calories d'après une photo : aliments reconnus par l'IA, que le client corrige avant de les noter.
// Les valeurs sont des estimations : changer la quantité recalcule calories et macros à proportion.
import 'package:coach212/l10n/l10n.dart';
import 'dishes.dart';

class PhotoFood {
  PhotoFood({
    required this.name,
    required this.baseGrams,
    required this.base,
    this.isDrink = false,
    this.confidence = 'moyenne',
  }) : grams = baseGrams;

  String name;
  /// Portion estimée par l'IA (grammes, ou ml pour une boisson) et ses valeurs.
  final double baseGrams;
  final Macros base;
  final bool isDrink;
  /// haute, moyenne ou faible.
  final String confidence;
  /// Quantité choisie par le client.
  double grams;
  bool included = true;

  String get unit => isDrink ? 'ml' : 'g';

  /// Valeurs pour la quantité choisie (règle de trois sur l'estimation de l'IA).
  Macros get macros => baseGrams <= 0 ? Macros.zero : base.scale(grams / baseGrams);

  static PhotoFood fromJson(Map<String, dynamic> j) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return PhotoFood(
      name: j['name'] as String? ?? tr('Aliment'),
      baseGrams: n('grams'),
      base: Macros(n('kcal'), n('proteinG'), n('carbsG'), n('fatG'), 0, 0),
      isDrink: j['isDrink'] == true,
      confidence: j['confidence'] as String? ?? 'moyenne',
    );
  }
}

class PhotoAnalysis {
  const PhotoAnalysis({required this.isFood, required this.dish, required this.items, required this.note});
  final bool isFood;
  final String dish;
  final List<PhotoFood> items;
  final String note;

  static PhotoAnalysis fromJson(Map<String, dynamic> j) => PhotoAnalysis(
        isFood: j['isFood'] == true,
        dish: j['dish'] as String? ?? '',
        items: [for (final i in (j['items'] as List? ?? const [])) PhotoFood.fromJson((i as Map).cast<String, dynamic>())],
        note: j['note'] as String? ?? '',
      );

  Macros get total => items.where((i) => i.included && i.grams > 0).fold(Macros.zero, (m, i) => m + i.macros);
}

String confidenceLabel(String c) => switch (c) {
      'haute' => tr('Fiable'),
      'faible' => tr('Approximatif'),
      _ => tr('À vérifier'),
    };
