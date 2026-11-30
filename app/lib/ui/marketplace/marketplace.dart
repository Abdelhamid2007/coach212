// Marketplace côté client : choisir le Coach IA ou un coach humain, fiche coach, demande et avis.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models.dart';
import '../activation_screen.dart';
import '../common.dart';
import '../settings_screen.dart';

Map<String, String> get _modeLabels => {'en_ligne': tr('En ligne'), 'presentiel': tr('En présentiel')};

/// Écran d'accueil d'un nouveau client : Coach IA ou coach humain.
class ChooseCoachScreen extends StatelessWidget {
  const ChooseCoachScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Bienvenue ${u.name.split(' ').first}')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Tooltip(message: tr('Mon compte'), child: UserAvatar(name: u.name, url: u.avatarUrl, size: 36)),
            ),
          ),
        ],
      ),
      body: CoachDirectory(
        header: [
          Text(tr('Choisis ton coach'), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            tr('Laisse le Coach IA te suivre gratuitement, ou choisis un coach parmi les coachs inscrits, notés par leurs clients.'),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          const AiCoachCard(),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.key_outlined),
              label: Text(tr('J\'ai un code de mon coach')),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ActivationScreen())),
            ),
          ),
          SectionTitle(tr('Ou un coach humain')),
        ],
      ),
    );
  }
}

/// Grande carte « Coach IA » : choix en un geste.
class AiCoachCard extends StatefulWidget {
  const AiCoachCard({super.key, this.leaving = false});
  /// Le client a un coach humain et le quitterait pour le Coach IA.
  final bool leaving;
  @override
  State<AiCoachCard> createState() => _AiCoachCardState();
}

class _AiCoachCardState extends State<AiCoachCard> {
  bool busy = false;

  Future<void> choose() async {
    final s = AppScope.of(context);
    if (widget.leaving) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Quitter ${s.user?.brand?.name ?? s.user?.coachName ?? 'ton coach'} ?')),
          content: Text(
              tr('Le Coach IA prend le relais tout de suite. Tes données (journal, progrès, photos) restent à toi ; ton coach actuel ne les verra plus. Tu pourras le noter pendant 90 jours.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Passer au Coach IA'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      await s.chooseAiCoach();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    }, success: tr('Le Coach IA te suit. Bienvenue !'));
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.auto_awesome, color: electric, size: 30),
          SizedBox(width: 10),
          Expanded(child: Text(tr('Coach IA'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800))),
          Pill(tr('Gratuit'), color: electric),
        ]),
        const SizedBox(height: 8),
        Text(
          tr('Plan repas marocain et séances adaptés à ton profil, ajustés automatiquement chaque semaine selon tes progrès.'),
          style: TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: busy ? null : choose,
          icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.bolt),
          label: Text(widget.leaving ? tr('Passer au Coach IA') : tr('Commencer avec le Coach IA')),
        ),
      ]),
    );
  }
}

/// Annuaire : recherche, filtres et liste des coachs.
class CoachDirectory extends StatefulWidget {
  const CoachDirectory({super.key, this.header = const []});
  final List<Widget> header;
  @override
  State<CoachDirectory> createState() => _CoachDirectoryState();
}

