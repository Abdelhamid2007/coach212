// Éléments visuels de « Mon assiette » : autocollants des aliments, assiette où l'on dépose,
// jauges du repas, objectifs du jour (macros, vitamines et minéraux), réglage d'une portion.
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dishes.dart';
import '../../core/food_alternatives.dart';
import '../../core/foods.dart';
import '../../core/models.dart';
import '../../core/nutrition.dart';
import '../../core/plate.dart';
import '../../core/prices.dart';
import '../../core/supplements.dart';
import '../common.dart';

String _g(double v) => v >= 10 ? '${v.round()}' : v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);

/// Image d'un aliment en autocollant (repli : l'emoji).
class FoodSticker extends StatelessWidget {
  const FoodSticker(this.foodId, {super.key, this.size = 56});
  final String foodId;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
        foodImageAsset(foodId),
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => SizedBox(
          width: size,
          height: size,
          child: Center(child: Text(lookOf(foodId).emoji, style: TextStyle(fontSize: size * 0.62))),
        ),
      );
}

// ---------------------------------------------------------------------------
// Objectifs du jour
// ---------------------------------------------------------------------------

/// En-tête sombre : objectifs calculés par l'app et total des assiettes composées.
class TargetsHero extends StatelessWidget {
  const TargetsHero({
    super.key,
    required this.targets,
    required this.total,
    required this.micros,
    required this.microGoals,
    required this.costDh,
    required this.budgetDh,
    required this.onShopping,
    required this.onBudget,
    required this.onMicros,
  });
  final Targets targets;
  final Macros total;
  final Map<Micro, double> micros;
  final Map<Micro, double> microGoals;
  final double costDh;
  final int? budgetDh;
  final VoidCallback onShopping;
  final VoidCallback onBudget;
  final VoidCallback onMicros;

  @override
  Widget build(BuildContext context) {
    final over = total.kcal > targets.kcal * 1.08;
    return Container(
      decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(28)),
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('TES OBJECTIFS DU JOUR'), style: const TextStyle(color: lime, fontWeight: FontWeight.w900, letterSpacing: 1.2, fontSize: 12)),
              Text(tr('Calculés pour toi. Les assiettes, c\'est toi qui les composes.'), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
            ]),
          ),
          IconButton(icon: const Icon(Icons.shopping_cart_outlined, color: Colors.white), tooltip: tr('Liste de courses'), onPressed: onShopping),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          RingProgress(
            value: targets.kcal <= 0 ? 0 : total.kcal / targets.kcal,
            size: 112,
            stroke: 11,
            color: over ? saffron : lime,
            track: Colors.white.withValues(alpha: 0.12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${total.kcal.round()}', style: const TextStyle(fontFamily: 'Anton', color: Colors.white, fontSize: 28, height: 1.1)),
              Text(tr('/ ${targets.kcal} kcal'), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(children: [
              _HeroBar(label: tr('Protéines'), value: total.protein, goal: targets.proteinG.toDouble(), color: proteinColor),
              _HeroBar(label: tr('Glucides'), value: total.carbs, goal: targets.carbsG.toDouble(), color: carbsColor),
              _HeroBar(label: tr('Lipides'), value: total.fat, goal: targets.fatG.toDouble(), color: fatColor),
            ]),
          ),
          const SizedBox(width: 8),
        ]),
        const SizedBox(height: 12),
        InkWell(
          key: const Key('micros-open'),
          borderRadius: BorderRadius.circular(16),
          onTap: onMicros,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              for (final m in Micro.values)
                Expanded(child: _MicroDot(micro: m, ratio: (microGoals[m] ?? 0) <= 0 ? 0 : micros[m]! / microGoals[m]!)),
              Icon(Icons.chevron_right, color: Colors.white.withValues(alpha: 0.6), size: 18),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Material(
            key: const Key('budget-tile'),
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onBudget,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(children: [
                  const Icon(Icons.savings_outlined, color: lime, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      budgetDh == null
                          ? tr('Tes assiettes : ≈ ${fmtDh(costDh)} · pas de limite de budget')
                          : tr('Tes assiettes : ≈ ${fmtDh(costDh)} sur ${fmtDh(budgetDh!.toDouble())} par jour'),
                      style: TextStyle(color: budgetDh != null && costDh > budgetDh! ? saffron : Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(Icons.edit_outlined, color: Colors.white.withValues(alpha: 0.6), size: 16),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _HeroBar extends StatelessWidget {
  const _HeroBar({required this.label, required this.value, required this.goal, required this.color});
  final String label;
  final double value, goal;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12))),
            Text.rich(TextSpan(children: [
              TextSpan(text: '${value.round()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              TextSpan(text: ' / ${goal.round()} g', style: TextStyle(color: Colors.white.withValues(alpha: 0.6))),
            ]), style: const TextStyle(fontSize: 12)),
          ]),
          const SizedBox(height: 3),
          ZoneBar(value: value, goal: goal, color: color, track: Colors.white.withValues(alpha: 0.12), height: 7),
        ]),
      );
}

