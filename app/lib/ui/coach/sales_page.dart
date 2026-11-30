// Ma page : page de vente publique du coach (lien à partager) et demandes reçues par le questionnaire.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../common.dart';
import 'coach_home.dart' show showActivationCode, whatsappDigits, whatsappUrl;
import 'directory_cards.dart';

class SalesPageTab extends StatefulWidget {
  const SalesPageTab({super.key, this.onLeadsChanged});
  /// Nombre de demandes en attente, pour la pastille de l'onglet.
  final ValueChanged<int>? onLeadsChanged;
  @override
  State<SalesPageTab> createState() => _SalesPageTabState();
}

class _SalesPageTabState extends State<SalesPageTab> {
  late Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = _load();
  }

  Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _load() async {
    final api = AppScope.of(context).api;
    final results = await Future.wait([api.coachPage(), api.leads()]);
    final leads = (results[1] as List).cast<Map<String, dynamic>>();
    widget.onLeadsChanged?.call(leads.where((l) => l['status'] == 'new').length);
    return (results[0] as Map<String, dynamic>, leads);
  }

  void refresh() => setState(() {
        future = _load();
      });

  Future<void> edit(Map<String, dynamic> page) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => SalesPageEditor(page: page)));
    if (saved == true) refresh();
  }

  Future<void> accept(Map<String, dynamic> lead) async {
    await guard(context, () async {
      final r = await AppScope.of(context).api.acceptLead(lead['id'] as String);
      if (!mounted) return;
      // Demande venue de l'annuaire : le client est rattaché directement, pas de code à envoyer.
      if (r['attached'] == true) {
        final sub = r['subscription'] as String?;
        toast(context, tr('${r['name']} est maintenant ton client${sub == null ? '. Pense à choisir sa formule dans « Paiements ».' : ' (formule $sub, à encaisser dans « Paiements »).'}'));
        refresh();
        return;
      }
      await showActivationCode(context, code: r['code'] as String, clientName: r['name'] as String? ?? '', digits: whatsappDigits(r['phone'] as String? ?? ''));
      refresh();
    });
  }

  Future<void> decline(Map<String, dynamic> lead) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Refuser la demande de ${lead['name']} ?')),
        content: Text(lead['source'] == 'annuaire'
            ? tr('Le client est prévenu dans l\'app et peut choisir un autre coach.')
            : tr('La demande passe dans « Traitées ». Rien n\'est envoyé au client : préviens-le sur WhatsApp si tu veux.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Refuser'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.declineLead(lead['id'] as String);
      refresh();
    }, success: tr('Demande refusée'));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('${snap.error}'), TextButton(onPressed: refresh, child: Text(tr('Réessayer')))]));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final (page, leads) = snap.data!;
        final pending = leads.where((l) => l['status'] == 'new').toList();
        final done = leads.where((l) => l['status'] != 'new').toList();
        return RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            _LinkCard(page: page, onEdit: () => edit(page)),
            const SizedBox(height: 8),
            const DirectoryCard(),
            SectionTitle(pending.isEmpty ? tr('Demandes') : tr('Demandes à traiter (${pending.length})')),
            if (pending.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  page['published'] == true
                      ? tr('Aucune nouvelle demande. Partage ton lien sur Instagram, WhatsApp ou TikTok.')
                      : tr('Publie ta page pour recevoir des demandes de coaching.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            for (final l in pending) _LeadCard(lead: l, onAccept: () => accept(l), onDecline: () => decline(l)),
            if (done.isNotEmpty) ...[
              SectionTitle(tr('Traitées (${done.length})')),
              for (final l in done) _LeadCard(lead: l, onAccept: l['status'] == 'accepted' && l['source'] != 'annuaire' ? () => accept(l) : null),
            ],
          ]),
        );
      },
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.page, required this.onEdit});
  final Map<String, dynamic> page;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final saved = page['saved'] == true;
    final published = page['published'] == true;
    final url = page['url'] as String;
    final coach = AppScope.of(context).user!.name.split(' ').first;
    final share = tr('Tu veux être coaché(e) par moi ? Découvre mes formules et envoie ta demande ici 👉 $url');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.storefront, color: electric),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Ma page de vente'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
          Pill(published ? tr('En ligne') : tr('Brouillon'), color: published ? electric : accent, icon: published ? Icons.public : Icons.edit_note),
        ]),
        const SizedBox(height: 8),
        Text(
          saved
              ? tr('Présentation, formules, témoignages et questionnaire d\'inscription. Les demandes arrivent ici.')
              : tr('Crée ta page en 5 minutes, $coach : tes clients découvrent tes formules et t\'envoient une demande de coaching.'),
          style: const TextStyle(color: Colors.white70),
        ),
        if (saved) ...[
          const SizedBox(height: 10),
          SelectableText(url, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: onEdit, icon: Icon(saved ? Icons.edit : Icons.add), label: Text(saved ? tr('Modifier ma page') : tr('Créer ma page'))),
          if (saved)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
              onPressed: () => launchUrl(Uri.parse(published ? url : page['previewUrl'] as String), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.visibility),
              label: Text(tr('Voir')),
            ),
          if (saved && published) ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: url));
                toast(context, tr('Lien copié'));
              },
              icon: const Icon(Icons.link),
              label: Text(tr('Copier le lien')),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
              onPressed: () => launchUrl(whatsappUrl('', share), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.chat),
              label: Text(tr('Partager')),
            ),
          ],
        ]),
      ]),
    );
  }
}

