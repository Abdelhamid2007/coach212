// Saison du client (selon le mois et l'hémisphère de sa ville) : en été on a plus soif,
// l'objectif d'eau monte et les rappels sont plus rapprochés ; en hiver ils sont plus espacés.
import 'package:coach212/l10n/l10n.dart';

import 'schedule.dart';

enum Season { hiver, printemps, ete, automne }

extension SeasonInfo on Season {
  String get label => switch (this) {
        Season.hiver => tr('Hiver'),
        Season.printemps => tr('Printemps'),
        Season.ete => tr('Été'),
        Season.automne => tr('Automne'),
      };

  /// Eau ajoutée à l'objectif du jour (ml).
  int get extraWaterMl => this == Season.ete ? 500 : 0;

  /// Quantité bue à chaque rappel (ml) : plus petite et plus souvent en été, plus grande et plus espacée en hiver.
  int get glassMl => switch (this) {
        Season.ete => 200,
        Season.hiver => 300,
        _ => 250,
      };
}

/// Été de juin à septembre, hiver de décembre à février (inversé dans l'hémisphère sud).
Season seasonOf(DateTime date, {String? city}) {
  var m = date.month;
  if (city != null && cityOf(city).lat < 0) m = (m + 5) % 12 + 1;
  if (m >= 6 && m <= 9) return Season.ete;
  if (m == 12 || m <= 2) return Season.hiver;
  if (m <= 5) return Season.printemps;
  return Season.automne;
}
