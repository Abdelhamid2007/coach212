// Calories d'après une photo : le client photographie un plat, un aliment seul, une assiette variée
// ou une boisson ; l'IA estime aliments, portions, calories et macros ; le client corrige puis ajoute
// le tout au journal du jour. Tout est présenté comme une estimation.
import 'package:coach212/l10n/l10n.dart';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dishes.dart';
import '../../core/food_photo.dart';
import '../../services/api.dart';
import '../../services/session.dart';
import '../common.dart';

/// Choisir la source (appareil photo ou galerie), puis ouvrir l'analyse (de nouveau si le client reprend la photo).
Future<void> photoAndAnalyze(BuildContext context, ClientData client, DateTime date) async {
  while (context.mounted && await _photoOnce(context, client, date) == true) {}
}

Future<bool?> _photoOnce(BuildContext context, ClientData client, DateTime date) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 4),
          child: Text(tr('Calories d\'après une photo'), style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(tr('Plat, assiette, fruit, portion de viande ou boisson : photographie-le de haut, en entier, avec l\'assiette ou le verre visible.')),
        ),
        ListTile(leading: const IconBadge(Icons.photo_camera), title: Text(tr('Prendre la photo')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ListTile(leading: const IconBadge(Icons.photo_library), title: Text(tr('Choisir dans la galerie')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (source == null) return false;
  final file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
  if (file == null || !context.mounted) return false;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return false;
  return Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => FoodPhotoPage(client: client, date: date, bytes: bytes, filename: file.name),
  ));
}

class FoodPhotoPage extends StatefulWidget {
  const FoodPhotoPage({super.key, required this.client, required this.date, required this.bytes, this.filename = 'repas.jpg'});
  final ClientData client;
  final DateTime date;
  final Uint8List bytes;
  final String filename;
  @override
  State<FoodPhotoPage> createState() => _FoodPhotoPageState();
}

class _FoodPhotoPageState extends State<FoodPhotoPage> {
  final _hint = TextEditingController();
  PhotoAnalysis? _result;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  // Un champ par aliment (nom, quantité), recréés à chaque analyse.
  List<TextEditingController> _names = [];
  List<TextEditingController> _grams = [];

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  @override
  void dispose() {
    _hint.dispose();
    for (final c in [..._names, ..._grams]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _analyze() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = widget.client;
      final r = PhotoAnalysis.fromJson(await c.api.analyzeFoodPhoto(c.uid, widget.bytes, widget.filename, hint: _hint.text.trim()));
      for (final c in [..._names, ..._grams]) {
        c.dispose();
      }
      _names = [for (final i in r.items) TextEditingController(text: i.name)];
      _grams = [for (final i in r.items) TextEditingController(text: '${i.grams.round()}')];
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : tr('Erreur : $e'));
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addToJournal() async {
    final r = _result!;
    final chosen = [
      for (var i = 0; i < r.items.length; i++)
        if (r.items[i].included && r.items[i].grams > 0) i,
    ];
    if (chosen.isEmpty) return toast(context, tr('Coche au moins un aliment.'));
    setState(() => _saving = true);
    var ok = false;
    await guard(context, () async {
      for (final i in chosen) {
        final f = r.items[i];
        final name = _names[i].text.trim().isEmpty ? f.name : _names[i].text.trim();
        await widget.client.logFood(widget.date,
            name: name, macros: f.macros, grams: f.grams, photo: {'unit': f.unit, 'confidence': f.confidence, 'estimated': true});
      }
      ok = true;
    }, success: chosen.length == 1 ? tr('Ajouté au journal') : tr('${chosen.length} aliments ajoutés au journal'));
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = _result;
    final total = r?.total ?? Macros.zero;
    final canAdd = !_loading && r != null && r.isFood && total.kcal > 0;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Calories d\'après photo'))),
      bottomNavigationBar: canAdd
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: _saving ? null : _addToJournal,
                  icon: const Icon(Icons.add),
                  label: Text(tr('Ajouter au journal · ~${total.kcal.round()} kcal')),
                ),
              ),
            )
          : null,
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(widget.bytes, height: 200, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(height: 80, child: Icon(Icons.image, size: 48))),
        ),
        const SizedBox(height: 16),
        if (_loading)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Column(children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text(tr('Reconnaissance des aliments et estimation des portions…'), textAlign: TextAlign.center),
            ]),
          )
        else if (_error != null) ...[
          Text(_error!, textAlign: TextAlign.center, style: t.titleMedium),
          const SizedBox(height: 12),
          Center(child: FilledButton.tonalIcon(onPressed: _analyze, icon: const Icon(Icons.refresh), label: Text(tr('Réessayer')))),
        ] else if (r != null && !r.isFood) ...[
          const Icon(Icons.no_food, size: 40),
          const SizedBox(height: 8),
          Text(tr('Aucun aliment reconnu sur cette photo.'), textAlign: TextAlign.center, style: t.titleMedium),
          if (r.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.note, textAlign: TextAlign.center)),
          const SizedBox(height: 12),
          Center(
            child: FilledButton.tonalIcon(
              // Le parent rouvre l'appareil photo.
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.photo_camera),
              label: Text(tr('Reprendre une photo')),
            ),
          ),
        ] else if (r != null) ...[
          Card(
            color: accent.withValues(alpha: 0.10),
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(tr('Estimation à vérifier')),
              subtitle: Text([
                'Les quantités et les calories sont estimées d\'après la photo. Corrige les grammes si tu les connais : tout se recalcule.',
                if (r.note.isNotEmpty) r.note,
              ].join('\n')),
            ),
          ),
          if (r.dish.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 4), child: Text(r.dish, style: t.titleMedium)),
          for (var i = 0; i < r.items.length; i++) _itemCard(r.items[i], i),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              tr('Total : ~${total.kcal.round()} kcal · P ${total.protein.round()} g · G ${total.carbs.round()} g · L ${total.fat.round()} g'),
              style: t.titleSmall,
            ),
          ),
          const SizedBox(height: 20),
          Text(tr('L\'IA s\'est trompée ?'), style: t.titleSmall),
          const SizedBox(height: 6),
          TextField(
            controller: _hint,
            maxLength: 300,
            decoration: InputDecoration(
              hintText: tr('Ex. : sans huile, jus sans sucre, 200 g de poulet, c\'est du thon'),
              border: OutlineInputBorder(),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: _analyze, icon: const Icon(Icons.refresh), label: Text(tr('Relancer l\'analyse avec cette précision'))),
          ),
        ],
      ]),
    );
  }

  Widget _itemCard(PhotoFood f, int i) {
    final m = f.macros;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(value: f.included, onChanged: (v) => setState(() => f.included = v ?? false)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: _names[i], decoration: const InputDecoration(isDense: true, border: InputBorder.none), style: const TextStyle(fontWeight: FontWeight.w700)),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                SizedBox(
                  width: 96,
                  child: TextField(
                    key: ValueKey('photo-grams-$i'),
                    controller: _grams[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(isDense: true, suffixText: f.unit, border: const OutlineInputBorder()),
                    onChanged: (v) => setState(() => f.grams = double.tryParse(v.replaceAll(',', '.')) ?? 0),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(confidenceLabel(f.confidence)),
                  avatar: Icon(f.confidence == 'haute' ? Icons.check_circle : Icons.help_outline, size: 16),
                ),
              ]),
              const SizedBox(height: 4),
              Text(tr('~${m.kcal.round()} kcal · P ${m.protein.round()} · G ${m.carbs.round()} · L ${m.fat.round()}')),
            ]),
          ),
        ]),
      ),
    );
  }
}