class _LeadCard extends StatelessWidget {
  const _LeadCard({required this.lead, this.onAccept, this.onDecline});
  final Map<String, dynamic> lead;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = lead['status'] as String;
    final created = DateTime.tryParse(lead['createdAt'] as String? ?? '')?.toLocal();
    final phone = lead['phone'] as String? ?? '';
    String? v(String k, [String unit = '']) {
      final x = lead[k];
      if (x == null || (x is String && x.isEmpty)) return null;
      return '$x$unit';
    }

    final facts = [v('age', ' ans'), v('sex'), v('weight', ' kg'), v('height', ' cm')].whereType<String>().join(' · ');
    final rows = <(String, String?)>[
      (tr('Objectif'), v('goal')),
      (tr('Niveau'), v('level')),
      (tr('Lieu'), v('place')),
      (tr('Séances par semaine'), v('sessions')),
      (tr('Formule'), v('offer')),
      (tr('Santé'), v('health')),
      (tr('Message'), v('message')),
      for (final a in (lead['answers'] as List? ?? const []).cast<Map>()) ('${a['question']}', '${a['answer']}'),
      (tr('Email'), v('email')),
      ('WhatsApp', phone),
    ].where((r) => r.$2 != null).toList();
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const RoundedRectangleBorder(),
          tilePadding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: UserAvatar(name: lead['name'] as String, size: 46),
          title: Text(lead['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (facts.isNotEmpty) Text(facts, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (lead['source'] == 'annuaire') Pill(tr('Via l\'annuaire'), icon: Icons.travel_explore, color: sleepColor),
              if (v('goal') != null) Pill(v('goal')!, icon: Icons.flag),
              if (v('offer') != null) Pill(v('offer')!, icon: Icons.sell, color: waterColor),
              if (status == 'accepted') Pill(tr('Acceptée'), icon: Icons.check_circle, color: stepsColor),
              if (status == 'declined') Pill(tr('Refusée'), icon: Icons.block, color: Colors.grey),
              if (created != null && status == 'new') Pill(frDate(created, weekday: false), icon: Icons.schedule, color: accent),
            ]),
          ]),
          children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${r.$1} : ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: r.$2),
                ])),
              ),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (onAccept != null)
                FilledButton.icon(
                  onPressed: onAccept,
                  icon: Icon(status == 'new' ? Icons.check : Icons.key),
                  label: Text(status != 'new' ? tr('Revoir le code') : lead['source'] == 'annuaire' ? tr('Accepter') : tr('Accepter et envoyer le code')),
                ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(whatsappUrl(whatsappDigits(phone), tr('Salut ${(lead['name'] as String).split(' ').first} 👋 J\'ai bien reçu ta demande de coaching.')),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.chat),
                label: const Text('WhatsApp'),
              ),
              if (onDecline != null) TextButton.icon(onPressed: onDecline, icon: const Icon(Icons.close), label: Text(tr('Refuser'))),
            ]),
          ],
        ),
      ),
    );
  }
}

// ---------- Édition de la page ----------
class SalesPageEditor extends StatefulWidget {
  const SalesPageEditor({super.key, required this.page});
  final Map<String, dynamic> page;
  @override
  State<SalesPageEditor> createState() => _SalesPageEditorState();
}