class _CoachDirectoryState extends State<CoachDirectory> {
  Future<Map<String, dynamic>>? future;
  String query = '';
  String? specialty;
  String? mode;
  String sort = 'score';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= _load();
  }

  Future<Map<String, dynamic>> _load() =>
      AppScope.of(context).api.marketplace(q: query.trim(), specialty: specialty, mode: mode, sort: sort);

  void reload() {
    if (!mounted) return;
    setState(() {
      future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        final data = snap.data;
        final coaches = (data?['coaches'] as List? ?? const []).cast<Map<String, dynamic>>();
        final specialties = (data?['specialties'] as List? ?? const []).cast<String>();
        return RefreshIndicator(
          onRefresh: () async {
            reload();
            await future;
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            ...widget.header,
            TextField(
              decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Nom, ville, spécialité…')),
              textInputAction: TextInputAction.search,
              onChanged: (v) => query = v,
              onSubmitted: (_) => reload(),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final m in _modeLabels.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(m.value),
                      selected: mode == m.key,
                      onSelected: (v) {
                        mode = v ? m.key : null;
                        reload();
                      },
                    ),
                  ),
                for (final sp in specialties)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(sp),
                      selected: specialty == sp,
                      onSelected: (v) {
                        specialty = v ? sp : null;
                        reload();
                      },
                    ),
                  ),
              ]),
            ),
            Row(children: [
              Expanded(
                child: Text(
                  snap.hasData ? '${coaches.length} coach${coaches.length > 1 ? 's' : ''}' : '',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
              DropdownButton<String>(
                value: sort,
                underline: const SizedBox(),
                items: [
                  DropdownMenuItem(value: 'score', child: Text(tr('Mieux notés'))),
                  DropdownMenuItem(value: 'price', child: Text(tr('Prix croissant'))),
                ],
                onChanged: (v) {
                  sort = v ?? 'score';
                  reload();
                },
              ),
            ]),
            if (snap.hasError)
              Padding(padding: const EdgeInsets.all(24), child: Text('${snap.error}', textAlign: TextAlign.center))
            else if (!snap.hasData)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (coaches.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tr('Aucun coach ne correspond pour le moment. Essaie d\'autres filtres, ou commence avec le Coach IA.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              )
            else
              for (final c in coaches) CoachCard(coach: c, onClosed: reload),
          ]),
        );
      },
    );
  }
}

/// Note en étoiles : « ★ 4,7 (23 avis) » ou « Nouveau ».
class RatingLabel extends StatelessWidget {
  const RatingLabel({super.key, required this.rating, required this.count, this.big = false});
  final num? rating;
  final int count;
  final bool big;
  @override
  Widget build(BuildContext context) {
    if (count < 3 || rating == null) {
      return Pill(count == 0 ? tr('Nouveau') : tr('Nouveau · $count avis'), icon: Icons.fiber_new, color: waterColor);
    }
    final size = big ? 18.0 : 14.0;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.star_rounded, color: const Color(0xFFFFB400), size: size + 4),
      const SizedBox(width: 2),
      Text(rating!.toStringAsFixed(1).replaceAll('.', ','), style: TextStyle(fontWeight: FontWeight.w800, fontSize: size)),
      Flexible(child: Text(tr(' ($count avis)'), overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: size - 1))),
    ]);
  }
}

