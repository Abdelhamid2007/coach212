// Onglet « Repas » : plan du jour avec grammages, remplacement d'un plat ou d'un aliment (alternatives),
// journal alimentaire, liste de courses.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/food_alternatives.dart';
import '../../core/dishes.dart';
import '../../core/foods.dart';
import '../../core/models.dart';
import '../../core/planner.dart';
import '../../core/prices.dart';
import '../../core/recipes.dart';
import '../../services/session.dart';
import '../common.dart';
import 'recipe_sheet.dart';
import 'shared_meal_sheet.dart';
import 'scan.dart';
import 'scan_food.dart';
import '../../services/sounds.dart';

String fmtG(double g) => g >= 10 ? '${g.round()} g' : '${g.toStringAsFixed(g == g.roundToDouble() ? 0 : 1)} g';

class MealsTab extends StatelessWidget {
  const MealsTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  List<PlannedMeal> _mealsWithSwaps(DayPlan plan, Map<String, dynamic> log) {
    final swaps = (log['swaps'] as Map?)?.cast<String, String>() ?? {};
    final foodSwaps = (log['foodSwaps'] as Map?) ?? const {};
    final p = client.profile!;
    return [
      for (var i = 0; i < plan.meals.length; i++)
        () {
          final m = plan.meals[i];
          final swapId = swaps['$i'];
          final swap = swapId == null ? null : client.allDishes.where((d) => d.id == swapId).firstOrNull;
          final meal = swap == null
              ? m
              : m.withDish(swap, p);
          // Les choix « ce repas seulement » passent après les choix permanents.
          return meal.withFoodSwaps(readSwaps(foodSwaps['$i']), p);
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
          subtitle: Text([if (plan.structureReason.isNotEmpty) plan.structureReason, tr('Plan : ${total.kcal.round()} kcal · ${total.protein.round()} g prot. · ${total.carbs.round()} g gluc. · ${total.fat.round()} g lip. · sel ${total.saltG.toStringAsFixed(1)} g')].join('\n')),
          trailing: IconButton(icon: const Icon(Icons.shopping_cart), tooltip: tr('Liste de courses (7 jours)'), onPressed: () => _shopping(context)),
        ),
      ),
      Card(
        child: SwitchListTile(
          key: const Key('budget-switch'),
          secondary: const Icon(Icons.savings_outlined),
          title: Text(tr('Petit budget')),
          subtitle: Text(tr('Environ ${fmtDh(meals.fold(0.0, (s, m) => s + mealCostDh(m.ingredients)))} pour les repas du jour (prix moyens au Maroc).')),
          value: client.profile!.budget,
          onChanged: (v) {
            final p = Profile.fromJson(client.profile!.toJson())..budget = v;
            guard(context, () => client.saveProfile(p), success: v ? tr('Plan petit budget : plats les moins chers en priorité') : tr('Plan normal'));
          },
        ),
      ),
      if (client.nutritionNotes.isNotEmpty)
        Card(color: brand.withValues(alpha: 0.08), child: ListTile(leading: const Icon(Icons.sticky_note_2), title: Text(tr('Note du coach')), subtitle: Text(client.nutritionNotes))),
      for (final n in plan.notes) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('• $n', style: t.bodySmall)),
      for (var i = 0; i < meals.length; i++)
        _MealCard(
          meal: meals[i],
          eaten: eatenSlots.contains(i),
          onEaten: () => guard(context, () async {
            final m = meals[i];
            await client.logFood(date, name: m.logName, macros: m.macros, slot: m.slot.name, dishId: m.dish.id);
            await client.updateDayLog(date, {'mealsEaten': [...eatenSlots, i]});
          }, success: tr('Repas ajouté au journal'), sound: eatenSlots.length + 1 >= meals.length ? Sfx.celebrate : Sfx.check),
          onSwap: () => _swap(context, i, meals[i], log),
          onFood: (ing) => _swapFood(context, i, ing, log),
        ),
      SectionTitle(tr('Journal du jour')),
      LogButton(
        key: const Key('log-add-food'),
        icon: Icons.add,
        title: tr('Ajouter un aliment'),
        subtitle: tr('À la main, au gramme près'),
        onTap: () => _addFood(context),
      ),
      LogButton(
        key: const Key('log-scan'),
        icon: Icons.center_focus_strong,
        title: tr('Scanner un aliment'),
        subtitle: tr('Photo du plat ou code-barres'),
        onTap: () => scanFood(context, client, date),
      ),
      LogButton(
        icon: Icons.groups,
        title: tr('Plat partagé ou dehors'),
        subtitle: tr('Tajine en famille, resto : ta part en 3 gestes'),
        filled: false,
        onTap: () => openSharedMealSheet(context, client, date),
      ),
      if (journal.isEmpty) Padding(padding: EdgeInsets.all(8), child: Text(tr('Rien de noté pour le moment.'))),
      for (final f in journal)
        Card(
          child: ListTile(
            dense: true,
            leading: f['data']['scan'] is Map
                ? ScanBadge(scan: f['data']['scan'] as Map)
                : f['data']['photo'] is Map && f['data']['photo']['shared'] != null
                    ? Tooltip(message: tr('Plat partagé ou repas dehors (estimé)'), child: Icon(Icons.groups_outlined))
                : f['data']['photo'] is Map
                    ? Tooltip(message: tr('Estimé d\'après une photo'), child: Icon(Icons.photo_camera_outlined))
                    : null,
            title: Text(tr(f['data']['name'] as String)),
            subtitle: Text(tr('${f['data']['kcal']} kcal · P ${f['data']['protein']} · G ${f['data']['carbs']} · L ${f['data']['fat']}${f['data']['grams'] != null ? ' · ${f['data']['photo'] is Map && f['data']['photo']['unit'] == 'ml' ? '${(f['data']['grams'] as num).round()} ml' : fmtG((f['data']['grams'] as num).toDouble())}' : ''}${f['data']['photo'] is Map ? ' · estimé' : ''}')),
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
          Padding(padding: const EdgeInsets.all(16), child: Text(tr('Remplacer : ${meal.slot.label}'), style: Theme.of(ctx).textTheme.titleMedium)),
          for (final d in options)
            ListTile(
              leading: DishPhoto(dish: d, size: 48),
              title: Text(d.name),
              subtitle: Text(tr('Ajusté à ${meal.targetKcal} kcal')),
              onTap: () => Navigator.pop(ctx, d),
            ),
        ]),
      ),
    );
    if (chosen != null && context.mounted) {
      final swaps = {...((log['swaps'] as Map?) ?? {}), '$index': chosen.id};
      // Nouveau plat : les alternatives choisies pour l'ancien plat de ce repas ne s'appliquent plus.
      final foodSwaps = {...((log['foodSwaps'] as Map?) ?? {})}..remove('$index');
      await guard(context, () => client.updateDayLog(date, {'swaps': swaps, 'foodSwaps': foodSwaps}));
    }
  }

  /// Le client ne trouve pas un aliment : il choisit une alternative pour ce repas ou pour tous ses repas.
  Future<void> _swapFood(BuildContext context, int index, Ingredient ing, Map<String, dynamic> log) async {
    final p = client.profile!;
    final origin = ing.replaces ?? ing.foodId;
    final grams = ing.originalGrams ?? ing.grams;
    final choice = await showModalBottomSheet<(String, bool)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FoodAlternativesSheet(
        original: foodById[origin]!,
        grams: grams,
        current: ing.foodId,
        alternatives: alternativesFor(origin, grams, p),
        permanent: p.foodSwaps[origin],
      ),
    );
    if (choice == null || !context.mounted) return;
    final (to, always) = choice;
    final all = {...((log['foodSwaps'] as Map?) ?? {})};
    final meal = readSwaps(all['$index']);
    if (always) {
      meal.remove(origin);
      final updated = Profile.fromJson(p.toJson());
      if (to == origin) {
        updated.foodSwaps.remove(origin);
      } else {
        updated.foodSwaps[origin] = to;
      }
      // Pour aujourd'hui, les choix « ce repas seulement » du même aliment sont remplacés par le choix permanent.
      for (final k in all.keys.toList()) {
        final m = readSwaps(all[k])..remove(origin);
        all[k] = m;
      }
      await guard(context, () async {
        await client.saveProfile(updated);
        await client.updateDayLog(date, {'foodSwaps': all});
      }, success: to == origin ? tr('Retour à ${foodById[origin]!.name} dans tous les repas') : tr('${foodById[to]!.name} dans tous les repas'));
    } else {
      // Revenir à l'aliment d'origine alors qu'un choix permanent existe : on le note pour ce repas.
      if (to == origin && !p.foodSwaps.containsKey(origin)) {
        meal.remove(origin);
      } else {
        meal[origin] = to;
      }
      all['$index'] = meal;
      await guard(context, () => client.updateDayLog(date, {'foodSwaps': all}));
    }
  }

  Future<void> _addFood(BuildContext context) async {
    await showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => FoodPicker(client: client, date: date));
  }

  void _shopping(BuildContext context) {
    final totals = <String, double>{};
    var cost = 0.0;
    for (var d = 0; d < 7; d++) {
      final day = date.add(Duration(days: d));
      final meals = _mealsWithSwaps(client.dayPlan(day), client.dayLog(isoDate(day)));
      for (final m in meals) {
        for (final i in m.ingredients) {
          cost += ingredientCostDh(i.foodId, i.grams);
          if (i.foodId == 'sel' || i.foodId == 'epices') continue;
          totals[i.food.name] = (totals[i.food.name] ?? 0) + i.grams;
        }
      }
    }
    final sorted = totals.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Liste de courses (7 jours)')),
        content: SizedBox(
          width: 400,
          child: ListView(shrinkWrap: true, children: [
            ListTile(
              key: const Key('shopping-cost'),
              dense: true,
              leading: const Icon(Icons.payments_outlined),
              title: Text(tr('Budget estimé : ${fmtDh(cost)}')),
              subtitle: Text(tr('Soit ${fmtDh(cost / 7)} par jour. Prix moyens, ils varient selon la ville et la saison.')),
            ),
            for (final e in sorted)
              ListTile(dense: true, title: Text(e.key), trailing: Text(e.value >= 1000 ? '${(e.value / 1000).toStringAsFixed(2)} kg' : fmtG(e.value))),
          ]),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.fact_check),
            label: Text(tr('Vérifier mon panier')),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => BasketPage(client: client)));
            },
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Fermer'))),
        ],
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({required this.meal, required this.eaten, required this.onEaten, required this.onSwap, required this.onFood});
  final PlannedMeal meal;
  final bool eaten;
  final VoidCallback onEaten;
  final VoidCallback onSwap;
  final void Function(Ingredient) onFood;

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
                const SizedBox(height: 4),
                MacroPills(kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat),
                const SizedBox(height: 2),
                Text(tr('≈ ${fmtDh(mealCostDh(meal.ingredients))} · ${recipeFor(meal.dish).minutes} min'), style: t.bodySmall?.copyWith(color: Theme.of(context).hintColor)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final i in meal.ingredients)
              if (hasAlternatives(i.replaces ?? i.foodId) && !eaten)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Alternatives à ${(i.replacedFood ?? i.food).name}'),
                  label: Text(
                    i.replaces == null ? '${fmtG(i.grams)} ${i.food.name}' : tr('${fmtG(i.grams)} ${i.food.name} (au lieu de ${i.replacedFood?.name})'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  avatar: i.aiReason != null
                      ? const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF7B61FF))
                      : Icon(i.replaces == null ? Icons.swap_horiz : Icons.published_with_changes, size: 14, color: i.replaces == null ? null : brand),
                  side: i.replaces == null ? null : BorderSide(color: brand),
                  onPressed: () => onFood(i),
                )
              else
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    i.replaces == null ? '${fmtG(i.grams)} ${i.food.name}' : tr('${fmtG(i.grams)} ${i.food.name} (au lieu de ${i.replacedFood?.name})'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  avatar: i.aiReason != null
                      ? const Icon(Icons.auto_awesome, size: 14, color: Color(0xFF7B61FF))
                      : i.food.salty
                          ? const Icon(Icons.grain, size: 14, color: Colors.orange)
                          : null,
                ),
          ]),
          // Ajouts du coach IA : pourquoi cet aliment est là.
          for (final i in meal.ingredients.where((i) => i.aiReason != null))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Ajouté par ton coach IA : ${fmtG(i.grams)} ${i.food.name}. ${i.aiReason}'), style: t.bodySmall?.copyWith(color: const Color(0xFF7B61FF))),
            ),
          if (!eaten && meal.ingredients.any((i) => hasAlternatives(i.replaces ?? i.foodId)))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Un aliment introuvable ? Touche-le pour choisir une alternative.'), style: t.bodySmall?.copyWith(color: Theme.of(context).hintColor)),
            ),
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            TextButton.icon(
              key: ValueKey('recipe_${meal.dish.id}'),
              onPressed: () => openRecipeSheet(context, meal),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(tr('Recette')),
            ),
            TextButton.icon(onPressed: onSwap, icon: const Icon(Icons.swap_horiz), label: Text(tr('Remplacer'))),
            eaten
                ? Chip(avatar: Icon(Icons.check, color: Colors.green), label: Text(tr('Mangé')))
                : FilledButton.tonalIcon(onPressed: onEaten, icon: const Icon(Icons.check), label: Text(tr('J\'ai mangé ça'))),
          ]),
        ]),
      ),
    );
  }
}

