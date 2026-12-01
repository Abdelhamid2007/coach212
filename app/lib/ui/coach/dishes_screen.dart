// Bibliothèque de plats du coach : création avec ingrédients en grammes et recherche de photo.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dishes.dart';
import '../../core/foods.dart';
import '../../core/models.dart';
import '../common.dart';

class DishesScreen extends StatefulWidget {
  const DishesScreen({super.key});
  @override
  State<DishesScreen> createState() => _DishesScreenState();
}

class _DishesScreenState extends State<DishesScreen> {
  List<Dish> mine = [];
  bool loading = true;
  String q = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.of(context).api.dishes();
      mine = list.map(Dish.fromJson).toList();
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  Future<void> _edit([Dish? d]) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => DishEditor(dish: d)));
    if (saved == true) _load();
  }

  String _tags(Dish d) => [
        '${d.macros.kcal.round()} kcal',
        tr('P ${d.macros.protein.round()} g'),
        if (d.allergens.isNotEmpty) d.allergens.map((a) => a.label.split(' ').first).join(', '),
        if (!d.highFodmap) tr('low-FODMAP'),
        if (!d.highGI) tr('IG bas/moyen'),
        if (d.salty) tr('salé'),
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    bool match(Dish d) => q.isEmpty || d.name.toLowerCase().contains(q.toLowerCase());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(child: TextField(decoration: InputDecoration(prefixIcon: Icon(Icons.search), labelText: tr('Chercher un plat')), onChanged: (v) => setState(() => q = v))),
        const SizedBox(width: 8),
        FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add), label: Text(tr('Nouveau plat'))),
      ]),
      SectionTitle(tr('Mes plats (${mine.length})')),
      if (mine.isEmpty) Text(tr('Crée tes propres recettes : elles seront proposées en priorité à tes clients compatibles.')),
      for (final d in mine.where(match))
        Card(child: ListTile(leading: DishPhoto(dish: d, size: 48), title: Text(d.name), subtitle: Text(_tags(d)), trailing: const Icon(Icons.edit), onTap: () => _edit(d))),
      SectionTitle(tr('Plats marocains de départ (${starterDishes.length})')),
      for (final d in starterDishes.where(match))
        Card(
          child: ListTile(
            leading: DishPhoto(dish: d, size: 48),
            title: Text(d.name),
            subtitle: Text('${d.slots.map((s) => s.label).join(', ')} · ${_tags(d)}'),
            trailing: IconButton(icon: const Icon(Icons.copy), tooltip: tr('Dupliquer pour modifier'), onPressed: () => _edit(Dish(id: '', name: tr('${d.name} (copie)'), slots: d.slots, ingredients: d.ingredients))),
          ),
        ),
    ]);
  }
}

class DishEditor extends StatefulWidget {
  const DishEditor({super.key, this.dish});
  final Dish? dish;
  @override
  State<DishEditor> createState() => _DishEditorState();
}

class _DishEditorState extends State<DishEditor> {
  late final name = TextEditingController(text: widget.dish?.name ?? '');
  late final description = TextEditingController(text: widget.dish?.description ?? '');
  late Set<Slot> slots = {...?widget.dish?.slots};
  late List<Ingredient> ingredients = [...?widget.dish?.ingredients];
  late String? photoUrl = widget.dish?.photoUrl;
  bool saving = false;

  Dish get draft => Dish(
        id: (widget.dish?.id.isNotEmpty ?? false) ? widget.dish!.id : 'c_${DateTime.now().millisecondsSinceEpoch}',
        name: name.text.trim(),
        slots: slots,
        ingredients: ingredients,
        description: description.text,
        photoUrl: photoUrl,
        custom: true,
      );

