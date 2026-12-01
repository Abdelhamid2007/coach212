// Produits scannés (API Limpide via le Worker) : macros, alertes, textes.
import 'package:coach212/l10n/l10n.dart';
import 'dishes.dart';

enum ScanAlert {
  rouge('À éviter'),
  orange('Avec modération'),
  ok('Rien à signaler');

  const ScanAlert(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);

  static ScanAlert of(Object? level) => switch (level) { 'rouge' => rouge, 'orange' => orange, _ => ok };
}

double? _num(Object? v) => v is num ? v.toDouble() : null;

/// Le produit a-t-il assez de valeurs nutritionnelles pour aller au journal ?
bool canLog(Map<String, dynamic> product) {
  final n = product['nutrition_100g'];
  return product['kind'] != 'cosmetic' && n is Map && _num(n['energy_kcal']) != null;
}

/// Macros pour `grams` g à partir de `nutrition_100g` (valeurs inconnues = 0). Sodium (mg) = sel (g) × 400.
Macros scanMacros(Map<String, dynamic> product, double grams) {
  final n = (product['nutrition_100g'] as Map?) ?? const {};
  final k = grams / 100;
  double v(String key) => (_num(n[key]) ?? 0) * k;
  return Macros(v('energy_kcal'), v('proteins'), v('carbohydrates'), v('fat'), v('fiber'), v('salt') * 400);
}

/// Portion proposée : 100 g, ou le contenu du paquet s'il est plus petit (ex. yaourt de 110 g → 100 g ; canette 33 cl → 330 g).
double defaultGrams(Map<String, dynamic> product) {
  final q = (product['quantity'] as String? ?? '').toLowerCase().replaceAll(',', '.');
  final m = RegExp(r'([\d.]+)\s*(kg|g|cl|ml|l)\b').firstMatch(q);
  if (m == null) return 100;
  final x = double.tryParse(m.group(1)!) ?? 100;
  final g = switch (m.group(2)) { 'kg' || 'l' => x * 1000, 'cl' => x * 10, _ => x };
  return g > 0 && g < 100 ? g : 100;
}

/// Données gardées dans l'entrée du journal pour un produit scanné.
Map<String, dynamic> scanRecord(Map<String, dynamic> product, Map<String, dynamic>? alert) => {
      'code': product['code'],
      'brand': product['brand'],
      'score': product['score'],
      'rating': product['rating'],
      'nutriscore': product['nutriscore'],
      'nova': product['nova'],
      'verdict': (product['verdict'] as Map?)?['level'],
      'halal': (product['halal'] as Map?)?['status'],
      'alert': alert?['level'],
      'reasons': ((alert?['reasons'] as List?) ?? const []).take(3).toList(),
    };

const halalLabels = {
  'certified': 'Halal certifié',
  'no_issue': 'Rien de non halal détecté',
  'doubtful': 'Halal douteux',
  'not_halal': 'Non halal',
  'unknown': 'Halal : ingrédients inconnus',
};