class CoachCard extends StatelessWidget {
  const CoachCard({super.key, required this.coach, this.onClosed});
  final Map<String, dynamic> coach;
  final VoidCallback? onClosed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final listing = coach['listing'] as Map? ?? const {};
    final specialties = (listing['specialties'] as List? ?? const []).cast<String>();
    final modes = (listing['modes'] as List? ?? const []).cast<String>();
    final price = coach['priceFrom'];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoachProfileScreen(coachId: coach['id'] as String)));
          onClosed?.call();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            UserAvatar(name: coach['name'] as String? ?? tr('Coach'), url: coach['avatarUrl'] as String?, size: 60),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(coach['name'] as String? ?? tr('Coach'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                RatingLabel(rating: coach['rating'] as num?, count: (coach['reviews'] as num? ?? 0).toInt()),
                if ((coach['headline'] as String? ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(coach['headline'] as String, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: cs.onSurfaceVariant)),
                ],
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if ((coach['city'] as String? ?? '').isNotEmpty) Pill(coach['city'] as String, icon: Icons.place, color: navy.withValues(alpha: 0.9)),
                  for (final m in modes) Pill(_modeLabels[m] ?? m, icon: m == 'en_ligne' ? Icons.wifi : Icons.fitness_center, color: sleepColor),
                  for (final sp in specialties.take(3)) Pill(sp, color: stepsColor),
                  if (coach['onlinePayment'] == true) Pill(tr('Paiement par carte'), icon: Icons.credit_card, color: waterColor),
                ]),
              ]),
            ),
            if (price != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(tr('dès'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                  Text('$price DH', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Fiche d'un coach : présentation, formules, avis vérifiés, demande et avis du client.
class CoachProfileScreen extends StatefulWidget {
  const CoachProfileScreen({super.key, required this.coachId});
  final String coachId;
  @override
  State<CoachProfileScreen> createState() => _CoachProfileScreenState();
}

class _CoachProfileScreenState extends State<CoachProfileScreen> {
  Future<Map<String, dynamic>>? future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).api.coachProfile(widget.coachId);
  }

  void reload() {
    if (!mounted) return;
    setState(() {
      future = AppScope.of(context).api.coachProfile(widget.coachId);
    });
  }

  Future<void> request(Map<String, dynamic> coach) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RequestSheet(coach: coach),
    );
    if (sent == true && mounted) {
      await AppScope.of(context).refreshCoach();
      reload();
    }
  }

  Future<void> cancel() async {
    await guard(context, () async {
      final s = AppScope.of(context);
      await s.api.cancelCoachRequest();
      await s.refreshCoach();
      reload();
    }, success: tr('Demande annulée'));
  }

  Future<void> review(Map<String, dynamic> coach) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReviewSheet(coachId: coach['id'] as String, coachName: coach['name'] as String, current: coach['myReview'] as Map<String, dynamic>?),
    );
    if (saved == true && mounted) {
      await AppScope.of(context).refreshCoach();
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Profil du coach'))),
      body: FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${snap.error}', textAlign: TextAlign.center)));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final c = snap.data!;
          final cs = Theme.of(context).colorScheme;
          final page = c['page'] as Map<String, dynamic>? ?? const {};
          final listing = c['listing'] as Map? ?? const {};
          final offers = (page['offers'] as List? ?? const []).cast<Map>();
          final testimonials = (page['testimonials'] as List? ?? const []).cast<Map>();
          final reviews = (c['reviewList'] as List? ?? const []).cast<Map<String, dynamic>>();
          final req = c['request'] as Map?;
          final myReview = c['myReview'] as Map<String, dynamic>?;
          final canReview = c['canReview'] as Map?;
          final isMine = s.user?.coachId == c['id'];
          final pending = req?['status'] == 'new';
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
            Center(child: UserAvatar(name: c['name'] as String, url: c['avatarUrl'] as String?, size: 96, ring: true)),
            const SizedBox(height: 10),
            Text(c['name'] as String, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            if (c['coachName'] != c['name'])
              Text('${c['coachName']}', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 6),
            Center(child: RatingLabel(rating: c['rating'] as num?, count: (c['reviews'] as num? ?? 0).toInt(), big: true)),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
              if ((c['city'] as String? ?? '').isNotEmpty) Pill(c['city'] as String, icon: Icons.place, color: navy),
              for (final m in (listing['modes'] as List? ?? const []).cast<String>()) Pill(_modeLabels[m] ?? m, color: sleepColor),
              for (final l in (listing['languages'] as List? ?? const []).cast<String>()) Pill(l, icon: Icons.translate, color: waterColor),
              for (final sp in (listing['specialties'] as List? ?? const []).cast<String>()) Pill(sp, color: stepsColor),
              if (c['onlinePayment'] == true) Pill(tr('Paiement par carte dans l\'app'), icon: Icons.credit_card, color: waterColor),
            ]),
            const SizedBox(height: 14),
            // Action principale.
            if (isMine)
              Card(
                child: ListTile(
                  leading: const IconBadge(Icons.verified, color: stepsColor),
                  title: Text(tr('C\'est ton coach')),
                  subtitle: Text(myReview == null ? tr('Tu peux le noter quand tu veux, après 14 jours de suivi.') : tr('Merci pour ton avis !')),
                ),
              )
            else if (pending)
              Card(
                child: ListTile(
                  leading: const IconBadge(Icons.hourglass_top, color: accent),
                  title: Text(tr('Demande envoyée')),
                  subtitle: Text(tr('${c['name']} va l\'examiner. En attendant, le Coach IA te suit.')),
                  trailing: TextButton(onPressed: cancel, child: Text(tr('Annuler'))),
                ),
              )
            else if (c['listed'] == true)
              FilledButton.icon(
                onPressed: () => request(c),
                icon: const Icon(Icons.handshake_outlined),
                label: Text(req?['status'] == 'declined' ? tr('Renvoyer une demande') : tr('Choisir ce coach')),
              ),
            if (canReview?['ok'] == true) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => review(c),
                icon: const Icon(Icons.star_outline),
                label: Text(myReview == null ? tr('Noter ce coach') : tr('Modifier mon avis')),
              ),
            ],
            if ((page['headline'] as String? ?? '').isNotEmpty) ...[
              SectionTitle(tr('Présentation')),
              Text(page['headline'] as String, style: Theme.of(context).textTheme.titleMedium),
              if ((page['subtitle'] as String? ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(page['subtitle'] as String)),
            ],
            if ((page['bio'] as String? ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(page['bio'] as String)),
            if (offers.isNotEmpty) ...[
              SectionTitle(tr('Formules')),
              for (final o in offers)
                Card(
                  shape: o['highlight'] == true
                      ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: stepsColor, width: 2))
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('${o['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                        if (o['price'] != null) Text('${o['price']} DH${(o['period'] as String? ?? '').isEmpty ? '' : ' / ${o['period']}'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                      if ((o['description'] as String? ?? '').isNotEmpty) Text('${o['description']}', style: TextStyle(color: cs.onSurfaceVariant)),
                      for (final f in (o['features'] as List? ?? const []))
                        Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [const Icon(Icons.check, size: 16, color: stepsColor), const SizedBox(width: 6), Expanded(child: Text('$f'))])),
                    ]),
                  ),
                ),
            ],
            SectionTitle(tr('Avis vérifiés (${reviews.length})')),
            if (reviews.isEmpty)
              Text(tr('Pas encore d\'avis. Seuls les clients suivis au moins 14 jours par ce coach peuvent le noter.'), style: TextStyle(color: cs.onSurfaceVariant))
            else
              for (final r in reviews) ReviewTile(review: r, onReport: isMine || s.user?.isCoach == true ? null : () => reportReview(context, r['id'] as String)),
            if (testimonials.isNotEmpty) ...[
              SectionTitle(tr('Témoignages du coach')),
              Text(tr('Choisis et publiés par le coach sur sa page.'), style: Theme.of(context).textTheme.bodySmall),
              for (final t in testimonials)
                Card(
                  child: ListTile(
                    title: Text('« ${t['text']} »'),
                    subtitle: Text([t['name'], t['result']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
                  ),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

Future<void> reportReview(BuildContext context, String id) async {
  final reason = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Signaler cet avis ?')),
      content: TextField(controller: reason, maxLength: 300, decoration: InputDecoration(hintText: tr('Pourquoi ? (faux avis, insulte…)'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Signaler'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await guard(context, () => AppScope.of(context).api.reportReview(id, reason.text), success: tr('Merci, Coach212 va vérifier cet avis.'));
}

class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 16});
  final int value;
  final double size;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++) Icon(i <= value ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: const Color(0xFFFFB400)),
      ]);
}

class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review, this.onReport, this.trailing});
  final Map<String, dynamic> review;
  final VoidCallback? onReport;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final date = DateTime.tryParse('${review['updatedAt'] ?? review['createdAt'] ?? ''}'.replaceFirst(' ', 'T'));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Stars((review['rating'] as num).toInt()),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                [review['author'], review['followed'], if (date != null) frDate(date, weekday: false)].whereType<Object>().join(' · '),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
              ),
            ),
            if (onReport != null) IconButton(tooltip: tr('Signaler'), visualDensity: VisualDensity.compact, icon: const Icon(Icons.flag_outlined, size: 18), onPressed: onReport),
            ?trailing,
          ]),
          if ((review['comment'] as String? ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Text(review['comment'] as String)),
          if (review['reply'] != null)
            Container(
              margin: const EdgeInsets.only(top: 8, right: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: tr('Réponse du coach : '), style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: '${review['reply']}'),
              ])),
            ),
        ]),
      ),
    );
  }
}

