// Onglet « Repas » : plan du jour avec grammages, remplacement, journal alimentaire, liste de courses.
import 'package:material_ui/material_ui.dart';

import '../../core/dishes.dart';
import '../../core/foods.dart';
import '../../core/models.dart';
import '../../core/planner.dart';
import '../../services/session.dart';
import '../common.dart';
import 'scan.dart';

String fmtG(double g) => g >= 10 ? '${g.round()} g' : '${g.toStringAsFixed(g == g.roundToDouble() ? 0 : 1)} g';

class MealsTab extends StatelessWidget {
  const MealsTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  List<PlannedMeal> _mealsWithSwaps(DayPlan plan, Map<String, dynamic> log) {
    final swaps = (log['swaps'] as Map?)?.cast<String, String>() ?? {};
    return [
      for (var i = 0; i < plan.meals.length; i++)
        () {
          final m = plan.meals[i];
          final swapId = swaps['$i'];
          final swap = swapId == null ? null : client.allDishes.where((d) => d.id == swapId).firstOrNull;
          return swap == null ? m : PlannedMeal(m.slot, swap, scaleDish(swap, m.targetKcal.toDouble()), m.targetKcal);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final key = isoDate(date);
    final log = client.dayLog(key);
    final plan = client.dayPlan(date);
    final meals = _mealsWithSwaps(plan, log);
    final eatenSlots = ((log['mealsEaten'] as List?) ?? []).cast<int>();
    final journal = client.foodsOn(key);
    final total = meals.fold(Macros.zero, (m, e) => m + e.macros);
    final t = Theme.of(context).textTheme;

    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: ListTile(
          leading: const Icon(Icons.restaurant),
          title: Text(plan.structure.label),
          subtitle: Text('Plan : ${total.kcal.round()} kcal · ${total.protein.round()} g prot. · ${total.carbs.round()} g gluc. · ${total.fat.round()} g lip. · sel ${total.saltG.toStringAsFixed(1)} g'),
          trailing: IconButton(icon: const Icon(Icons.shopping_cart), tooltip: 'Liste de courses (7 jours)', onPressed: () => _shopping(context)),
        ),
      ),
      if (client.nutritionNotes.isNotEmpty)
        Card(color: brand.withValues(alpha: 0.08), child: ListTile(leading: const Icon(Icons.sticky_note_2), title: const Text('Note du coach'), subtitle: Text(client.nutritionNotes))),
      for (final n in plan.notes) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('• $n', style: t.bodySmall)),
      for (var i = 0; i < meals.length; i++)
        _MealCard(
          meal: meals[i],
          eaten: eatenSlots.contains(i),
          onEaten: () => guard(context, () async {
            final m = meals[i];
            await client.logFood(date, name: m.dish.name, macros: m.macros, slot: m.slot.name, dishId: m.dish.id);
            await client.updateDayLog(date, {'mealsEaten': [...eatenSlots, i]});
          }, success: 'Repas ajouté au journal'),
          onSwap: () => _swap(context, i, meals[i], log),
        ),
      SectionTitle('Journal du jour', trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        TextButton.icon(icon: const Icon(Icons.qr_code_scanner), label: const Text('Scanner'), onPressed: () => scanAndShow(context, client, date)),
        TextButton.icon(icon: const Icon(Icons.add), label: const Text('Aliment'), onPressed: () => _addFood(context)),
      ])),
      if (journal.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Rien de noté pour le moment.')),
      for (final f in journal)
        Card(
          child: ListTile(
            dense: true,
            leading: f['data']['scan'] is Map ? ScanBadge(scan: f['data']['scan'] as Map) : null,
            title: Text(f['data']['name'] as String),
            subtitle: Text('${f['data']['kcal']} kcal · P ${f['data']['protein']} · G ${f['data']['carbs']} · L ${f['data']['fat']}${f['data']['grams'] != null ? ' · ${fmtG((f['data']['grams'] as num).toDouble())}' : ''}'),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => guard(context, () => client.deleteFood(f['id'] as String))),
          ),
        ),
      const SizedBox(height: 24),
    ]);
  }

  Future<void> _swap(BuildContext context, int index, PlannedMeal meal, Map<String, dynamic> log) async {
    final p = client.profile!;
    final options = client.allDishes
        .where((d) => d.id != meal.dish.id && (d.slots.contains(meal.slot) || (meal.slot == Slot.shour && d.slots.contains(Slot.petitDej))) && isCompatible(d, p))
        .toList();
    final chosen = await showModalBottomSheet<Dish>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => ListView(controller: scroll, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('Remplacer : ${meal.slot.label}', style: Theme.of(ctx).textTheme.titleMedium)),
          for (final d in options)
            ListTile(
              leading: DishPhoto(dish: d, size: 48),
              title: Text(d.name),
              subtitle: Text('Ajusté à ${meal.targetKcal} kcal'),
              onTap: () => Navigator.pop(ctx, d),
            ),
        ]),
      ),
    );
    if (chosen != null && context.mounted) {
      final swaps = {...((log['swaps'] as Map?) ?? {}), '$index': chosen.id};
      await guard(context, () => client.updateDayLog(date, {'swaps': swaps}));
    }
  }

  Future<void> _addFood(BuildContext context) async {
    await showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => _FoodPicker(client: client, date: date));
  }

  void _shopping(BuildContext context) {
    final totals = <String, double>{};
    for (var d = 0; d < 7; d++) {
      final day = date.add(Duration(days: d));
      final meals = _mealsWithSwaps(client.dayPlan(day), client.dayLog(isoDate(day)));
      for (final m in meals) {
        for (final i in m.ingredients) {
          if (i.foodId == 'sel' || i.foodId == 'epices') continue;
          totals[i.food.name] = (totals[i.food.name] ?? 0) + i.grams;
        }
      }
    }
    final sorted = totals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Liste de courses (7 jours)'),
        content: SizedBox(
          width: 400,
          child: ListView(shrinkWrap: true, children: [
            for (final e in sorted)
              ListTile(dense: true, title: Text(e.key), trailing: Text(e.value >= 1000 ? '${(e.value / 1000).toStringAsFixed(2)} kg' : fmtG(e.value))),
          ]),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.fact_check),
            label: const Text('Vérifier mon panier'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => BasketPage(client: client)));
            },
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ],
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({required this.meal, required this.eaten, required this.onEaten, required this.onSwap});
  final PlannedMeal meal;
  final bool eaten;
  final VoidCallback onEaten;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final m = meal.macros;
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DishPhoto(dish: meal.dish, size: 72),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(meal.slot.label.toUpperCase(), style: t.labelSmall?.copyWith(color: stepsColor, fontWeight: FontWeight.bold)),
                Text(meal.dish.name, style: t.titleSmall),
                Text('${m.kcal.round()} kcal · P ${m.protein.round()} g · G ${m.carbs.round()} g · L ${m.fat.round()} g', style: t.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final i in meal.ingredients)
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('${fmtG(i.grams)} ${i.food.name}', style: const TextStyle(fontSize: 12)),
                avatar: i.food.salty ? const Icon(Icons.grain, size: 14, color: Colors.orange) : null,
              ),
          ]),
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            TextButton.icon(onPressed: onSwap, icon: const Icon(Icons.swap_horiz), label: const Text('Remplacer')),
            eaten
                ? const Chip(avatar: Icon(Icons.check, color: Colors.green), label: Text('Mangé'))
                : FilledButton.tonalIcon(onPressed: onEaten, icon: const Icon(Icons.check), label: const Text('J\'ai mangé ça')),
          ]),
        ]),
      ),
    );
  }
}

