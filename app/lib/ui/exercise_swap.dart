// Choix d'un exercice de remplacement (appareil absent ou occupé), côté client pendant la séance et côté coach.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../core/alternatives.dart';
import '../core/models.dart';
import '../core/training.dart';
import 'exercise_video.dart';

/// Choix fait dans la fenêtre de remplacement.
class SwapChoice {
  const SwapChoice(this.exerciseId, {this.keep = false});
  final String exerciseId;
  /// Garder ce remplacement pour les prochaines séances.
  final bool keep;
}

/// Ouvre la liste des exercices qui remplacent [pe] avec le matériel [eq].
/// [offerKeep] affiche l'option « aussi pour les prochaines séances » (client).
/// [warning] s'affiche en haut (ex. séries déjà cochées qui seront effacées).
Future<SwapChoice?> pickAlternative(BuildContext context, ProgramExercise pe, Set<Equipment> eq,
    {bool offerKeep = false, bool keepByDefault = false, Set<String> inWorkout = const {}, String? warning}) {
  final original = pe.replaces ?? pe.exerciseId;
  // Matériel proposé : celui du client, ou rien du tout (séance à la maison, salle mal équipée).
  const none = {Equipment.aucun};
  final bodyweightOnly = eq.every((e) => e == Equipment.aucun);
  var withoutEquipment = bodyweightOnly;
  List<Alternative> options() =>
      exerciseAlternatives(original, withoutEquipment ? none : eq, limit: 8).where((a) => a.exercise.id != pe.exerciseId).toList();
  var keep = keepByDefault;
  return showModalBottomSheet<SwapChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            Text(tr('Remplacer « ${pe.exercise.name} »'), style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(tr('Appareil absent ou occupé ? Choisis un exercice qui travaille les mêmes muscles. Séries, répétitions et repos restent les mêmes.'),
                style: Theme.of(ctx).textTheme.bodySmall),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(warning, style: TextStyle(color: Colors.orange.shade800, fontSize: 13)),
              ),
            if (!bodyweightOnly)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, children: [
                  ChoiceChip(
                    key: const ValueKey('swap_mine'),
                    label: Text(tr('Avec mon matériel')),
                    selected: !withoutEquipment,
                    onSelected: (_) => setLocal(() => withoutEquipment = false),
                  ),
                  ChoiceChip(
                    key: const ValueKey('swap_none'),
                    label: Text(tr('Sans matériel')),
                    selected: withoutEquipment,
                    onSelected: (_) => setLocal(() => withoutEquipment = true),
                  ),
                ]),
              ),
            if (offerKeep)
              SwitchListTile(
                key: const ValueKey('swap_keep'),
                contentPadding: EdgeInsets.zero,
                value: keep,
                onChanged: (v) => setLocal(() => keep = v),
                title: Text(tr('Aussi pour les prochaines séances')),
                subtitle: Text(tr('Sinon, seulement pour cette séance. Ton coach le verra.')),
              ),
            const SizedBox(height: 8),
            if (pe.replaces != null)
              Card(
                child: ListTile(
                  key: const ValueKey('swap_back'),
                  leading: const Icon(Icons.undo),
                  title: Text(tr('Revenir à ${exerciseById[original]?.name ?? original}')),
                  subtitle: Text(tr('Exercice prévu par le programme')),
                  onTap: () => Navigator.pop(ctx, SwapChoice(original, keep: keep)),
                ),
              ),
            if (options().isEmpty)
              Card(child: ListTile(leading: Icon(Icons.info_outline), title: Text(tr('Aucun autre exercice possible avec ce matériel pour ces muscles.')))),
            for (final a in options())
              Card(
                child: ListTile(
                  key: ValueKey('swap_${a.exercise.id}'),
                  leading: Icon(a.score == 3 ? Icons.swap_horiz : Icons.alt_route, color: a.score == 3 ? Colors.green : null),
                  title: Text(a.exercise.name),
                  subtitle: Text([
                    a.reason,
                    a.exercise.equipment.isEmpty ? tr('sans matériel') : _equipmentLabel(a.exercise, eq),
                    if (inWorkout.contains(a.exercise.id)) tr('déjà dans la séance'),
                  ].join(' · ')),
                  trailing: ExerciseVideoButton(exercise: ProgramExercise(a.exercise.id, pe.sets, pe.reps, pe.restSec)),
                  onTap: () => Navigator.pop(ctx, SwapChoice(a.exercise.id, keep: keep)),
                ),
              ),
          ]),
        ),
      ),
    ),
  );
}

/// Matériel utilisé parmi celui du client (« Haltères », « Salle complète »…).
String _equipmentLabel(Exercise e, Set<Equipment> eq) {
  final used = e.equipment.where(eq.contains).toList();
  final pick = used.where((x) => x != Equipment.salleComplete).firstOrNull ?? used.firstOrNull ?? e.equipment.first;
  return pick == Equipment.salleComplete ? 'salle' : pick.label.toLowerCase();
}
