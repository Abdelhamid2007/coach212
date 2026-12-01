// Marketplace côté coach : profil dans l'annuaire et avis reçus.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';
import '../marketplace/marketplace.dart';

Map<String, String> get _modes => {'en_ligne': tr('En ligne'), 'presentiel': tr('En présentiel')};

/// Carte « Annuaire Coach212 » dans « Ma page » : visible ou non, ce qui manque, note et avis.
class DirectoryCard extends StatefulWidget {
  const DirectoryCard({super.key});
  @override
  State<DirectoryCard> createState() => _DirectoryCardState();
}

class _DirectoryCardState extends State<DirectoryCard> {
  Future<Map<String, dynamic>>? future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).api.coachListing();
  }

  void reload() {
    if (!mounted) return;
    setState(() {
      future = AppScope.of(context).api.coachListing();
    });
  }

  Future<void> edit(Map<String, dynamic> listing) async {
    final saved = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _ListingSheet(listing: listing));
    if (saved == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final l = snap.data!;
        final visible = l['visible'] == true;
        final missing = (l['missing'] as List? ?? const []).cast<String>();
        final count = (l['reviews'] as num? ?? 0).toInt();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconBadge(Icons.travel_explore, color: waterColor),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('Annuaire Coach212'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                Pill(visible ? tr('Visible') : tr('Masqué'), color: visible ? stepsColor : Colors.grey, icon: visible ? Icons.visibility : Icons.visibility_off),
              ]),
              const SizedBox(height: 8),
              Text(
                visible
                    ? tr('Les clients de Coach212 te trouvent dans l\'annuaire et t\'envoient leurs demandes directement dans l\'app.')
                    : tr('Apparais dans l\'annuaire : les nouveaux clients de l\'app pourront te choisir.'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              if (missing.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final m in missing)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(children: [const Icon(Icons.radio_button_unchecked, size: 16, color: accent), const SizedBox(width: 6), Expanded(child: Text(m))]),
                  ),
              ],
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: RatingLabel(rating: l['rating'] as num?, count: count)),
                if (count > 0)
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CoachReviewsScreen())),
                    child: Text(tr('Voir mes avis ($count)')),
                  ),
              ]),
              const SizedBox(height: 4),
              FilledButton.tonalIcon(onPressed: () => edit(l), icon: const Icon(Icons.tune), label: Text(tr('Mon profil annuaire'))),
            ]),
          ),
        );
      },
    );
  }
}

class _ListingSheet extends StatefulWidget {
  const _ListingSheet({required this.listing});
  final Map<String, dynamic> listing;
  @override
  State<_ListingSheet> createState() => _ListingSheetState();
}

class _ListingSheetState extends State<_ListingSheet> {
  late bool listed = widget.listing['listed'] == true;
  late final specialties = {...(widget.listing['specialties'] as List? ?? const []).cast<String>()};
  late final languages = {...(widget.listing['languages'] as List? ?? const []).cast<String>()};
  late final modes = {...(widget.listing['modes'] as List? ?? const []).cast<String>()};
  late final options = widget.listing['options'] as Map? ?? const {};
  bool busy = false;

  Future<void> save() async {
    setState(() => busy = true);
    await guard(context, () async {
      final r = await AppScope.of(context).api.saveCoachListing({
        'listed': listed,
        'specialties': specialties.toList(),
        'languages': languages.toList(),
        'modes': modes.toList(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      if (listed && r['visible'] != true) toast(context, tr('Enregistré. Il te manque encore : ${(r['missing'] as List).join(', ')}'));
    }, success: listed ? null : tr('Tu n\'apparais plus dans l\'annuaire'));
    if (mounted) setState(() => busy = false);
  }

  Widget chips(Iterable<String> all, Set<String> picked, {int? max, Map<String, String> labels = const {}}) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final v in all)
          FilterChip(
            label: Text(labels[v] ?? v),
            selected: picked.contains(v),
            onSelected: (on) => setState(() {
              if (!on) {
                picked.remove(v);
              } else if (max == null || picked.length < max) {
                picked.add(v);
              } else {
                toast(context, tr('$max au maximum'));
              }
            }),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Mon profil annuaire'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(tr('Ta photo, ta ville, ta présentation et tes prix viennent de ta page de vente.'), style: Theme.of(context).textTheme.bodySmall),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: listed,
              onChanged: (v) => setState(() => listed = v),
              title: Text(tr('Apparaître dans l\'annuaire')),
            ),
            Text(tr('Spécialités (5 max.)'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            chips((options['specialties'] as List? ?? const []).cast<String>(), specialties, max: 5),
            const SizedBox(height: 12),
            Text(tr('Suivi'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            chips(_modes.keys, modes, labels: _modes),
            const SizedBox(height: 12),
            Text(tr('Langues'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            chips((options['languages'] as List? ?? const []).cast<String>(), languages),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : save, child: Text(tr('Enregistrer'))),
          ]),
        ),
      ),
    );
  }
}

/// Avis reçus par le coach, avec une réponse publique possible (une fois par avis).
class CoachReviewsScreen extends StatefulWidget {
  const CoachReviewsScreen({super.key});
  @override
  State<CoachReviewsScreen> createState() => _CoachReviewsScreenState();
}

class _CoachReviewsScreenState extends State<CoachReviewsScreen> {
  Future<Map<String, dynamic>>? future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).api.coachReviews();
  }

  void reload() {
    if (!mounted) return;
    setState(() {
      future = AppScope.of(context).api.coachReviews();
    });
  }

  Future<void> reply(Map<String, dynamic> r) async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Répondre à ${r['author']}')),
        content: TextField(controller: text, maxLines: 4, maxLength: 500, decoration: InputDecoration(hintText: tr('Ta réponse est publique et définitive.'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Publier'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.replyReview(r['id'] as String, text.text);
      reload();
    }, success: tr('Réponse publiée'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mes avis'))),
      body: FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          final reviews = (d['reviews'] as List).cast<Map<String, dynamic>>();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            Center(child: RatingLabel(rating: d['rating'] as num?, count: (d['count'] as num? ?? 0).toInt(), big: true)),
            const SizedBox(height: 6),
            Text(
              tr('Seuls tes clients suivis au moins 14 jours peuvent te noter. Tu ne peux pas supprimer un avis, mais tu peux y répondre une fois ou le signaler à Coach212.'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final r in reviews)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ReviewTile(review: r, onReport: r['reported'] == true || r['hidden'] == true ? null : () => reportReview(context, r['id'] as String)),
                Wrap(spacing: 6, children: [
                  if (r['hidden'] == true) Pill(tr('Masqué par Coach212'), color: Colors.grey),
                  if (r['reported'] == true) Pill(tr('Signalé'), color: accent),
                  if (r['reply'] == null) TextButton.icon(onPressed: () => reply(r), icon: const Icon(Icons.reply, size: 18), label: Text(tr('Répondre'))),
                ]),
              ]),
          ]);
        },
      ),
    );
  }
}