/// Questionnaire d'entrée, envoyé depuis l'app (la demande arrive dans « Ma page » du coach).
class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.coach});
  final Map<String, dynamic> coach;
  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  final phone = TextEditingController();
  final message = TextEditingController();
  final health = TextEditingController();
  late final questions = ((widget.coach['page'] as Map?)?['questions'] as List? ?? const []).cast<String>();
  late final answers = [for (final _ in questions) TextEditingController()];
  late final offers = ((widget.coach['page'] as Map?)?['offers'] as List? ?? const []).cast<Map>().map((o) => '${o['name']}').toList();
  String? offer;
  String? goal;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    offer = offers.isEmpty ? null : offers.first;
  }

  Future<void> send() async {
    setState(() => busy = true);
    await guard(context, () async {
      await AppScope.of(context).api.requestCoach(widget.coach['id'] as String, {
        'phone': phone.text,
        'offer': ?offer,
        'goal': ?goal,
        'health': health.text,
        'message': message.text,
        'answers': [for (final a in answers) a.text],
      });
      if (mounted) Navigator.pop(context, true);
    }, success: tr('Demande envoyée ! Le Coach IA te suit en attendant la réponse.'));
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Demande à ${widget.coach['name']}'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              tr('Le coach reçoit ta demande dans l\'app. S\'il accepte, il devient ton coach tout de suite et ta formule est à régler dans « Mon abonnement »'
              '${widget.coach['onlinePayment'] == true ? ', par carte ou par les moyens indiqués par le coach' : ''}.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Ton numéro WhatsApp'), hintText: '06 12 34 56 78')),
            const SizedBox(height: 10),
            if (offers.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: offer,
                decoration: InputDecoration(labelText: tr('Formule')),
                items: [for (final o in offers) DropdownMenuItem(value: o, child: Text(o))],
                onChanged: (v) => setState(() => offer = v),
              ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: goal,
              decoration: InputDecoration(labelText: tr('Objectif')),
              items: [for (final g in Goal.values) DropdownMenuItem(value: g.label, child: Text(g.label, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => goal = v),
            ),
            const SizedBox(height: 10),
            TextField(controller: health, decoration: InputDecoration(labelText: tr('Santé (blessures, maladies…) facultatif'))),
            for (var i = 0; i < questions.length; i++) ...[
              const SizedBox(height: 10),
              TextField(controller: answers[i], decoration: InputDecoration(labelText: questions[i])),
            ],
            const SizedBox(height: 10),
            TextField(controller: message, maxLines: 3, decoration: InputDecoration(labelText: tr('Un mot pour le coach (facultatif)'))),
            const SizedBox(height: 16),
            FilledButton(onPressed: busy ? null : send, child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr('Envoyer ma demande'))),
          ]),
        ),
      ),
    );
  }
}