class _FoodPicker extends StatefulWidget {
  const _FoodPicker({required this.client, required this.date});
  final ClientData client;
  final DateTime date;
  @override
  State<_FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends State<_FoodPicker> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final p = widget.client.profile!;
    final list = foods.where((f) => q.isEmpty || f.name.toLowerCase().contains(q.toLowerCase())).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (_, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Chercher un aliment'), onChanged: (v) => setState(() => q = v)),
        ),
        Expanded(
          child: ListView(controller: scroll, children: [
            for (final f in list)
              ListTile(
                title: Text(f.name),
                subtitle: Text([
                  '${f.kcal.round()} kcal/100 g',
                  ?f.unit,
                  if (f.allergens.any(p.allergies.contains)) '⚠️ allergène',
                  if (f.salty) 'très salé',
                ].join(' · ')),
                onTap: () async {
                  final ctrl = TextEditingController(text: '100');
                  final g = await showDialog<double>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(f.name),
                      content: TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: 'g', helperText: f.unit)),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))), child: const Text('Ajouter')),
                      ],
                    ),
                  );
                  if (g == null || !context.mounted) return;
                  await guard(context, () => widget.client.logFood(widget.date, name: f.name, macros: macrosOf(f, g), grams: g), success: 'Ajouté');
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ]),
        ),
      ]),
    );
  }
}
