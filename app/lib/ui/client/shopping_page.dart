// Liste de courses automatique : générée depuis les repas prévus (3 jours, 7 jours ou jusqu'à dimanche),
// par rayon, avec les quantités à acheter et un prix indicatif au souk ou au supermarché.
// Les articles cochés (achetés ou déjà à la maison) sont gardés sur l'appareil.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/dishes.dart';
import '../../core/prices.dart';
import '../../core/shopping.dart';
import '../../services/session.dart';
import '../common.dart';
import 'scan.dart';

const kShopPlacePref = 'coach212_courses_lieu';

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key, required this.client, required this.from, required this.mealsOn});
  final ClientData client;
  final DateTime from;
  /// Ingrédients de chaque repas prévu ce jour-là (plats et aliments remplacés compris).
  final List<List<Ingredient>> Function(DateTime day) mealsOn;

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  ShoppingPeriod _period = ShoppingPeriod.week;
  ShopPlace _place = ShopPlace.souk;
  Set<String> _done = {};
  SharedPreferences? _prefs;

  DateTime get _from => DateTime(widget.from.year, widget.from.month, widget.from.day);

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _prefs = p;
        _place = ShopPlace.values.asNameMap()[p.getString(kShopPlacePref)] ?? ShopPlace.souk;
        _done = (p.getStringList(shoppingPrefKey(_from)) ?? const []).toSet();
      });
    });
  }

  ShoppingList _build() {
    final days = _period.daysFrom(_from);
    return buildShoppingList([
      for (var d = 0; d < days; d++) ...widget.mealsOn(DateTime(_from.year, _from.month, _from.day + d)),
    ], days: days, city: widget.client.profile?.city);
  }

  void _toggle(String id) {
    setState(() => _done.contains(id) ? _done.remove(id) : _done.add(id));
    _prefs?.setStringList(shoppingPrefKey(_from), _done.toList());
  }

  void _clear() {
    setState(() => _done.clear());
    _prefs?.remove(shoppingPrefKey(_from));
  }

  Future<void> _share(ShoppingList list) async {
    final text = list.shareText(_place, skip: _done);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    toast(context, tr('Liste copiée'));
    await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hint = Theme.of(context).hintColor;
    final list = _build();
    final left = list.items.where((i) => !_done.contains(i.food.id)).length;
    final total = list.total(_place);
    final city = widget.client.profile?.city ?? 'Casablanca';
    final budget = widget.client.profile?.dailyFoodBudget;
    final remaining = list.total(_place, skip: _done);
    final other = ShopPlace.values.firstWhere((p) => p != _place);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Liste de courses')),
        actions: [
          IconButton(
            key: const Key('shopping-share'),
            icon: const Icon(Icons.share),
            tooltip: tr('Partager sur WhatsApp'),
            onPressed: list.items.isEmpty ? null : () => _share(list),
          ),
          IconButton(
            icon: const Icon(Icons.fact_check),
            tooltip: tr('Vérifier mon panier'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BasketPage(client: widget.client))),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        SegmentedButton<ShoppingPeriod>(
          key: const Key('shopping-period'),
          segments: [for (final p in ShoppingPeriod.values) ButtonSegment(value: p, label: Text(p.label))],
          selected: {_period},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _period = s.first),
        ),
        const SizedBox(height: 8),
        SegmentedButton<ShopPlace>(
          key: const Key('shopping-place'),
          segments: [
            ButtonSegment(value: ShopPlace.souk, icon: const Icon(Icons.storefront), label: Text(ShopPlace.souk.label)),
            ButtonSegment(value: ShopPlace.supermarche, icon: const Icon(Icons.local_grocery_store), label: Text(ShopPlace.supermarche.label)),
          ],
          selected: {_place},
          showSelectedIcon: false,
          onSelectionChanged: (s) {
            setState(() => _place = s.first);
            _prefs?.setString(kShopPlacePref, s.first.name);
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            key: const Key('shopping-cost'),
            leading: const Icon(Icons.payments_outlined),
            title: Text(tr('Budget estimé : ${fmtDh(total)}')),
            subtitle: Text([
              tr('${list.mealCount} repas sur ${list.days} jours, soit ${fmtDh(total / list.days)} par jour.'),
              if (_done.isNotEmpty) tr('Reste à acheter : $left articles, ${fmtDh(remaining)}.'),
              other == ShopPlace.supermarche
                  ? tr('Au supermarché : environ ${fmtDh(list.total(other))}.')
                  : tr('Au souk : environ ${fmtDh(list.total(other))}.'),
              if (budget != null) tr('Ton budget : ${fmtDh(budget.toDouble())} par jour.'),
              tr('Prix estimés pour $city, ils varient selon la saison.'),
            ].join('\n')),
          ),
        ),
        if (list.items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(tr('Aucun repas prévu sur cette période.'), textAlign: TextAlign.center),
          ),
        for (final e in list.byAisle.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
            child: Row(children: [
              Expanded(child: Text(e.key.label.toUpperCase(), style: t.labelMedium?.copyWith(fontWeight: FontWeight.bold, color: stepsColor))),
              Text(e.key.where, style: t.bodySmall?.copyWith(color: hint)),
            ]),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: [
              for (final i in e.value)
                CheckboxListTile(
                  key: Key('shop-${i.food.id}'),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _done.contains(i.food.id),
                  onChanged: (_) => _toggle(i.food.id),
                  title: Text(
                    i.food.name,
                    style: _done.contains(i.food.id) ? TextStyle(decoration: TextDecoration.lineThrough, color: hint) : null,
                  ),
                  subtitle: Text([
                    tr('${i.meals} repas'),
                    if (i.raw) tr('poids cru'),
                    '≈ ${fmtDh(i.cost(_place))}',
                  ].join(' · ')),
                  secondary: Text(i.quantity, style: t.titleSmall),
                ),
            ]),
          ),
        ],
        if (list.pantry.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              tr('Dans ton placard : ${list.pantry.map((f) => f.name).join(', ')}. Vérifie qu\'il en reste.'),
              style: t.bodySmall?.copyWith(color: hint),
            ),
          ),
        if (_done.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextButton.icon(onPressed: _clear, icon: const Icon(Icons.restart_alt), label: Text(tr('Tout décocher'))),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            tr('Coche ce que tu as acheté ou ce que tu as déjà à la maison. Viandes et poissons sont donnés en poids cru à acheter.'),
            style: t.bodySmall?.copyWith(color: hint),
          ),
        ),
      ]),
    );
  }
}
