// Carte « Maintenant » de l'écran Jour : la prochaine chose à faire selon l'heure
// (séance qui approche, prochain repas, eau), pour ne pas chercher dans une liste de cartes.
import 'package:coach212/l10n/l10n.dart';

import 'models.dart';

enum NowKind { workout, meal, water, done }

class NowAction {
  const NowAction(this.kind, this.title, this.subtitle);
  final NowKind kind;
  final String title;
  final String subtitle;
}

/// Heure (en minutes) après laquelle un repas n'a plus de sens aujourd'hui.
int _deadline(Slot s) => switch (s) {
      Slot.petitDej => 11 * 60,
      Slot.dejeuner => 16 * 60,
      Slot.diner || Slot.ftour => 24 * 60,
      // Le shour se prend avant l'aube : il reste proposé toute la nuit.
      Slot.shour => 24 * 60,
      Slot.snack => 24 * 60,
    };

/// Un repas du plan, réduit à ce qui sert ici.
class NowMeal {
  const NowMeal(this.slot, this.name, this.kcal);
  final Slot slot;
  final String name;
  final int kcal;
}

int _minutes(String hhmm) {
  final p = hhmm.split(':');
  return (int.tryParse(p[0]) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

/// La prochaine action : séance dans moins de 90 min (ou commencée depuis moins de 30 min),
/// sinon le premier repas pas encore mangé dont l'heure n'est pas passée, sinon l'eau.
NowAction nextAction({
  required DateTime now,
  required List<NowMeal> meals,
  required List<int> eaten,
  String? workoutName,
  String? workoutTime,
  bool workoutDone = false,
  double waterMl = 0,
  int waterTargetMl = 0,
}) {
  final m = now.hour * 60 + now.minute;
  if (workoutName != null && workoutTime != null && !workoutDone) {
    final at = _minutes(workoutTime);
    if (m >= at - 90 && m <= at + 30) {
      return NowAction(NowKind.workout, tr('Séance à $workoutTime'), tr('$workoutName : prépare ta bouteille d\'eau et ta serviette.'));
    }
  }
  // Un snack garde l'heure limite du repas principal qui le suit.
  for (var i = 0; i < meals.length; i++) {
    if (eaten.contains(i)) continue;
    var limit = _deadline(meals[i].slot);
    if (meals[i].slot == Slot.snack) {
      for (var j = i + 1; j < meals.length; j++) {
        if (meals[j].slot != Slot.snack) {
          limit = _deadline(meals[j].slot);
          break;
        }
      }
    }
    if (m < limit) return NowAction(NowKind.meal, tr('${meals[i].slot.label} : ${meals[i].name}'), tr('${meals[i].kcal} kcal · touche « J\'ai mangé ça » dans Repas une fois fini.'));
  }
  final left = waterTargetMl - waterMl;
  if (left >= 250) {
    final glasses = (left / 250).ceil();
    return NowAction(NowKind.water, tr('Bois encore $glasses verres d\'eau'), tr('Un verre maintenant, puis un toutes les heures.'));
  }
  return NowAction(NowKind.done, tr('Journée bouclée, bravo !'), tr('Couche-toi à l\'heure : le sommeil fait partie du plan.'));
}
