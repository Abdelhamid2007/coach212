// Onglet « Repas » : objectifs du jour calculés par l'app, assiettes composées par le client
// (garde-manger en images, glisser-déposer), journal alimentaire, liste de courses.
import 'dart:async';
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/food_alternatives.dart';
import '../../core/dishes.dart';
import '../../core/foods.dart';
import '../../core/models.dart';
import '../../core/plate.dart';
import '../../core/planner.dart';
import '../../core/prices.dart';
import '../../core/supplements.dart';
import '../../core/recipes.dart';
import '../../services/session.dart';
import '../common.dart';
import 'recipe_sheet.dart';
import 'shared_meal_sheet.dart';
import 'scan.dart';
import 'scan_food.dart';
import 'shopping_page.dart';
import 'food_budget.dart';
import 'plate_widgets.dart';
import '../../services/sounds.dart';

String fmtG(double g) => g >= 10 ? '${g.round()} g' : '${g.toStringAsFixed(g == g.roundToDouble() ? 0 : 1)} g';

/// Onglet « Repas » : l'app donne les objectifs (calories, macros, vitamines et minéraux) ;
/// le client compose chaque assiette en touchant ou en glissant les aliments du garde-manger.
class MealsTab extends StatefulWidget {
  const MealsTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;
  @override
  State<MealsTab> createState() => _MealsTabState();
}

class _MealsTabState extends State<MealsTab> {
  int? _selected;
  Map<int, List<PlateItem>>? _local;
  Timer? _save;
  bool _dragging = false;
  Pantry _pantry = Pantry.proteines;
  String _q = '';

  ClientData get client => widget.client;
  DateTime get date => widget.date;

  @override
  void didUpdateWidget(MealsTab old) {
    super.didUpdateWidget(old);
    if (isoDate(old.date) != isoDate(date)) {
      _flush(old.date);
      _local = null;
      _selected = null;
    }
  }

  @override
  void dispose() {
    _flush(date);
    super.dispose();
  }

  /// Idées de plats du plan (avec les alternatives choisies pour tous les repas), pour s'inspirer.
  List<PlannedMeal> _ideas(DateTime day) {
    final p = client.profile!;
    return [
      for (final m in client.dayPlan(day).meals)
        PlannedMeal(m.slot, m.dish, applyFoodSwaps(m.ingredients, const {}, p), m.targetKcal, targetProteinG: m.targetProteinG, additions: m.additions),
    ];
  }

  Map<int, List<PlateItem>> _plates(Map<String, dynamic> log) => _local ?? readPlates(log['plates']);