  Future<void> save() async {
    final d = draft;
    if (d.name.isEmpty || d.slots.isEmpty || d.ingredients.isEmpty) {
      toast(context, tr('Il faut un nom, au moins un créneau et un ingrédient.'));
      return;
    }
    setState(() => saving = true);
    await guard(context, () async {
      await AppScope.of(context).api.saveDish(d.id, d.toJson());
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => saving = false);
  }

  Future<void> searchPhoto() async {
    final api = AppScope.of(context).api;
    final ctrl = TextEditingController(text: name.text);
    List<Map<String, dynamic>> results = [];
    bool busy = false;
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> run() async {
            set(() => busy = true);
            try {
              results = await api.searchImages(ctrl.text);
            } catch (_) {
              results = [];
            }
            set(() => busy = false);
          }

          return AlertDialog(
            title: Text(tr('Photo du plat')),
            content: SizedBox(
              width: 520,
              height: 440,
              child: Column(children: [
                Row(children: [
                  Expanded(child: TextField(controller: ctrl, decoration: InputDecoration(labelText: tr('Recherche (ex. tajine poulet)')), onSubmitted: (_) => run())),
                  IconButton(icon: const Icon(Icons.search), onPressed: run),
                ]),
                const SizedBox(height: 8),
                if (busy) const LinearProgressIndicator(),
                Expanded(
                  child: results.isEmpty
                      ? Center(child: Text(tr('Photos libres de droits (Wikimedia Commons, Pexels).')))
                      : GridView.count(
                          crossAxisCount: 3,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          children: [
                            for (final r in results)
                              InkWell(
                                onTap: () => Navigator.pop(ctx, r['url'] as String),
                                child: Tooltip(
                                  message: '${r['source']} · ${r['credit']}',
                                  child: Image.network(r['thumb'] as String, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image)),
                                ),
                              ),
                          ],
                        ),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Fermer')))],
          );
        },
      ),
    );
    if (url != null) setState(() => photoUrl = url);
  }

  Future<void> addIngredient() async {
    String q = '';
    final food = await showDialog<Food>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('Ingrédient')),
          content: SizedBox(
            width: 420,
            height: 420,
            child: Column(children: [
              TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search)), onChanged: (v) => set(() => q = v)),
              Expanded(
                child: ListView(children: [
                  for (final f in foods.where((f) => f.name.toLowerCase().contains(q.toLowerCase())))
                    ListTile(dense: true, title: Text(f.name), subtitle: Text(tr('${f.kcal.round()} kcal/100 g')), onTap: () => Navigator.pop(ctx, f)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
    if (food != null) setState(() => ingredients.add(Ingredient(food.id, 100)));
  }

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final m = d.macros;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.dish?.id.isNotEmpty ?? false ? tr('Modifier le plat') : tr('Nouveau plat')),
        actions: [
          if (widget.dish?.id.isNotEmpty ?? false)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => guard(context, () async {
                await AppScope.of(context).api.deleteDish(widget.dish!.id);
                if (context.mounted) Navigator.pop(context, true);
              }),
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(onTap: searchPhoto, child: DishPhoto(key: ValueKey(photoUrl), dish: d.copyWith(photoUrl: photoUrl ?? ''), size: 96)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(children: [
              TextField(controller: name, decoration: InputDecoration(labelText: tr('Nom du plat')), onChanged: (_) => setState(() {})),
              const SizedBox(height: 8),
              TextField(controller: description, maxLines: 2, decoration: InputDecoration(labelText: tr('Préparation (facultatif)'))),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: searchPhoto, icon: const Icon(Icons.image_search), label: Text(tr('Chercher une photo sur internet')))),
            ]),
          ),
        ]),
        SectionTitle(tr('Créneaux')),
        Wrap(spacing: 8, children: [
          for (final s in Slot.values)
            FilterChip(label: Text(s.label), selected: slots.contains(s), onSelected: (on) => setState(() => on ? slots.add(s) : slots.remove(s))),
        ]),
        SectionTitle(tr('Ingrédients (portion de base)'), trailing: TextButton.icon(onPressed: addIngredient, icon: const Icon(Icons.add), label: Text(tr('Ajouter')))),
        for (var i = 0; i < ingredients.length; i++)
          Row(children: [
            Expanded(child: Text(ingredients[i].food.name)),
            SizedBox(
              width: 90,
              child: TextFormField(
                key: ValueKey('ing$i${ingredients[i].foodId}'),
                initialValue: ingredients[i].grams.round().toString(),
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(suffixText: 'g'),
                onChanged: (v) => setState(() => ingredients[i] = Ingredient(ingredients[i].foodId, double.tryParse(v) ?? ingredients[i].grams)),
              ),
            ),
            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => ingredients.removeAt(i))),
          ]),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              tr('${m.kcal.round()} kcal · P ${m.protein.round()} g · G ${m.carbs.round()} g · L ${m.fat.round()} g · fibres ${m.fiber.round()} g · sel ${m.saltG.toStringAsFixed(1)} g\n'
              'Allergènes : ${d.allergens.isEmpty ? 'aucun' : d.allergens.map((a) => a.label).join(', ')}\n'
              '${d.highFodmap ? 'Riche en FODMAP' : 'Compatible low-FODMAP'} · ${d.refluxTrigger ? 'irritant pour le reflux' : 'doux pour l\'estomac'} · ${d.highGI ? 'IG élevé' : 'IG bas/moyen'}\n'
              'Les grammages sont ajustés automatiquement à l\'objectif de chaque client.'),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: saving ? null : save, icon: const Icon(Icons.save), label: Text(tr('Enregistrer'))),
      ]),
    );
  }
}