/// Choix d'une alternative à un aliment. Renvoie (aliment choisi, pour tous les repas).
class FoodAlternativesSheet extends StatefulWidget {
  const FoodAlternativesSheet({super.key, required this.original, required this.grams, required this.current, required this.alternatives, this.permanent});
  final Food original;
  final double grams;
  /// Aliment affiché actuellement dans le repas.
  final String current;
  final List<FoodAlternative> alternatives;
  /// Remplaçant déjà choisi pour tous les repas.
  final String? permanent;
  @override
  State<FoodAlternativesSheet> createState() => _FoodAlternativesSheetState();
}

class _FoodAlternativesSheetState extends State<FoodAlternativesSheet> {
  late bool always = widget.permanent != null;

  String _delta(double kcal) {
    final d = kcal.round();
    return d.abs() < 10 ? tr('mêmes calories') : '${d > 0 ? '+' : ''}$d kcal';
  }

  Widget _tile(FoodAlternative a) => ListTile(
        selected: a.food.id == widget.current,
        title: Text(a.food.name),
        subtitle: Text([
          fmtG(a.grams),
          tr('P ${a.macros.protein.round()} · G ${a.macros.carbs.round()} · L ${a.macros.fat.round()}${a.macros.fiber >= 3 ? ' · fibres ${a.macros.fiber.round()}' : ''}'),
          _delta(a.kcalDelta),
          if (!a.sameGroup) '${sourceLabel(a.key)}, ${a.key.label}',
          ?a.food.unit,
        ].join(' · ')),
        trailing: a.food.id == widget.current ? const Icon(Icons.check) : null,
        onTap: () => Navigator.pop(context, (a.food.id, always)),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final o = widget.original;
    final key = foodGroups[o.id]?.key;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(tr('Pas de ${o.name.toLowerCase()} ?'), style: t.titleMedium),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            tr('Choisis une alternative : la quantité est recalculée pour garder ${key?.label ?? 'les mêmes apports'} que ${fmtG(widget.grams)} de ${o.name.toLowerCase()}. '
            'Seuls les aliments compatibles avec ta santé et tes allergies sont proposés.'),
            style: t.bodySmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(tr('Ce repas')), icon: Icon(Icons.today)),
              ButtonSegment(value: true, label: Text(tr('Tous mes repas')), icon: Icon(Icons.repeat)),
            ],
            selected: {always},
            onSelectionChanged: (v) => setState(() => always = v.first),
          ),
        ),
        if (widget.current != o.id || (always && widget.permanent != null))
          ListTile(
            leading: const Icon(Icons.undo),
            title: Text(tr('Revenir à ${o.name}')),
            subtitle: Text(tr('${fmtG(widget.grams)} · ${macrosOf(o, widget.grams).kcal.round()} kcal')),
            onTap: () => Navigator.pop(context, (o.id, always)),
          ),
        if (widget.alternatives.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(tr('Aucune alternative compatible avec ton profil. Demande à ton Coach IA.'))),
        for (final a in widget.alternatives.where((a) => a.sameGroup)) _tile(a),
        if (widget.alternatives.any((a) => !a.sameGroup)) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(tr('Produits du commerce marocain'), style: t.titleSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Text(tr('Même apport en protéines, glucides, lipides ou fibres. Valeurs moyennes : vérifie l\'étiquette.'), style: t.bodySmall),
          ),
          for (final a in widget.alternatives.where((a) => !a.sameGroup)) _tile(a),
        ],
      ]),
    );
  }
}