class _MicroDot extends StatelessWidget {
  const _MicroDot({required this.micro, required this.ratio});
  final Micro micro;
  final double ratio;
  static const _short = {
    Micro.fibres: 'Fib', Micro.calcium: 'Ca', Micro.fer: 'Fe', Micro.magnesium: 'Mg', Micro.potassium: 'K',
    Micro.zinc: 'Zn', Micro.vitC: 'C', Micro.vitD: 'D', Micro.b12: 'B12', Micro.omega3: 'ω3',
  };
  @override
  Widget build(BuildContext context) {
    final done = ratio >= 1;
    return Tooltip(
      message: '${micro.label} : ${(ratio * 100).round()} %',
      child: Column(children: [
        RingProgress(
          value: ratio,
          size: 30,
          stroke: 3.5,
          color: done ? lime : Colors.white.withValues(alpha: 0.85),
          track: Colors.white.withValues(alpha: 0.12),
          child: Text(_short[micro]!, style: TextStyle(color: done ? lime : Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

/// Barre avec la zone cible (90 à 110 % de l'objectif) marquée.
class ZoneBar extends StatelessWidget {
  const ZoneBar({super.key, required this.value, required this.goal, required this.color, required this.track, this.height = 10});
  final double value, goal;
  final Color color, track;
  final double height;
  @override
  Widget build(BuildContext context) {
    final r = goal <= 0 ? 0.0 : value / goal;
    // L'échelle va jusqu'à 125 % de l'objectif pour voir un dépassement.
    const scale = 1.25;
    return LayoutBuilder(builder: (_, c) {
      final w = c.maxWidth;
      return SizedBox(
        height: height,
        child: Stack(children: [
          Container(decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(99))),
          Positioned(
            left: w * 0.9 / scale,
            width: w * 0.2 / scale,
            top: 0,
            bottom: 0,
            child: Container(decoration: BoxDecoration(color: color.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(99))),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: (r / scale).clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Container(
              width: w * v,
              decoration: BoxDecoration(color: r > 1.1 ? saffron : color, borderRadius: BorderRadius.circular(99)),
            ),
          ),
        ]),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// Repas de la journée (petites assiettes)
// ---------------------------------------------------------------------------

class MealStrip extends StatelessWidget {
  const MealStrip({super.key, required this.goals, required this.plates, required this.selected, required this.eaten, required this.onSelect});
  final List<MealGoal> goals;
  final Map<int, List<PlateItem>> plates;
  final int selected;
  final List<int> eaten;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: goals.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final g = goals[i];
          final items = plates[i] ?? const <PlateItem>[];
          final kcal = plateMacros(items).kcal;
          final sel = i == selected;
          return GestureDetector(
            key: ValueKey('meal-$i'),
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 92,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: sel ? lime : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(children: [
                Stack(clipBehavior: Clip.none, children: [
                  RingProgress(
                    value: g.kcal <= 0 ? 0 : kcal / g.kcal,
                    size: 52,
                    stroke: 4,
                    color: sel ? ink : (kcal > g.kcal * 1.1 ? saffron : mint),
                    track: (sel ? ink : cs.onSurface).withValues(alpha: 0.12),
                    child: items.isEmpty
                        ? Icon(Icons.add, color: sel ? ink : cs.onSurfaceVariant)
                        : _MiniStack(items: items),
                  ),
                  if (eaten.contains(i))
                    const Positioned(right: -4, top: -4, child: CircleAvatar(radius: 9, backgroundColor: mint, child: Icon(Icons.check, size: 12, color: Colors.white))),
                ]),
                const SizedBox(height: 6),
                Text(g.slot.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: sel ? ink : null)),
                Text(tr('${kcal.round()} / ${g.kcal.round()}'), style: TextStyle(fontSize: 11, color: sel ? ink.withValues(alpha: 0.7) : cs.onSurfaceVariant)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _MiniStack extends StatelessWidget {
  const _MiniStack({required this.items});
  final List<PlateItem> items;
  @override
  Widget build(BuildContext context) {
    final shown = items.take(3).toList();
    return SizedBox(
      width: 40,
      height: 30,
      child: Stack(children: [
        for (var i = 0; i < shown.length; i++)
          Positioned(left: i * 10.0, top: i.isEven ? 4 : 0, child: FoodSticker(shown[i].foodId, size: 22)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// L'assiette
// ---------------------------------------------------------------------------

/// Grande assiette ronde : on y dépose les aliments (glisser) ; le bord se remplit avec les calories.
class PlateStage extends StatelessWidget {
  const PlateStage({super.key, required this.items, required this.goal, required this.onDrop, required this.onTapItem, required this.eaten});
  final List<PlateItem> items;
  final MealGoal goal;
  final ValueChanged<String> onDrop;
  final ValueChanged<int> onTapItem;
  final bool eaten;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final kcal = plateMacros(items).kcal;
    return LayoutBuilder(builder: (context, c) {
      final size = math.min(c.maxWidth, 330.0);
      return Center(
        child: DragTarget<String>(
          onWillAcceptWithDetails: (_) => !eaten,
          onAcceptWithDetails: (d) => onDrop(d.data),
          builder: (context, candidate, _) {
            final hover = candidate.isNotEmpty;
            return AnimatedScale(
              scale: hover ? 1.04 : 1,
              duration: const Duration(milliseconds: 160),
              child: SizedBox(
                key: const Key('plate'),
                width: size,
                height: size,
                child: Stack(clipBehavior: Clip.none, children: [
                  // Bord : progression des calories du repas.
                  Positioned.fill(
                    child: RingProgress(
                      value: goal.kcal <= 0 ? 0 : kcal / goal.kcal,
                      size: size,
                      stroke: 9,
                      color: kcal > goal.kcal * 1.1 ? saffron : lime,
                      track: (dark ? Colors.white : ink).withValues(alpha: 0.08),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: dark
                                ? [const Color(0xFF34342F), const Color(0xFF26261F), const Color(0xFF1C1C18)]
                                : [Colors.white, const Color(0xFFFBFAF6), const Color(0xFFEDEAE1)],
                            stops: const [0, 0.72, 1],
                          ),
                          border: Border.all(color: hover ? lime : (dark ? Colors.white12 : Colors.black12), width: hover ? 3 : 1),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.12), blurRadius: 24, offset: const Offset(0, 10)),
                            if (hover) BoxShadow(color: lime.withValues(alpha: 0.5), blurRadius: 30),
                          ],
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(size * 0.09),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: (dark ? Colors.white : ink).withValues(alpha: 0.05), width: 1.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (items.isEmpty)
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(size * 0.2),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(hover ? Icons.download : Icons.pan_tool_alt_outlined, size: 34, color: Theme.of(context).hintColor),
                          const SizedBox(height: 6),
                          Text(
                            hover ? tr('Lâche ici !') : tr('Assiette vide.\nTouche ou glisse des aliments ici.'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600),
                          ),
                        ]),
                      ),
                    ),
                  for (var i = 0; i < items.length; i++) _placed(context, i, size),
                  // Calories au bas de l'assiette.
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          eaten ? tr('Mangé ✓ · ${kcal.round()} kcal') : tr('${kcal.round()} / ${goal.kcal.round()} kcal'),
                          style: const TextStyle(color: lime, fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            );
          },
        ),
      );
    });
  }

  Widget _placed(BuildContext context, int i, double size) {
    final n = items.length;
    final s = n <= 3 ? size * 0.25 : (n <= 6 ? size * 0.21 : size * 0.17);
    Offset pos;
    if (n == 1) {
      pos = Offset.zero;
    } else {
      // Jusqu'à 7 aliments en cercle ; au-delà, un cercle intérieur.
      final outer = math.min(n, 7);
      final inner = n - outer;
      final ring = i < outer ? 0 : 1;
      final k = ring == 0 ? i : i - outer;
      final count = ring == 0 ? outer : inner;
      final radius = ring == 0 ? size * (n <= 3 ? 0.2 : 0.26) : size * 0.1;
      final a = -math.pi / 2 + k * 2 * math.pi / count + (ring == 1 ? math.pi / count : 0);
      pos = Offset(math.cos(a) * radius, math.sin(a) * radius);
    }
    final it = items[i];
    return Positioned(
      left: size / 2 + pos.dx - s / 2,
      top: size / 2 + pos.dy - s / 2 - 6,
      child: GestureDetector(
        key: ValueKey('plate-item-${it.foodId}'),
        onTap: eaten ? null : () => onTapItem(i),
        child: TweenAnimationBuilder<double>(
          key: ValueKey('pop-${it.foodId}'),
          tween: Tween(begin: 0.3, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FoodSticker(it.foodId, size: s),
            Transform.translate(
              offset: const Offset(0, -6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Color(it.look.pantry.color),
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
                ),
                child: Text(plateAmount(it.foodId, it.grams), style: const TextStyle(color: ink, fontSize: 10.5, fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Jauges du repas (protéines, glucides, lipides) et ce qu'il manque, en une phrase.
class MealGauges extends StatelessWidget {
  const MealGauges({super.key, required this.items, required this.goal, required this.costDh});
  final List<PlateItem> items;
  final MealGoal goal;
  final double costDh;

  /// Ce que dit l'app de l'assiette (pas de composition imposée, seulement l'écart aux objectifs).
  static (String, bool) verdict(List<PlateItem> items, MealGoal g) {
    final m = plateMacros(items);
    if (items.isEmpty) {
      return (tr('Objectif : ${g.kcal.round()} kcal · ${g.protein.round()} g de protéines · ${g.carbs.round()} g de glucides · ${g.fat.round()} g de lipides'), false);
    }
    final gaps = [
      (tr('protéines'), m.protein - g.protein, g.protein),
      (tr('glucides'), m.carbs - g.carbs, g.carbs),
      (tr('lipides'), m.fat - g.fat, g.fat),
    ];
    final over = gaps.where((x) => x.$3 > 0 && x.$2 > x.$3 * 0.15 && x.$2 >= 6).toList()..sort((a, b) => (b.$2 / b.$3).compareTo(a.$2 / a.$3));
    final under = gaps.where((x) => x.$3 > 0 && -x.$2 > x.$3 * 0.1 && -x.$2 >= 4).toList()..sort((a, b) => (a.$2 / a.$3).compareTo(b.$2 / b.$3));
    if (m.kcal > g.kcal * 1.1) {
      final extra = (m.kcal - g.kcal).round();
      return (over.isEmpty ? tr('$extra kcal de trop : réduis une portion.') : tr('$extra kcal de trop, surtout en ${over.first.$1} : réduis une portion.'), false);
    }
    if (under.length > 1) return (tr('Encore ${(-under.first.$2).round()} g de ${under.first.$1} et ${(-under[1].$2).round()} g de ${under[1].$1}.'), false);
    if (under.isNotEmpty) return (tr('Encore ${(-under.first.$2).round()} g de ${under.first.$1}.'), false);
    if (over.isNotEmpty) return (tr('Un peu trop de ${over.first.$1} (+${over.first.$2.round()} g).'), false);
    return (tr('Assiette équilibrée, bravo !'), true);
  }

  @override
  Widget build(BuildContext context) {
    final m = plateMacros(items);
    final cs = Theme.of(context).colorScheme;
    final (text, ok) = verdict(items, goal);
    Widget bar(String label, double v, double goal, Color c) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              ZoneBar(value: v, goal: goal, color: c, track: cs.onSurface.withValues(alpha: 0.08), height: 9),
              const SizedBox(height: 2),
              Text('${v.round()} / ${goal.round()} g', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            ]),
          ),
        );
    return Column(children: [
      Row(children: [
        bar(tr('Protéines'), m.protein, goal.protein, proteinColor),
        bar(tr('Glucides'), m.carbs, goal.carbs, carbsColor),
        bar(tr('Lipides'), m.fat, goal.fat, fatColor),
      ]),
      const SizedBox(height: 10),
      Container(
        key: const Key('plate-verdict'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: ok ? mint.withValues(alpha: 0.15) : cs.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Icon(ok ? Icons.verified : Icons.tips_and_updates_outlined, size: 20, color: ok ? mint : cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
          if (items.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              goal.budgetDh == null ? '≈ ${fmtDh(costDh)}' : '${fmtDh(costDh)} / ${fmtDh(goal.budgetDh!)}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: goal.budgetDh != null && costDh > goal.budgetDh! * 1.05 ? saffron : cs.onSurfaceVariant),
            ),
          ],
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Garde-manger
// ---------------------------------------------------------------------------

/// Aliment du garde-manger : toucher l'ajoute, maintenir permet de le glisser sur l'assiette.
class PantryTile extends StatelessWidget {
  const PantryTile({super.key, required this.food, required this.onAdd, required this.onDragStart, required this.onDragEnd, this.inPlateGrams, this.warning});
  final Food food;
  final VoidCallback onAdd;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final double? inPlateGrams;
  final String? warning;

  String _key() {
    final f = food;
    final s = supplementById[f.id];
    if (s != null) return s.tag;
    if (f.kcal <= 0) return '';
    if (f.protein * 4 >= 0.3 * f.kcal) return tr('P ${_g(f.protein)} g');
    if (f.fat * 9 >= 0.6 * f.kcal) return tr('L ${_g(f.fat)} g');
    if (f.carbs * 4 >= 0.5 * f.kcal) return tr('G ${_g(f.carbs)} g');
    return '${f.kcal.round()} kcal';
  }

  @override
  Widget build(BuildContext context) {
    final look = lookOf(food.id);
    final cs = Theme.of(context).colorScheme;
    final tile = Container(
      decoration: BoxDecoration(
        color: Color(look.pantry.color).withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.16 : 0.3),
        borderRadius: BorderRadius.circular(20),
        border: inPlateGrams != null ? Border.all(color: ink.withValues(alpha: 0.7), width: 2) : null,
      ),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Stack(clipBehavior: Clip.none, children: [
        Column(children: [
          FoodSticker(food.id, size: 50),
          const SizedBox(height: 4),
          Text(
            food.name.replaceAll(RegExp(r' \(.*\)'), ''),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.15),
          ),
          const Spacer(),
          Text(_key(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
        ]),
        if (inPlateGrams != null)
          Positioned(
            right: 0,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(99)),
              child: Text(plateAmount(food.id, inPlateGrams!), style: const TextStyle(color: lime, fontSize: 9.5, fontWeight: FontWeight.w900)),
            ),
          ),
        if (warning != null)
          Positioned(left: 0, top: -2, child: Tooltip(message: warning!, child: const Icon(Icons.warning_amber_rounded, size: 16, color: saffron))),
      ]),
    );
    return LongPressDraggable<String>(
      data: food.id,
      delay: const Duration(milliseconds: 180),
      onDragStarted: onDragStart,
      onDragEnd: (_) => onDragEnd(),
      onDraggableCanceled: (_, _) => onDragEnd(),
      feedback: Material(color: Colors.transparent, child: Transform.rotate(angle: -0.12, child: FoodSticker(food.id, size: 84))),
      childWhenDragging: Opacity(opacity: 0.35, child: tile),
      child: GestureDetector(key: ValueKey('pantry-${food.id}'), onTap: onAdd, child: tile),
    );
  }
}

// ---------------------------------------------------------------------------
// Réglage d'une portion
// ---------------------------------------------------------------------------

/// Résultat du réglage : nouvelle quantité, aliment remplacé, ou retiré (grams = 0).
class PortionResult {
  const PortionResult(this.foodId, this.grams);
  final String foodId;
  final double grams;
}

Future<PortionResult?> showPortionSheet(BuildContext context, PlateItem item, Profile p, Map<Micro, double> microGoals) =>
    showModalBottomSheet<PortionResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PortionSheet(item: item, profile: p, microGoals: microGoals),
    );

class _PortionSheet extends StatefulWidget {
  const _PortionSheet({required this.item, required this.profile, required this.microGoals});
  final PlateItem item;
  final Profile profile;
  final Map<Micro, double> microGoals;
  @override
  State<_PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<_PortionSheet> {
  late double grams = widget.item.grams;

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final f = it.food;
    final look = it.look;
    final max = math.max(look.portion * 4, grams * 1.5);
    final m = macrosOf(f, grams);
    final micros = microsOf(f.id, grams);
    final best = Micro.values.where((x) => x != Micro.fibres || f.fiber > 0).toList()
      ..sort((a, b) => (micros[b]! / widget.microGoals[b]!).compareTo(micros[a]! / widget.microGoals[a]!));
    final alts = hasAlternatives(f.id) ? alternativesFor(f.id, grams, widget.profile).take(8).toList() : const <FoodAlternative>[];
    final t = Theme.of(context).textTheme;
    final sup = supplementById[f.id];
    final tooMuch = sup?.warning(grams);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              decoration: BoxDecoration(color: Color(look.pantry.color).withValues(alpha: 0.35), shape: BoxShape.circle),
              padding: const EdgeInsets.all(8),
              child: FoodSticker(f.id, size: 72),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                if (f.unit != null) Text(f.unit!, style: t.bodySmall),
                if (sup != null) Text(tr('Complément alimentaire · ${sup.tag}'), style: t.bodySmall),
                Text('≈ ${fmtDh(ingredientCostDh(f.id, grams) * cityPriceFactor(widget.profile.city))}', style: t.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            IconButton.filledTonal(
              key: const Key('portion-minus'),
              onPressed: grams - look.step <= 0 ? null : () => setState(() => grams = grams - look.step),
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Center(
                child: Text(plateAmount(f.id, grams), key: const Key('portion-grams'), style: const TextStyle(fontFamily: 'Anton', fontSize: 40)),
              ),
            ),
            IconButton.filledTonal(key: const Key('portion-plus'), onPressed: () => setState(() => grams = grams + look.step), icon: const Icon(Icons.add)),
          ]),
          Slider(
            value: grams.clamp(look.step, max),
            min: look.step,
            max: max,
            divisions: math.max(1, ((max - look.step) / look.step).round()),
            activeColor: ink,
            onChanged: (v) => setState(() => grams = (v / look.step).round() * look.step),
          ),
          MacroPills(kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat),
          if (tooMuch != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, size: 18, color: saffron),
                const SizedBox(width: 6),
                Expanded(child: Text(tooMuch, key: const Key('supplement-warning'), style: t.bodySmall)),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final x in best.take(3))
              if (micros[x]! / widget.microGoals[x]! >= 0.03)
                SolidPill(tr('${x.label} ${(micros[x]! / widget.microGoals[x]! * 100).round()} % du jour'), color: fiberColor),
          ]),
          if (alts.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(tr('Pas trouvé ? Même apport avec :'), style: t.titleSmall),
            const SizedBox(height: 6),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final a in alts)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.pop(context, PortionResult(a.food.id, a.grams)),
                      child: Container(
                        width: 78,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(16)),
                        child: Column(children: [
                          FoodSticker(a.food.id, size: 40),
                          Text(a.food.name.replaceAll(RegExp(r' \(.*\)'), ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                          Text('${_g(a.grams)} g', style: const TextStyle(fontSize: 10)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          Row(children: [
            TextButton.icon(
              key: const Key('portion-remove'),
              onPressed: () => Navigator.pop(context, PortionResult(f.id, 0)),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('Retirer')),
            ),
            const Spacer(),
            FilledButton(
              key: const Key('portion-ok'),
              style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: ink),
              onPressed: () => Navigator.pop(context, PortionResult(f.id, grams)),
              child: Text(tr('OK'), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w900, color: ink)),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Vitamines et minéraux du jour
// ---------------------------------------------------------------------------

Future<void> showMicrosSheet(BuildContext context, {required Map<Micro, double> micros, required Map<Micro, double> goals, required Macros total, required Targets targets, required Profile profile}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(tr('Vitamines et minéraux'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          Text(tr('Repères pour un adulte (ANSES / EFSA), selon ton profil. Valeurs des aliments : moyennes, à titre indicatif.'), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final m in Micro.values) _MicroRow(micro: m, value: micros[m]!, goal: goals[m]!, profile: profile),
          GoalBar(label: tr('Sel (maximum)'), value: total.saltG, goal: targets.saltG, unit: 'g', isMax: true, color: saffron),
        ]),
      ),
    );

class _MicroRow extends StatelessWidget {
  const _MicroRow({required this.micro, required this.value, required this.goal, required this.profile});
  final Micro micro;
  final double value, goal;
  final Profile profile;
  @override
  Widget build(BuildContext context) {
    final sources = foods.where((f) => foodLooks.containsKey(f.id) && lookOf(f.id).pantry != Pantry.extras && foodAllowed(f.id, profile)).toList()
      ..sort((a, b) => microsOf(b.id, lookOf(b.id).portion)[micro]!.compareTo(microsOf(a.id, lookOf(a.id).portion)[micro]!));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GoalBar(label: micro.label, value: value, goal: goal, unit: micro.unit, color: value >= goal ? mint : stepsColor.withValues(alpha: 0.7)),
        Row(children: [
          Text(tr('Où en trouver :'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(width: 4),
          for (final f in sources.take(4))
            Tooltip(message: f.name, child: Padding(padding: const EdgeInsets.only(right: 2), child: FoodSticker(f.id, size: 26))),
        ]),
        if (micro == Micro.vitD)
          Text(tr('Le soleil en fournit l\'essentiel : 15 à 20 min bras découverts, la plupart des jours.'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