  void _set(Map<int, List<PlateItem>> plates) {
    setState(() => _local = plates);
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () => _flush(date));
  }

  void _flush(DateTime day) {
    _save?.cancel();
    _save = null;
    final plates = _local;
    if (plates == null) return;
    _local = null;
    client.updateDayLog(day, {'plates': writePlates(plates)}).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = client.profile!;
    final key = isoDate(date);
    final log = client.dayLog(key);
    final targets = client.targets(date);
    final ideas = _ideas(date);
    final totalShare = ideas.fold(0, (s, m) => s + m.targetKcal);
    final goals = mealGoals(targets, [for (final m in ideas) (m.slot, totalShare <= 0 ? 1.0 : m.targetKcal / totalShare)], dailyBudgetDh: p.dailyFoodBudget);
    final plates = _plates(log);
    final eaten = ((log['mealsEaten'] as List?) ?? []).whereType<int>().toList();
    final int sel = (_selected ?? _defaultMeal(goals, eaten)).clamp(0, math.max(0, goals.length - 1)).toInt();
    final items = plates[sel] ?? const <PlateItem>[];
    final all = [for (final e in plates.entries) if (e.key < goals.length) ...e.value];
    final total = plateMacros(all);
    final dayMicros = plateMicros(all);
    final microGoals = microTargets(p);
    final journal = client.foodsOn(key);
    final goal = goals.isEmpty ? null : goals[sel];
    final isEaten = eaten.contains(sel);
    final cost = plateCostDh(items, p.city);
    final inPlate = {for (final i in items) i.foodId};
    final hints = goal == null || isEaten
        ? const <PlateIdea>[]
        : [
            // Conseils du coach IA pour ce repas d'abord.
            for (final a in ideas[sel].additions)
              if (!inPlate.contains(a.foodId) && foodById.containsKey(a.foodId)) PlateIdea(a.foodId, a.grams, tr('Conseil de ton coach IA : ${a.reason}')),
            ...plateIdeas(items, goal, p, dayMicros: dayMicros).where((h) => !ideas[sel].additions.any((a) => a.foodId == h.foodId)),
          ];

    final list = ListView(padding: const EdgeInsets.all(16), children: [
      TargetsHero(
        targets: targets,
        total: total,
        micros: dayMicros,
        microGoals: microGoals,
        costDh: plateCostDh(all, p.city),
        budgetDh: p.dailyFoodBudget,
        onShopping: () => _shopping(context),
        onBudget: () => showFoodBudgetSheet(context, client),
        onMicros: () => showMicrosSheet(context, micros: dayMicros, goals: microGoals, total: total, targets: targets, profile: p),
      ),
      if (client.nutritionNotes.isNotEmpty)
        Card(margin: const EdgeInsets.only(top: 12), color: brand.withValues(alpha: 0.08), child: ListTile(leading: const Icon(Icons.sticky_note_2), title: Text(tr('Note du coach')), subtitle: Text(client.nutritionNotes))),
      const SizedBox(height: 14),
      MealStrip(goals: goals, plates: plates, selected: sel, eaten: eaten, onSelect: (i) => setState(() => _selected = i)),
      if (goal != null) ...[
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Text(goal.slot.label.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1, fontSize: 16)),
          ),
          if (!isEaten) ...[
            _ToolButton(key: const Key('plate-idea'), icon: Icons.lightbulb_outline, label: tr('Idée'), onTap: () => _ideaSheet(context, sel, ideas[sel], plates)),
            if (_yesterday(sel).isNotEmpty)
              _ToolButton(key: const Key('plate-yesterday'), icon: Icons.history, label: tr('Comme hier'), onTap: () => _set({...plates, sel: _yesterday(sel)})),
            if (items.isNotEmpty) _ToolButton(key: const Key('plate-clear'), icon: Icons.delete_sweep_outlined, label: tr('Vider'), onTap: () => _set({...plates, sel: []})),
          ],
        ]),
        const SizedBox(height: 8),
        PlateStage(
          items: items,
          goal: goal,
          eaten: isEaten,
          onDrop: (id) => _add(plates, sel, id),
          onTapItem: (i) => _editItem(context, plates, sel, i, microGoals),
        ),
        const SizedBox(height: 14),
        MealGauges(items: items, goal: goal, costDh: cost),
        if (hints.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('POUR COMPLÉTER'), style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8, fontSize: 12)),
          const SizedBox(height: 6),
          SizedBox(
            height: 86,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final h in hints)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Draggable<String>(
                    data: h.foodId,
                    affinity: Axis.vertical,
                    onDragStarted: () => setState(() => _dragging = true),
                    onDragEnd: (_) => setState(() => _dragging = false),
                    feedback: Material(color: Colors.transparent, child: FoodSticker(h.foodId, size: 80)),
                    child: _HintChip(key: ValueKey('hint-${h.foodId}'), idea: h, onTap: () => _add(plates, sel, h.foodId, grams: h.grams)),
                  ),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        if (isEaten)
          Center(child: Chip(avatar: const Icon(Icons.check, color: mint), label: Text(tr('Mangé, noté dans ton journal'))))
        else
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              key: const Key('plate-eaten'),
              style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: ink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
              onPressed: items.isEmpty ? null : () => _eaten(context, plates, sel, goal, eaten),
              icon: const Icon(Icons.check),
              label: Text(tr('J\'ai mangé ça'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, color: items.isEmpty ? null : ink)),
            ),
          ),
        _pantrySection(context, plates, sel, isEaten),
      ],
      SectionTitle(tr('Journal du jour')),
      LogButton(
        key: const Key('log-add-food'),
        icon: Icons.add,
        title: tr('Ajouter un aliment'),
        subtitle: tr('À la main, au gramme près'),
        onTap: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => FoodPicker(client: client, date: date)),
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
      if (journal.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(tr('Rien de noté pour le moment.'))),
      for (final f in journal)
        Card(
          child: ListTile(
            dense: true,
            leading: f['data']['scan'] is Map
                ? ScanBadge(scan: f['data']['scan'] as Map)
                : f['data']['photo'] is Map && f['data']['photo']['shared'] != null
                    ? Tooltip(message: tr('Plat partagé ou repas dehors (estimé)'), child: const Icon(Icons.groups_outlined))
                    : f['data']['photo'] is Map
                        ? Tooltip(message: tr('Estimé d\'après une photo'), child: const Icon(Icons.photo_camera_outlined))
                        : null,
            title: Text(tr(f['data']['name'] as String)),
            subtitle: Text(tr('${f['data']['kcal']} kcal · P ${f['data']['protein']} · G ${f['data']['carbs']} · L ${f['data']['fat']}${f['data']['grams'] != null ? ' · ${f['data']['photo'] is Map && f['data']['photo']['unit'] == 'ml' ? '${(f['data']['grams'] as num).round()} ml' : fmtG((f['data']['grams'] as num).toDouble())}' : ''}${f['data']['photo'] is Map ? ' · estimé' : ''}')),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => guard(context, () => client.deleteFood(f['id'] as String))),
          ),
        ),
      const SizedBox(height: 24),
    ]);

    return Stack(children: [
      list,
      // Pendant un glisser, l'assiette du repas reste à portée de doigt en haut de l'écran.
      if (_dragging && goal != null)
        Positioned(
          top: 12,
          left: 0,
          right: 0,
          child: Center(
            child: DragTarget<String>(
              onAcceptWithDetails: (d) => _add(plates, sel, d.data),
              builder: (context, cand, _) => AnimatedContainer(
                key: const Key('drop-bubble'),
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: cand.isNotEmpty ? lime : ink,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 16, offset: Offset(0, 6))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.restaurant, color: cand.isNotEmpty ? ink : lime),
                  const SizedBox(width: 8),
                  Flexible(child: Text(tr('Dépose dans : ${goal.slot.label}'), overflow: TextOverflow.ellipsis, style: TextStyle(color: cand.isNotEmpty ? ink : Colors.white, fontWeight: FontWeight.w800))),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  /// Repas proposé à l'ouverture : le premier pas encore mangé.
  int _defaultMeal(List<MealGoal> goals, List<int> eaten) {
    for (var i = 0; i < goals.length; i++) {
      if (!eaten.contains(i)) return i;
    }
    return 0;
  }

  List<PlateItem> _yesterday(int i) {
    final y = date.subtract(const Duration(days: 1));
    return readPlates(client.dayLog(isoDate(y))['plates'])[i] ?? const [];
  }

  void _add(Map<int, List<PlateItem>> plates, int sel, String foodId, {double? grams}) {
    final log = client.dayLog(isoDate(date));
    if (((log['mealsEaten'] as List?) ?? const []).contains(sel)) {
      toast(context, tr('Ce repas est déjà noté comme mangé.'));
      return;
    }
    final look = lookOf(foodId);
    final items = [...?plates[sel]];
    final i = items.indexWhere((x) => x.foodId == foodId);
    if (i >= 0) {
      items[i] = items[i].withGrams(items[i].grams + (grams ?? look.portion));
    } else {
      items.add(PlateItem(foodId, grams ?? look.portion));
    }
    Sounds.play(Sfx.tap);
    _set({...plates, sel: items});
  }

  Future<void> _editItem(BuildContext context, Map<int, List<PlateItem>> plates, int sel, int i, Map<Micro, double> microGoals) async {
    final items = [...?plates[sel]];
    final r = await showPortionSheet(context, items[i], client.profile!, microGoals);
    if (r == null || !mounted) return;
    final current = _plates(client.dayLog(isoDate(date)));
    final now = [...?current[sel]];
    final at = now.indexWhere((x) => x.foodId == items[i].foodId);
    if (at < 0) return;
    if (r.grams <= 0) {
      now.removeAt(at);
    } else if (r.foodId != now[at].foodId) {
      // Remplacé par un équivalent : fusionné s'il est déjà dans l'assiette.
      now.removeAt(at);
      final j = now.indexWhere((x) => x.foodId == r.foodId);
      if (j >= 0) {
        now[j] = now[j].withGrams(now[j].grams + r.grams);
      } else {
        now.insert(at, PlateItem(r.foodId, r.grams));
      }
    } else {
      now[at] = now[at].withGrams(r.grams);
    }
    _set({...current, sel: now});
  }

  Future<void> _eaten(BuildContext context, Map<int, List<PlateItem>> plates, int sel, MealGoal goal, List<int> eaten) async {
    final items = plates[sel] ?? const <PlateItem>[];
    _flush(date);
    await guard(context, () async {
      await client.logFood(date, name: plateLogName(items), macros: plateMacros(items), slot: goal.slot.name, grams: items.fold<double>(0, (s, i) => s + i.grams));
      await client.updateDayLog(date, {'mealsEaten': [...eaten, sel]});
    }, success: tr('Repas ajouté au journal'), sound: eaten.length + 1 >= plates.length ? Sfx.celebrate : Sfx.check);
  }

  Widget _pantrySection(BuildContext context, Map<int, List<PlateItem>> plates, int sel, bool eaten) {
    final p = client.profile!;
    final inPlate = {for (final i in plates[sel] ?? const <PlateItem>[]) i.foodId: i.grams};
    final q = _q.trim().toLowerCase();
    final shown = plateFoods.where((f) {
      if (!plateLooks.containsKey(f.id)) return false;
      if (q.isNotEmpty) return f.name.toLowerCase().contains(q) || f.nameFr.toLowerCase().contains(q);
      return lookOf(f.id).pantry == _pantry;
    }).toList()
      // Aliments compatibles avec la santé d'abord.
      ..sort((a, b) => (foodAllowed(a.id, p) ? 0 : 1).compareTo(foodAllowed(b.id, p) ? 0 : 1));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle(tr('Garde-manger')),
      Text(tr('Touche un aliment pour l\'ajouter, ou maintiens-le et glisse-le sur l\'assiette.'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      TextField(
        key: const Key('pantry-search'),
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Chercher dans le garde-manger'), isDense: true),
        onChanged: (v) => setState(() => _q = v),
      ),
      const SizedBox(height: 8),
      if (q.isEmpty)
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final c in Pantry.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: ValueKey('pantry-tab-${c.name}'),
                  label: Text(c.label),
                  selected: c == _pantry,
                  avatar: FoodSticker(plateLooks.entries.firstWhere((e) => e.value.pantry == c).key, size: 20),
                  selectedColor: Color(c.color),
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, color: c == _pantry ? ink : null),
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _pantry = c),
                ),
              ),
          ]),
        ),
      if (q.isEmpty && _pantry == Pantry.complements)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            tr('Whey, oméga 3, vitamines… : ajoute ce que tu prends, leurs calories, protéines, vitamines et minéraux comptent dans ton repas. Un complément ne remplace pas une assiette variée.'),
            key: const Key('supplements-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: 10),
      LayoutBuilder(builder: (context, c) {
        final cols = math.max(3, (c.maxWidth / 88).floor());
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in shown)
            SizedBox(
              width: w,
              height: 118,
              child: PantryTile(
                food: f,
                inPlateGrams: inPlate[f.id],
                warning: foodIncompatibilities(f, p).firstOrNull,
                onAdd: () => _add(plates, sel, f.id),
                onDragStart: () => setState(() => _dragging = true),
                onDragEnd: () => setState(() => _dragging = false),
              ),
            ),
        ]);
      }),
    ]);
  }

  /// Idées de plats pour ce repas, déjà ajustées aux objectifs : le client peut s'en servir comme point de départ.
  Future<void> _ideaSheet(BuildContext context, int sel, PlannedMeal idea, Map<int, List<PlateItem>> plates) async {
    final p = client.profile!;
    final others = client.allDishes
        .where((d) => d.id != idea.dish.id && (d.slots.contains(idea.slot) || (idea.slot == Slot.shour && d.slots.contains(Slot.petitDej))) && isCompatible(d, p))
        .take(8)
        .map((d) => idea.withDish(d, p))
        .toList();
    final chosen = await showModalBottomSheet<PlannedMeal>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Text(tr('Idées pour : ${idea.slot.label}'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text(tr('Déjà ajustées à tes objectifs. Mets-en une dans ton assiette puis change ce que tu veux.'), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final m in [idea, ...others]) _IdeaCard(meal: m, cost: mealCostInCity(m.ingredients, p.city), onUse: () => Navigator.pop(ctx, m)),
        ]),
      ),
    );
    if (chosen == null || !mounted) return;
    final merged = <String, double>{};
    for (final i in chosen.ingredients) {
      if (i.foodId == 'sel' || i.grams <= 0) continue;
      merged[i.foodId] = (merged[i.foodId] ?? 0) + i.grams;
    }
    _set({...plates, sel: [for (final e in merged.entries) PlateItem(e.key, e.value)]});
  }

  void _shopping(BuildContext context) {
    _flush(date);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ShoppingPage(
        client: client,
        from: date,
        // Assiettes composées ; pour un repas pas encore composé, l'idée du plan.
        mealsOn: (day) {
          final plates = readPlates(client.dayLog(isoDate(day))['plates']);
          final ideas = _ideas(day);
          return [
            for (var i = 0; i < ideas.length; i++)
              // Les compléments ne vont pas dans la liste de courses.
              plates[i]?.isNotEmpty == true ? [for (final x in plates[i]!) if (!isSupplement(x.foodId)) Ingredient(x.foodId, x.grams)] : ideas[i].ingredients,
          ];
        },
      ),
    ));
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: ActionChip(
          avatar: Icon(icon, size: 16),
          label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          visualDensity: VisualDensity.compact,
          onPressed: onTap,
        ),
      );
}