class FoodPicker extends StatefulWidget {
  const FoodPicker({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;
  @override
  State<FoodPicker> createState() => FoodPickerState();
}

class FoodPickerState extends State<FoodPicker> {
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
          child: TextField(autofocus: true, decoration: InputDecoration(prefixIcon: Icon(Icons.search), labelText: tr('Chercher un aliment')), onChanged: (v) => setState(() => q = v)),
        ),
        Expanded(
          child: ListView(controller: scroll, children: [
            for (final f in list)
              ListTile(
                title: Text(f.name),
                subtitle: Text([
                  '${f.kcal.round()} kcal/100 g',
                  ?f.unit,
                  if (f.allergens.any(p.allergies.contains)) tr('⚠️ allergène'),
                  if (f.salty) tr('très salé'),
                ].join(' · ')),
                onTap: () async {
                  final ctrl = TextEditingController(text: '100');
                  final g = await showDialog<double>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(f.name),
                      content: TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: 'g', helperText: f.unit)),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
                        FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))), child: Text(tr('Ajouter'))),
                      ],
                    ),
                  );
                  if (g == null || !context.mounted) return;
                  await guard(context, () => widget.client.logFood(widget.date, name: f.nameFr, macros: macrosOf(f, g), grams: g), success: tr('Ajouté'));
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Grand bouton du journal (même format pour chaque façon de noter un repas).
class LogButton extends StatelessWidget {
  const LogButton({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap, this.filled = true});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? ink : Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: filled ? lime : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: filled ? BorderSide.none : BorderSide(color: lime.withValues(alpha: 0.7), width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            Sounds.play(Sfx.tap);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(children: [
              Icon(icon, color: filled ? ink : lime, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(color: fg.withValues(alpha: 0.75), fontSize: 13)),
                ]),
              ),
              Icon(Icons.chevron_right, color: fg.withValues(alpha: 0.7)),
            ]),
          ),
        ),
      ),
    );
  }
}
