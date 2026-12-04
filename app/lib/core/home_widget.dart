// Widget d'écran d'accueil (Android) : la journée du client en un coup d'œil, sans ouvrir l'app.
// Séance du jour, eau bue (avec un bouton « +1 verre » de 250 ml) et repas pris.
//
// Ce fichier ne fait que préparer les textes et les chiffres ; l'envoi au widget est dans
// services/home_widget.dart et l'affichage dans android/…/CoachWidgetProvider.kt.
import 'package:coach212/l10n/l10n.dart';

import 'models.dart';

/// Un repas du plan, réduit à ce qu'affiche le widget.
class WidgetMeal {
  const WidgetMeal(this.slot, this.name);
  final Slot slot;
  final String name;
}

/// Ce qu'affiche le widget. Les textes sont déjà traduits dans la langue de l'app.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.date,
    required this.workoutTitle,
    required this.workoutDetail,
    required this.workoutDone,
    required this.waterMl,
    required this.waterTargetMl,
    required this.mealsTitle,
    required this.mealsDetail,
    required this.labels,
  });

  /// Jour affiché (AAAA-MM-JJ, heure du téléphone). Passé minuit, le widget demande d'ouvrir l'app.
  final String date;
  final String workoutTitle;
  final String workoutDetail;
  final bool workoutDone;
  final int waterMl;
  final int waterTargetMl;
  final String mealsTitle;
  final String mealsDetail;

  /// Libellés fixes du widget (titres des lignes, bouton, texte du lendemain).
  final Map<String, String> labels;

  Map<String, Object> toMap() => {
        'signedIn': true,
        'date': date,
        'workoutTitle': workoutTitle,
        'workoutDetail': workoutDetail,
        'workoutDone': workoutDone,
        'waterMl': waterMl,
        'waterTargetMl': waterTargetMl,
        'mealsTitle': mealsTitle,
        'mealsDetail': mealsDetail,
        ...labels,
      };
}

/// Prépare le widget pour la journée [date].
WidgetSnapshot buildWidgetSnapshot({
  required String date,
  required String? workoutName,
  required String? workoutTime,
  required bool workoutDone,
  required int waterMl,
  required int waterTargetMl,
  required List<WidgetMeal> meals,
  required List<int> eaten,
}) {
  final String workoutTitle;
  final String workoutDetail;
  if (workoutName == null) {
    workoutTitle = tr('Repos aujourd\'hui');
    workoutDetail = tr('Pas de séance prévue');
  } else if (workoutDone) {
    workoutTitle = tr('Séance faite ✓');
    workoutDetail = workoutName;
  } else {
    workoutTitle = workoutName;
    workoutDetail = workoutTime == null ? tr('Touche pour démarrer') : tr('Séance à $workoutTime');
  }

  final done = [for (var i = 0; i < meals.length; i++) if (eaten.contains(i)) i].length;
  final next = [for (var i = 0; i < meals.length; i++) if (!eaten.contains(i)) meals[i]].firstOrNull;
  final mealsTitle = meals.isEmpty ? tr('Pas de plan de repas') : tr('$done / ${meals.length} repas pris');
  final mealsDetail = meals.isEmpty
      ? tr('Ouvre l\'app pour le créer')
      : next == null
          ? tr('Tous tes repas sont pris, bravo !')
          : tr('Ensuite : ${next.slot.label}, ${next.name}');

  return WidgetSnapshot(
    date: date,
    workoutTitle: workoutTitle,
    workoutDetail: workoutDetail,
    workoutDone: workoutDone,
    waterMl: waterMl,
    waterTargetMl: waterTargetMl,
    mealsTitle: mealsTitle,
    mealsDetail: mealsDetail,
    labels: widgetLabels(),
  );
}

/// Libellés fixes, traduits dans la langue de l'app.
Map<String, String> widgetLabels() => {
      'labelToday': tr('Aujourd\'hui'),
      'labelAddGlass': tr('+1 verre'),
      'labelStale': tr('Nouvelle journée : ouvre Coach212 pour la charger.'),
      'labelSignedOut': tr('Connecte-toi à Coach212 pour voir ta journée ici.'),
    };
