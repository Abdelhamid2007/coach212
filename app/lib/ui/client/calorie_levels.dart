// Carte « Mes calories » : maintien, déficit (perdre) et surplus (prendre),
// montrée à la fin du questionnaire d'accueil et en permanence sur l'onglet Jour.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/nutrition.dart';
import '../common.dart';

String _kg(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

class CalorieLevelsCard extends StatelessWidget {
  const CalorieLevelsCard({super.key, required this.profile, this.weightKg, this.weightDate, this.background});
  final Profile profile;
  /// Dernière pesée (sinon le poids du profil).
  final double? weightKg;
  final DateTime? weightDate;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final levels = calorieLevels(profile, weightKg: weightKg);
    final mine = levelForGoal(profile.goal);
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget tile(CalorieLevel level, String emoji, String label, int kcal, String hint, Color color) {
      final active = level == mine;
      return Expanded(
        child: Container(
          key: ValueKey('kcal-level-${level.name}'),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: active ? 0.22 : 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: active ? color : Colors.transparent, width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$emoji ${label.toUpperCase()}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('$kcal', style: const TextStyle(fontFamily: 'Anton', fontSize: 24, height: 1.1))),
            Text(tr('kcal / jour'), style: t.bodySmall?.copyWith(fontSize: 11)),
            const SizedBox(height: 4),
            Text(hint, style: t.bodySmall?.copyWith(fontSize: 11, color: cs.onSurface.withValues(alpha: 0.7))),
            if (active) ...[
              const SizedBox(height: 4),
              Text(tr('Ton objectif'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.onSurface)),
            ],
          ]),
        ),
      );
    }

    final d = weightDate;
    final source = d == null
        ? tr('Calculé avec ton poids de ${_kg(levels.weightKg)} kg, ta taille, ton âge et ton activité.')
        : tr('Mis à jour avec ta pesée du ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} : ${_kg(levels.weightKg)} kg.');
    return Container(
      key: const Key('calorie-levels'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: background ?? Theme.of(context).cardColor, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Mes calories'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          tile(CalorieLevel.deficit, '📉', tr('Perdre'), levels.deficit, tr('≈ −${_kg(levels.weeklyLossKg)} kg / sem.'), mint),
          const SizedBox(width: 8),
          tile(CalorieLevel.maintenance, '⚖️', tr('Maintien'), levels.maintenance, tr('Même poids'), saffron),
          const SizedBox(width: 8),
          tile(CalorieLevel.surplus, '📈', tr('Prendre'), levels.surplus, tr('≈ +${_kg(levels.weeklyGainKg)} kg / sem.'), lime),
        ]),
        const SizedBox(height: 8),
        Text(source, style: t.bodySmall),
      ]),
    );
  }
}