class _Offer {
  _Offer([Map? o])
      : name = TextEditingController(text: o?['name'] as String? ?? ''),
        price = TextEditingController(text: o?['price'] == null ? '' : '${o!['price']}'),
        period = TextEditingController(text: o?['period'] as String? ?? 'mois'),
        description = TextEditingController(text: o?['description'] as String? ?? ''),
        features = TextEditingController(text: ((o?['features'] as List?) ?? const []).join('\n')),
        highlight = o?['highlight'] == true;
  final TextEditingController name, price, period, description, features;
  bool highlight;
  Map<String, dynamic> toJson() => {
        'name': name.text.trim(),
        'price': int.tryParse(price.text.replaceAll(RegExp(r'[^\d]'), '')),
        'period': period.text.trim(),
        'description': description.text.trim(),
        'features': features.text.split('\n').map((f) => f.trim()).where((f) => f.isNotEmpty).toList(),
        'highlight': highlight,
      };
}

class _Testimonial {
  _Testimonial([Map? t])
      : name = TextEditingController(text: t?['name'] as String? ?? ''),
        result = TextEditingController(text: t?['result'] as String? ?? ''),
        text = TextEditingController(text: t?['text'] as String? ?? '');
  final TextEditingController name, result, text;
  Map<String, dynamic> toJson() => {'name': name.text.trim(), 'result': result.text.trim(), 'text': text.text.trim()};
}

