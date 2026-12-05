// Budget repas par jour (DH) : choisi dans le profil, modifiable dans Mon compte et dans l'onglet Repas.
// Le plan de repas choisit des plats dont le coût au souk de la ville du client tient dans ce budget.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models.dart';
import '../../core/prices.dart';
import '../../services/session.dart';
import '../common.dart';

/// Texte court du budget : « 50 DH par jour », « Pas de limite » ou « À renseigner ».
String foodBudgetLabel(int? dh) => dh == null
    ? tr('À renseigner')
    : dh <= 0
        ? tr('Pas de limite')
        : tr('${fmtDh(dh.toDouble())} par jour');

/// Choix du budget : montants proposés, autre montant ou pas de limite.
class FoodBudgetPicker extends StatefulWidget {
  const FoodBudgetPicker({super.key, required this.value, required this.onChanged, this.city});
  /// null = pas encore choisi, 0 = pas de limite.
  final int? value;
  final ValueChanged<int?> onChanged;
  final String? city;

  @override
  State<FoodBudgetPicker> createState() => _FoodBudgetPickerState();
}

class _FoodBudgetPickerState extends State<FoodBudgetPicker> {
  late bool custom = widget.value != null && widget.value! > 0 && !foodBudgetPresets.contains(widget.value);
  late final amount = TextEditingController(text: custom ? '${widget.value}' : '');

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = widget.value;
    final factor = cityPriceFactor(widget.city ?? 'Casablanca');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Combien peux-tu dépenser par jour pour tes repas ?'), style: t.titleSmall),
      const SizedBox(height: 4),
      Text(
        widget.city == null
            ? tr('Ton plan choisit des plats qui tiennent dans ce budget.')
            : factor > 1.5
                ? tr('Ton plan choisit des plats qui tiennent dans ce budget, aux prix de ${widget.city} (montant en dirhams).')
                : tr('Ton plan choisit des plats qui tiennent dans ce budget, aux prix du souk à ${widget.city}.'),
        style: t.bodySmall,
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final p in foodBudgetPresets)
          ChoiceChip(
            key: ValueKey('food-budget-$p'),
            label: Text('$p DH'),
            selected: !custom && v == p,
            onSelected: (_) {
              setState(() => custom = false);
              widget.onChanged(p);
            },
          ),
        ChoiceChip(
          key: const ValueKey('food-budget-custom'),
          label: Text(tr('Autre montant')),
          selected: custom,
          onSelected: (_) {
            setState(() => custom = true);
            final n = int.tryParse(amount.text.trim());
            if (n != null && n > 0) widget.onChanged(n);
          },
        ),
        ChoiceChip(
          key: const ValueKey('food-budget-none'),
          label: Text(tr('Pas de limite')),
          selected: !custom && v == 0,
          onSelected: (_) {
            setState(() => custom = false);
            widget.onChanged(0);
          },
        ),
      ]),
      if (custom)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextField(
            key: const ValueKey('food-budget-amount'),
            controller: amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('Montant par jour'), suffixText: tr('DH')),
            onChanged: (s) {
              final n = int.tryParse(s.trim());
              if (n != null && n > 0) widget.onChanged(n.clamp(1, 5000));
            },
          ),
        ),
      if (v != null && v > 0 && v < 25)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Budget très serré : le plan prend les plats les moins chers, sans baisser tes protéines.'),
              style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
        ),
    ]);
  }
}

/// Feuille pour choisir ou changer le budget, puis l'enregistrer dans le profil.
Future<void> showFoodBudgetSheet(BuildContext context, ClientData client) async {
  final profile = client.profile;
  if (profile == null) return;
  int? value = profile.foodBudgetDh;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Budget repas'), style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 12),
          FoodBudgetPicker(value: value, city: profile.city, onChanged: (v) => setLocal(() => value = v)),
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              key: const ValueKey('food-budget-save'),
              onPressed: value == null ? null : () => Navigator.pop(ctx, true),
              child: Text(tr('Enregistrer')),
            ),
          ),
        ]),
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  final p = Profile.fromJson(profile.toJson())
    ..foodBudgetDh = value
    // L'ancien interrupteur « Petit budget » est remplacé par le montant.
    ..budget = false;
  await guard(context, () => client.saveProfile(p),
      success: value! > 0 ? tr('Budget enregistré : tes repas tiennent dans ${fmtDh(value!.toDouble())} par jour') : tr('Budget enregistré'));
}

/// Clé locale : la carte « budget repas » a été remise à plus tard (date AAAA-MM-JJ).
const kFoodBudgetLaterPref = 'coach212_budget_repas_plus_tard';

/// Carte de l'onglet Jour pour les clients déjà inscrits qui n'ont pas encore donné leur budget.
/// « Pas maintenant » la cache 7 jours, sans jamais bloquer l'app.
class FoodBudgetAskCard extends StatefulWidget {
  const FoodBudgetAskCard({super.key, required this.client});
  final ClientData client;

  @override
  State<FoodBudgetAskCard> createState() => _FoodBudgetAskCardState();
}

class _FoodBudgetAskCardState extends State<FoodBudgetAskCard> {
  bool hidden = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final later = DateTime.tryParse(prefs.getString(kFoodBudgetLaterPref) ?? '');
      if (mounted) setState(() => hidden = later != null && DateTime.now().difference(later).inDays < 7);
    });
  }

  Future<void> _later() async {
    setState(() => hidden = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kFoodBudgetLaterPref, isoDate(DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.client.profile;
    if (hidden || p == null || p.foodBudgetDh != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: const Key('food-budget-ask'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(
              leading: const IconBadge(Icons.savings_outlined, color: Color(0xFF2E9E6A)),
              title: Text(tr('Quel est ton budget repas par jour ?')),
              subtitle: Text(tr('Ton plan de repas s\'adapte à ce que tu peux dépenser, aux prix de ${p.city}.')),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.end, children: [
                  TextButton(key: const Key('food-budget-later'), onPressed: _later, child: Text(tr('Pas maintenant'))),
                  FilledButton(
                    key: const Key('food-budget-open'),
                    onPressed: () => showFoodBudgetSheet(context, widget.client),
                    child: Text(tr('Choisir')),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