/// Note de 1 à 5 étoiles et commentaire facultatif.
class ReviewSheet extends StatefulWidget {
  const ReviewSheet({super.key, required this.coachId, required this.coachName, this.current});
  final String coachId;
  final String coachName;
  final Map<String, dynamic>? current;
  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  late int rating = (widget.current?['rating'] as num?)?.toInt() ?? 0;
  late final comment = TextEditingController(text: widget.current?['comment'] as String? ?? '');
  bool busy = false;

  Future<void> save() async {
    if (rating == 0) {
      toast(context, tr('Choisis une note de 1 à 5 étoiles.'));
      return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      await AppScope.of(context).api.saveReview(widget.coachId, rating, comment.text);
      if (mounted) Navigator.pop(context, true);
    }, success: tr('Merci pour ton avis !'));
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Noter ${widget.coachName}'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(tr('Ton avis est publié avec ton prénom et l\'initiale de ton nom. Tu peux le modifier à tout moment.'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: tr('$i étoile${i > 1 ? 's' : ''}'),
                iconSize: 40,
                onPressed: () => setState(() => rating = i),
                icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFFFB400)),
              ),
          ]),
          TextField(controller: comment, maxLines: 4, maxLength: 500, decoration: InputDecoration(hintText: tr('Ce que tu as aimé, tes résultats… (facultatif)'))),
          const SizedBox(height: 8),
          FilledButton(onPressed: busy ? null : save, child: Text(tr('Publier mon avis'))),
        ]),
      ),
    );
  }
}

/// Annuaire ouvert depuis l'espace client (changer de coach, trouver un coach humain).
class FindCoachScreen extends StatelessWidget {
  const FindCoachScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user!;
    return Scaffold(
      appBar: AppBar(title: Text(u.coachId == null ? tr('Trouver un coach') : tr('Changer de coach'))),
      body: CoachDirectory(header: [
        if (u.coachId != null) ...[
          const AiCoachCard(leaving: true),
          const SizedBox(height: 8),
        ],
        Text(
          tr('Choisis un coach et envoie ta demande. ${u.coachId == null ? 'Le Coach IA continue de te suivre' : 'Ton coach actuel continue de te suivre'} jusqu\'à ce que le nouveau accepte.'),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
      ]),
    );
  }
}