class _SalesPageEditorState extends State<SalesPageEditor> {
  late final Map<String, dynamic> data = Map<String, dynamic>.from(widget.page['data'] as Map? ?? {});
  late final slug = TextEditingController(text: widget.page['slug'] as String? ?? '');
  late final headline = TextEditingController(text: data['headline'] as String? ?? '');
  late final subtitle = TextEditingController(text: data['subtitle'] as String? ?? '');
  late final bio = TextEditingController(text: data['bio'] as String? ?? '');
  late final city = TextEditingController(text: data['city'] as String? ?? '');
  late final instagram = TextEditingController(text: data['instagram'] as String? ?? '');
  late final offers = [for (final o in (data['offers'] as List? ?? const [])) _Offer(o as Map)];
  late final testimonials = [for (final t in (data['testimonials'] as List? ?? const [])) _Testimonial(t as Map)];
  late final questions = [for (final q in (data['questions'] as List? ?? const [])) TextEditingController(text: '$q')];
  late bool published = widget.page['saved'] != true || widget.page['published'] == true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    slug.addListener(() => setState(() {}));
    // Première fois : un exemple de formule pour démarrer.
    if (widget.page['saved'] != true && offers.isEmpty) {
      offers.add(_Offer({'name': tr('Coaching complet'), 'price': 600, 'period': 'mois', 'features': ['Programme d\'entraînement sur mesure', tr('Plan de repas marocain'), tr('Suivi et bilans chaque semaine'), 'Messagerie avec le coach']}));
    }
  }

  Future<void> save() async {
    final s = slug.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$').hasMatch(s)) {
      toast(context, tr('Adresse : 3 à 40 lettres minuscules, chiffres ou tirets (ex. coach-yassine).'));
      return;
    }
    setState(() => busy = true);
    var ok = false;
    await guard(context, () async {
      await AppScope.of(context).api.saveCoachPage(slug: s, published: published, data: {
        'headline': headline.text.trim(),
        'subtitle': subtitle.text.trim(),
        'bio': bio.text.trim(),
        'city': city.text.trim(),
        'instagram': instagram.text.trim(),
        'offers': [for (final o in offers) if (o.name.text.trim().isNotEmpty) o.toJson()],
        'testimonials': [for (final t in testimonials) if (t.text.text.trim().isNotEmpty) t.toJson()],
        'questions': [for (final q in questions) if (q.text.trim().isNotEmpty) q.text.trim()],
      });
      ok = true;
    }, success: published ? tr('Page publiée') : tr('Brouillon enregistré'));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget field(TextEditingController c, String label, {int lines = 1, String? hint, String? helper, TextInputType? type, Widget? prefix}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          keyboardType: type ?? (lines > 1 ? TextInputType.multiline : null),
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, prefixIcon: prefix),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final base = (widget.page['url'] as String? ?? '').replaceFirst(RegExp(r'[^/]+$'), '');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Ma page de vente'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: published,
              onChanged: (v) => setState(() => published = v),
              title: Text(tr('Page en ligne'), style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(published ? tr('Tout le monde peut la voir avec le lien et t\'envoyer une demande.') : tr('Brouillon : visible seulement par toi (bouton « Voir »).')),
            ),
            const SizedBox(height: 8),
            field(slug, tr('Adresse de ta page'), helper: '$base${slug.text.isEmpty ? 'ton-nom' : slug.text}', prefix: const Icon(Icons.link)),
            SectionTitle(tr('Présentation')),
            field(headline, tr('Titre accrocheur'), hint: tr('Ex. Perds 8 kg en 12 semaines sans te priver')),
            field(subtitle, tr('Sous-titre'), hint: tr('Ex. Coaching en ligne, sport et nutrition marocaine')),
            field(bio, tr('Qui es-tu ?'), lines: 4, hint: tr('Ton parcours, tes diplômes, ta méthode, tes résultats')),
            Row(children: [
              Expanded(child: field(city, tr('Ville'), prefix: const Icon(Icons.place_outlined))),
              const SizedBox(width: 10),
              Expanded(child: field(instagram, tr('Instagram'), hint: 'ton.compte', prefix: const Icon(Icons.alternate_email))),
            ]),
            SectionTitle(tr('Formules (${offers.length}/4)')),
            for (final (i, o) in offers.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: Column(children: [
                    Row(children: [
                      Expanded(child: field(o.name, tr('Nom de la formule'))),
                      IconButton(tooltip: tr('Supprimer'), onPressed: () => setState(() => offers.removeAt(i)), icon: const Icon(Icons.delete_outline)),
                    ]),
                    Row(children: [
                      Expanded(child: field(o.price, tr('Prix (DH)'), type: TextInputType.number)),
                      const SizedBox(width: 10),
                      Expanded(child: field(o.period, tr('Par'), hint: tr('mois, 3 mois, séance…'))),
                    ]),
                    field(o.description, tr('Description courte'), lines: 2),
                    field(o.features, tr('Ce qui est inclus (une ligne par point)'), lines: 3),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: o.highlight,
                      onChanged: (v) => setState(() => o.highlight = v),
                      title: Text(tr('Mettre en avant (« Le plus choisi »)')),
                    ),
                  ]),
                ),
              ),
            if (offers.length < 4)
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => offers.add(_Offer())), icon: const Icon(Icons.add), label: Text(tr('Ajouter une formule')))),
            SectionTitle(tr('Témoignages (${testimonials.length}/8)')),
            for (final (i, t) in testimonials.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                  child: Column(children: [
                    Row(children: [
                      Expanded(child: field(t.name, tr('Prénom du client'))),
                      const SizedBox(width: 10),
                      Expanded(child: field(t.result, tr('Résultat'), hint: tr('Ex. -8 kg en 3 mois'))),
                      IconButton(tooltip: tr('Supprimer'), onPressed: () => setState(() => testimonials.removeAt(i)), icon: const Icon(Icons.delete_outline)),
                    ]),
                    field(t.text, tr('Ce qu\'il dit'), lines: 2),
                  ]),
                ),
              ),
            if (testimonials.length < 8)
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => testimonials.add(_Testimonial())), icon: const Icon(Icons.add), label: Text(tr('Ajouter un témoignage')))),
            SectionTitle(tr('Questionnaire d\'entrée')),
            Text(
              tr('Déjà inclus : nom, WhatsApp, email, âge, sexe, poids, taille, objectif, niveau, lieu d\'entraînement, séances par semaine, santé, formule choisie et message. Tu peux ajouter jusqu\'à 5 questions.'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            for (final (i, q) in questions.indexed)
              Row(children: [
                Expanded(child: field(q, tr('Question ${i + 1}'), hint: tr('Ex. Quel est ton plus grand frein aujourd\'hui ?'))),
                IconButton(tooltip: tr('Supprimer'), onPressed: () => setState(() => questions.removeAt(i)), icon: const Icon(Icons.delete_outline)),
              ]),
            if (questions.length < 5)
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => questions.add(TextEditingController())), icon: const Icon(Icons.add), label: Text(tr('Ajouter une question')))),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: busy ? null : save,
              icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
              label: Text(published ? tr('Enregistrer et publier') : tr('Enregistrer le brouillon')),
            ),
          ]),
        ),
      ),
    );
  }
}
