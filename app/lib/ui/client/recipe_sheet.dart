// Recette pas à pas d'un repas du plan : ingrédients aux grammages du client, prix estimé, étapes.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/planner.dart';
import '../../core/prices.dart';
import '../../core/recipes.dart';
import 'meals_tab.dart' show fmtG;

Future<void> openRecipeSheet(BuildContext context, PlannedMeal meal) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RecipeSheet(meal: meal),
    );

class RecipeSheet extends StatelessWidget {
  const RecipeSheet({super.key, required this.meal});
  final PlannedMeal meal;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = recipeFor(meal.dish);
    final cost = mealCostDh(meal.ingredients);
    final steps = r.steps;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Text(meal.dish.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            Chip(avatar: const Icon(Icons.timer_outlined, size: 18), label: Text(tr('${r.minutes} min'))),
            Chip(key: const Key('recipe-cost'), avatar: const Icon(Icons.payments_outlined, size: 18), label: Text(tr('≈ ${fmtDh(cost)}'))),
          ]),
          const SizedBox(height: 8),
          Text(tr('Ingrédients (ta portion)'), style: t.titleSmall),
          for (final i in meal.ingredients)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text('• ${fmtG(i.grams)} ${i.food.name}')),
                Text(fmtDh(ingredientCostDh(i.foodId, i.grams)), style: t.bodySmall),
              ]),
            ),
          const SizedBox(height: 12),
          Text(tr('Étapes'), style: t.titleSmall),
          for (var n = 0; n < steps.length; n++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(radius: 14, child: Text('${n + 1}')),
              title: Text(steps[n]),
            ),
          Text(tr('Prix moyens au Maroc : ils varient selon la ville et la saison.'), style: t.bodySmall),
        ]),
      ),
    );
  }
}
