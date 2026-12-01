// « Plat partagé ou repas dehors » : noter en 3 gestes un tajine en famille ou un snack,
// sans peser. Le repas est ajouté au journal comme estimation.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/shared_meals.dart';
import '../../services/session.dart';
import '../common.dart';

Future<void> openSharedMealSheet(BuildContext context, ClientData client, DateTime date) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SharedMealSheet(client: client, date: date),
    );

class SharedMealSheet extends StatefulWidget {
  const SharedMealSheet({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;
  @override
  State<SharedMealSheet> createState() => _SharedMealSheetState();
}

class _SharedMealSheetState extends State<SharedMealSheet> {
  MealOutKind kind = MealOutKind.shared;
  SharedMeal? meal;
  PortionSize size = PortionSize.medium;
  int bread = 1;
  bool saving = false;

  Future<void> _add() async {
    final m = meal!;
    final macros = sharedMealMacros(m, size, m.withBread ? bread : 0);
    final name = m.withBread && bread > 0 ? tr('${m.name} + $bread pain') : m.name;
    setState(() => saving = true);
    var ok = false;
    await guard(context, () async {
      await widget.client.logFood(widget.date, name: name, macros: macros, photo: {'estimated': true, 'shared': m.id, 'portion': size.name});
      ok = true;
    }, success: tr('Ajouté au journal'));
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final list = sharedMeals.where((m) => m.kind == kind).toList();
    final m = meal;
    final macros = m == null ? null : sharedMealMacros(m, size, m.withBread ? bread : 0);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: ListView(shrinkWrap: true, children: [
            Text(tr('Plat partagé ou repas dehors'), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('Pas besoin de peser : choisis le plat et ta portion, l\'app estime le reste.'), style: t.bodySmall),
            const SizedBox(height: 12),
            SegmentedButton<MealOutKind>(
              segments: [
                ButtonSegment(value: MealOutKind.shared, icon: const Icon(Icons.groups), label: Text(tr('En famille'))),
                ButtonSegment(value: MealOutKind.outside, icon: const Icon(Icons.storefront), label: Text(tr('Dehors'))),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setState(() {
                kind = v.first;
                meal = null;
              }),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final x in list)
                ChoiceChip(
                  key: ValueKey('shared_${x.id}'),
                  label: Text(x.name),
                  selected: m?.id == x.id,
                  onSelected: (_) => setState(() => meal = x),
                ),
            ]),
            if (m != null) ...[
              const SizedBox(height: 16),
              Text(tr('Ma portion'), style: t.titleSmall),
              Text(tr('Moyenne : ${tr(m.portion)}'), style: t.bodySmall),
              const SizedBox(height: 6),
              SegmentedButton<PortionSize>(
                segments: [for (final p in PortionSize.values) ButtonSegment(value: p, label: Text(p.label))],
                selected: {size},
                onSelectionChanged: (v) => setState(() => size = v.first),
              ),
              if (m.withBread) ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: Text(tr('Morceaux de pain (1/4 de khobz)'), style: t.titleSmall)),
                  IconButton(tooltip: tr('Moins de pain'), onPressed: bread > 0 ? () => setState(() => bread--) : null, icon: const Icon(Icons.remove_circle_outline)),
                  Text('$bread', key: const Key('bread-count'), style: t.titleMedium),
                  IconButton(tooltip: tr('Plus de pain'), onPressed: bread < 6 ? () => setState(() => bread++) : null, icon: const Icon(Icons.add_circle_outline)),
                ]),
              ],
              const SizedBox(height: 8),
              Text(
                tr('Environ ${macros!.kcal.round()} kcal · P ${macros.protein.round()} g · G ${macros.carbs.round()} g · L ${macros.fat.round()} g'),
                key: const Key('shared-total'),
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(tr('Estimation : ton Coach IA en tient compte pour le reste de la journée.'), style: t.bodySmall),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: saving ? null : _add,
                icon: const Icon(Icons.check),
                label: Text(tr('Ajouter au journal')),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