class _HintChip extends StatelessWidget {
  const _HintChip({super.key, required this.idea, required this.onTap});
  final PlateIdea idea;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final f = foodById[idea.foodId]!;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        width: 176,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Color(lookOf(f.id).pantry.color), width: 2),
        ),
        child: Row(children: [
          FoodSticker(f.id, size: 46),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('+ ${fmtG(idea.grams)} ${f.name.replaceAll(RegExp(r' \(.*\)'), '')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.15)),
              Text(idea.reason, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor, height: 1.15)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({required this.meal, required this.cost, required this.onUse});
  final PlannedMeal meal;
  final double cost;
  final VoidCallback onUse;
  @override
  Widget build(BuildContext context) {
    final m = meal.macros;
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            DishPhoto(dish: meal.dish, size: 56),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(meal.dish.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                MacroPills(kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat),
              ]),
            ),
          ]),
          const SizedBox(height: 6),
          for (final i in meal.ingredients.where((i) => i.aiReason != null))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('Ajouté par ton coach IA : ${fmtG(i.grams)} ${i.food.name}. ${i.aiReason}'), style: const TextStyle(fontSize: 12, color: Color(0xFF7B61FF))),
            ),
          Wrap(spacing: 2, children: [
            for (final i in meal.ingredients.where((i) => i.foodId != 'sel')) Tooltip(message: '${fmtG(i.grams)} ${i.food.name}', child: FoodSticker(i.foodId, size: 30)),
          ]),
          Text(tr('≈ ${fmtDh(cost)} · ${recipeFor(meal.dish).minutes} min'), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
          Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
            TextButton(key: ValueKey('recipe_${meal.dish.id}'), onPressed: () => openRecipeSheet(context, meal), child: Text(tr('Recette'))),
            FilledButton.tonal(key: ValueKey('idea-use-${meal.dish.id}'), onPressed: onUse, child: Text(tr('Dans mon assiette'), style: Theme.of(context).textTheme.labelLarge)),
          ]),
        ]),
      ),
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