/// Carte en haut de l'espace client : suivi par le Coach IA, demande en cours, ou invitation à noter.
class CoachStatusCard extends StatefulWidget {
  const CoachStatusCard({super.key});
  @override
  State<CoachStatusCard> createState() => _CoachStatusCardState();
}

class _CoachStatusCardState extends State<CoachStatusCard> {
  static const _kDismissed = 'coach212_review_prompt_dismissed';
  bool promptDismissed = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => promptDismissed = p.getBool(_kDismissed) ?? false);
    });
  }

  Future<void> dismiss() async {
    setState(() => promptDismissed = true);
    await (await SharedPreferences.getInstance()).setBool(_kDismissed, true);
  }

  void open(Widget screen) async {
    final s = AppScope.of(context);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await s.refreshCoach();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user;
    if (u == null) return const SizedBox.shrink();
    final req = u.coachRequest;
    Widget card(IconData icon, Color color, String title, String text, List<Widget> actions) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconBadge(icon, color: color, size: 34),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(text, style: Theme.of(context).textTheme.bodySmall),
                  ])),
                ]),
                Wrap(alignment: WrapAlignment.end, children: actions),
              ]),
            ),
          ),
        );
    if (req != null && req.pending) {
      return card(Icons.hourglass_top, accent, tr('Demande envoyée à ${req.coachName}'), tr('En attendant sa réponse, le Coach IA te suit.'), [
        TextButton(onPressed: () => open(CoachProfileScreen(coachId: req.coachId)), child: Text(tr('Voir'))),
      ]);
    }
    if (req != null && req.status == 'declined' && u.coachId == null) {
      return card(Icons.info_outline, Colors.grey, tr('${req.coachName} n\'a pas pu accepter'), tr('Choisis un autre coach, ou continue avec le Coach IA.'), [
        TextButton(onPressed: () => open(const FindCoachScreen()), child: Text(tr('Voir les coachs'))),
      ]);
    }
    if (u.followedByAi) {
      return card(Icons.auto_awesome, stepsColor, tr('Suivi par le Coach IA'), tr('Envie d\'un coach humain ? Compare les coachs et leurs avis.'), [
        TextButton(onPressed: () => open(const FindCoachScreen()), child: Text(tr('Trouver un coach'))),
      ]);
    }
    if (u.reviewPrompt && !promptDismissed && u.coachId != null) {
      return card(Icons.star_outline, const Color(0xFFFFB400), tr('Comment se passe ton suivi ?'), tr('Ton avis aide d\'autres clients à choisir leur coach.'), [
        TextButton(onPressed: dismiss, child: Text(tr('Plus tard'))),
        TextButton(onPressed: () => open(CoachProfileScreen(coachId: u.coachId!)), child: Text(tr('Noter mon coach'))),
      ]);
    }
    return const SizedBox.shrink();
  }
}

/// « Mon coach » dans Mon compte : voir son coach, le noter, en changer, ou passer au Coach IA.
class MyCoachCard extends StatelessWidget {
  const MyCoachCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    Future<void> open(Widget screen) async {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
      await s.refreshCoach();
    }

    return Card(
      child: Column(children: [
        if (u.coachId != null)
          ListTile(
            leading: UserAvatar(name: u.coachName ?? tr('Coach'), url: u.coachAvatarUrl, size: 40),
            title: Text(u.brand?.name ?? u.coachName ?? tr('Mon coach')),
            subtitle: Text(tr('Voir son profil, ses avis, le noter')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(CoachProfileScreen(coachId: u.coachId!)),
          )
        else
          ListTile(
            leading: IconBadge(Icons.auto_awesome, color: stepsColor),
            title: Text(tr('Coach IA')),
            subtitle: Text(tr('Ton plan est ajusté automatiquement chaque semaine.')),
          ),
        ListTile(
          leading: const Icon(Icons.swap_horiz),
          title: Text(u.coachId == null ? tr('Trouver un coach humain') : tr('Changer de coach')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open(const FindCoachScreen()),
        ),
      ]),
    );
  }
}
