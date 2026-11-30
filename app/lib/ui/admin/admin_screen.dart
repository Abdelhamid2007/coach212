// Tableau de bord du propriétaire de Coach212 : tous les coachs, leurs chiffres et leurs abonnements.
// Aucune donnée de santé des clients ici : seulement des compteurs par coach.
import 'package:material_ui/material_ui.dart';

import '../../services/api.dart';
import '../coach/brand_cards.dart';
import '../common.dart';
import '../password_recovery.dart';
import 'platform_screen.dart';
import '../marketplace/marketplace.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late Future<Map<String, dynamic>> future;
  String filter = 'tous';
  String query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      future = AppScope.of(context).api.adminOverview();
    }
  }

  bool _loaded = false;

  void refresh() {
    final next = AppScope.of(context).api.adminOverview();
    setState(() {
      future = next;
    });
  }

  static const filters = {'tous': 'Tous', 'actif': 'Actifs', 'essai': 'En essai', 'a_relancer': 'À relancer', 'suspendu': 'Suspendus'};

  bool matches(Map<String, dynamic> c) {
    final a = (c['subscription'] as Map)['access'];
    final ok = switch (filter) {
      'tous' => true,
      'a_relancer' => a == 'essai_termine' || a == 'expire',
      _ => a == filter,
    };
    final q = query.trim().toLowerCase();
    return ok && (q.isEmpty || '${c['name']} ${c['email']} ${(c['brand'] as Map)['name']}'.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Coach212 : tous les coachs'),
        actions: [
          IconButton(
            tooltip: 'Avis signalés',
            icon: const Icon(Icons.rate_review_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminReviewsScreen())),
          ),
          IconButton(
            tooltip: 'Réglages de la plateforme',
            icon: const Icon(Icons.tune),
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlatformScreen()));
              refresh();
            },
          ),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: refresh),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('${snap.error}', textAlign: TextAlign.center),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final t = snap.data!['totals'] as Map<String, dynamic>;
          final coaches = (snap.data!['coaches'] as List).cast<Map<String, dynamic>>();
          final shown = coaches.where(matches).toList();
          final wide = MediaQuery.sizeOf(context).width > 900;
          return RefreshIndicator(
            onRefresh: () async {
              refresh();
              await future;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                // Coachs et clients du Coach IA qui ont oublié leur mot de passe.
                PasswordRequestsCard(key: ValueKey(future)),
                GridView.count(
                  crossAxisCount: wide ? 4 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: wide ? 2.4 : 1.7,
                  children: [
                    _Stat('Coachs', '${t['coaches']}', Icons.groups, navy),
                    _Stat('Abonnés actifs', '${t['actifs']}', Icons.verified, stepsColor),
                    _Stat('En essai', '${t['essais']}', Icons.hourglass_bottom, waterColor),
                    _Stat('À relancer', '${(t['essaisTermines'] as num) + (t['expires'] as num)}', Icons.campaign, accent),
                    _Stat('Suspendus', '${t['suspendus']}', Icons.block, Colors.red),
                    _Stat('Clients', '${t['clients']}', Icons.person, sleepColor),
                    _Stat('Clients actifs (7 j)', '${t['activeClients']}', Icons.directions_run, stepsColor),
                    _Stat('Revenu mensuel estimé', '${t['monthlyRevenue']} ${t['currency']}', Icons.payments, navy),
                  ],
                ),
                if (snap.data!['stripe'] is Map) _StripeAdminCard(stripe: (snap.data!['stripe'] as Map).cast<String, dynamic>(), onChanged: refresh),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Chercher un coach'),
                  onChanged: (v) => setState(() => query = v),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [for (final e in filters.entries) ChoiceChip(label: Text(e.value), selected: filter == e.key, onSelected: (_) => setState(() => filter = e.key))],
                ),
                const SizedBox(height: 8),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Aucun coach dans cette liste.')),
                  ),
                for (final c in shown) _CoachTile(coach: c, onChanged: refresh),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          FittedBox(child: Text(value, style: Theme.of(context).textTheme.titleLarge)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class _CoachTile extends StatelessWidget {
  const _CoachTile({required this.coach, required this.onChanged});
  final Map<String, dynamic> coach;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final brand = CoachBrand.fromJson(coach['brand'])!;
    final sub = CoachSubscription.fromJson(coach['subscription'])!;
    final (label, color) = accessLabel(sub);
    final muted = Theme.of(context).textTheme.bodySmall;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () async {
          final changed = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            builder: (_) => _ManageSheet(coach: coach),
          );
          if (changed == true) onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BrandBadge(brand: brand, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            brand.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (coach['isAdmin'] == true) ...[const SizedBox(width: 6), const Pill('Propriétaire', icon: Icons.shield)],
                      ],
                    ),
                    Text('${coach['name']} · ${coach['email']}', overflow: TextOverflow.ellipsis, style: muted),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Pill(planLabel(sub.plan), icon: Icons.workspace_premium),
                        Pill(label, color: color),
                        if (coach['hiddenFromDirectory'] == true)
                          const Pill('Masqué de l\'annuaire', icon: Icons.visibility_off, color: Colors.grey)
                        else if (coach['listed'] == true)
                          const Pill('Dans l\'annuaire', icon: Icons.travel_explore, color: waterColor),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${coach['clients']} client(s), ${coach['activeClients']} actif(s) cette semaine · '
                      '${coach['pendingInvites']} invitation(s) en attente · ${coach['messagesWeek']} message(s) envoyé(s) en 7 j',
                      style: muted,
                    ),
                    Text('Inscrit le ${frShortDate((coach['createdAt'] ?? '').toString().split(' ').first)}', style: muted),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gestion de l'abonnement d'un coach par le propriétaire.
class _ManageSheet extends StatefulWidget {
  const _ManageSheet({required this.coach});
  final Map<String, dynamic> coach;
  @override
  State<_ManageSheet> createState() => _ManageSheetState();
}

class _ManageSheetState extends State<_ManageSheet> {
  late CoachSubscription sub = CoachSubscription.fromJson(widget.coach['subscription'])!;
  late String plan = sub.plan == 'essai' || sub.plan == 'fondateur' ? 'solo' : sub.plan;
  bool busy = false;
  late final bool hidden = widget.coach['hiddenFromDirectory'] == true;

  static String iso(DateTime d) => d.toIso8601String().substring(0, 10);

  /// Ajoute des jours à partir de la date la plus tardive entre aujourd'hui et l'échéance actuelle.
  static String extend(String? from, int days) {
    final now = DateTime.now();
    final base = DateTime.tryParse(from ?? '');
    final start = base != null && base.isAfter(now) ? base : DateTime(now.year, now.month, now.day);
    return iso(start.add(Duration(days: days)));
  }

  Future<void> apply(Map<String, dynamic> changes, String done) async {
    setState(() => busy = true);
    await guard(context, () async {
      sub = await AppScope.of(context).api.adminUpdateSubscription(widget.coach['id'] as String, changes);
      if (mounted) Navigator.pop(context, true);
    }, success: done);
    if (mounted) setState(() => busy = false);
  }

  Future<void> setHidden(bool v) async {
    setState(() => busy = true);
    await guard(context, () async {
      await AppScope.of(context).api.adminSetCoachHidden(widget.coach['id'] as String, v);
      if (mounted) Navigator.pop(context, true);
    }, success: v ? 'Coach masqué de l\'annuaire' : 'Coach de nouveau visible dans l\'annuaire');
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final (label, color) = accessLabel(sub);
    final name = CoachBrand.fromJson(widget.coach['brand'])!.name;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Abonnement de $name', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Row(
              children: [
                Pill(planLabel(sub.plan), icon: Icons.workspace_premium),
                const SizedBox(width: 6),
                Pill(label, color: color),
              ],
            ),
            const SizedBox(height: 6),
            Text('Aucun paiement n\'est encaissé ici : tu notes ce que le coach a payé (virement, espèces…).', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            const Text('Formule payante', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'solo', label: Text('Solo · 299 MAD')),
                ButtonSegment(value: 'pro', label: Text('Pro · 599 MAD')),
              ],
              selected: {plan},
              onSelectionChanged: (v) => setState(() => plan = v.first),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Activer 1 mois'),
                  onPressed: busy ? null : () => apply({'plan': plan, 'status': 'actif', 'paidUntil': extend(sub.status == 'actif' ? sub.paidUntil : null, 30)}, 'Abonnement activé pour 1 mois'),
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.event_repeat),
                  label: const Text('Activer 1 an'),
                  onPressed: busy ? null : () => apply({'plan': plan, 'status': 'actif', 'paidUntil': extend(sub.status == 'actif' ? sub.paidUntil : null, 365)}, 'Abonnement activé pour 1 an'),
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Masquer de l\'annuaire'),
              subtitle: const Text('Les clients ne le trouvent plus ; ses clients actuels gardent leur suivi.'),
              value: hidden,
              onChanged: busy ? null : setHidden,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.hourglass_bottom),
                  label: const Text('Prolonger l\'essai de 14 j'),
                  onPressed: busy ? null : () => apply({'plan': 'essai', 'status': 'essai', 'trialEndsAt': extend(sub.trialEndsAt, 14)}, 'Essai prolongé de 14 jours'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.all_inclusive),
                  label: const Text('Offert sans limite'),
                  onPressed: busy ? null : () => apply({'plan': 'fondateur', 'status': 'actif', 'paidUntil': null}, 'Accès offert sans limite'),
                ),
                if (sub.status != 'suspendu')
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    icon: const Icon(Icons.block),
                    label: const Text('Suspendre'),
                    onPressed: busy ? null : () => apply({'status': 'suspendu'}, 'Coach suspendu : ses clients gardent l\'accès, plus de nouvelles invitations'),
                  )
                else
                  OutlinedButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Réactiver'),
                    onPressed: busy ? null : () => apply({'status': sub.plan == 'essai' ? 'essai' : 'actif'}, 'Coach réactivé'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Modération des avis : signalés d'abord, puis tous les avis récents.
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});
  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  bool reportedOnly = true;
  Future<List<Map<String, dynamic>>>? future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).api.adminReviews(reported: reportedOnly);
  }

  void reload() {
    if (!mounted) return;
    setState(() {
      future = AppScope.of(context).api.adminReviews(reported: reportedOnly);
    });
  }

  Future<void> setHidden(Map<String, dynamic> r, bool hidden) async {
    await guard(context, () async {
      await AppScope.of(context).api.adminSetReviewHidden(r['id'] as String, hidden);
      reload();
    }, success: hidden ? 'Avis masqué' : 'Avis conservé');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Avis des clients')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Signalés'),
                    selected: reportedOnly,
                    onSelected: (_) => setState(() {
                      reportedOnly = true;
                      reload();
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Tous'),
                    selected: !reportedOnly,
                    onSelected: (_) => setState(() {
                      reportedOnly = false;
                      reload();
                    }),
                  ),
                ],
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Aucun avis à vérifier.')),
                ),
              for (final r in list) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, left: 4),
                  child: Text(
                    'Sur ${r['coachName']}${r['reportReason'] != null && '${r['reportReason']}'.isNotEmpty
                        ? ' · signalé : « ${r['reportReason']} »'
                        : r['reportedAt'] != null
                        ? ' · signalé'
                        : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                ReviewTile(review: r),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    if (r['hidden'] == true) const Pill('Masqué', color: Colors.grey),
                    if (r['hidden'] != true) TextButton.icon(onPressed: () => setHidden(r, true), icon: const Icon(Icons.visibility_off), label: const Text('Masquer')),
                    if (r['hidden'] == true || r['reportedAt'] != null)
                      TextButton.icon(onPressed: () => setHidden(r, false), icon: const Icon(Icons.check), label: Text(r['hidden'] == true ? 'Rétablir' : 'Garder')),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Modifie la commission de Coach212 sur les paiements par carte. Renvoie true si elle a changé.
Future<bool> editPlatformFee(BuildContext context, num fee, num max) async {
  final ctrl = TextEditingController(text: '$fee'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ','));
  final value = await showDialog<num>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Commission Coach212'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pourcentage gardé par Coach212 sur chaque paiement par carte. Le reste est reversé au coach. 0 = aucune commission (max. $max %).'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Commission', suffixText: '%'),
          ),
          const SizedBox(height: 8),
          Text('S\'applique aux prochains paiements. Les frais de Stripe s\'ajoutent et sont pris sur la part de Coach212.', style: Theme.of(ctx).textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            final v = num.tryParse(ctrl.text.trim().replaceAll(',', '.'));
            if (v == null || v < 0 || v > max) {
              toast(ctx, 'Entre 0 et $max %');
              return;
            }
            Navigator.pop(ctx, v);
          },
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
  if (value == null || !context.mounted) return false;
  var ok = false;
  await guard(context, () async {
    await AppScope.of(context).api.adminSetFee(value);
    ok = true;
  }, success: 'Commission enregistrée');
  return ok;
}

/// Paiement par carte (Stripe Connect) : état de la plateforme et commission de Coach212.
class _StripeAdminCard extends StatelessWidget {
  const _StripeAdminCard({required this.stripe, required this.onChanged});
  final Map<String, dynamic> stripe;
  final VoidCallback onChanged;

  Future<void> editFee(BuildContext context) async {
    if (await editPlatformFee(context, stripe['feePercent'] as num? ?? 0, stripe['maxFeePercent'] as num? ?? 30)) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final configured = stripe['configured'] == true;
    final webhook = stripe['webhookConfigured'] == true;
    final fee = '${stripe['feePercent'] ?? 0}'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          ListTile(
            leading: IconBadge(Icons.credit_card, color: configured && webhook ? stepsColor : accent),
            title: const Text('Paiement par carte (Stripe)'),
            subtitle: Text(
              !configured
                  ? 'Pas encore activé : ajoute STRIPE_SECRET_KEY et STRIPE_WEBHOOK_SECRET au Worker (voir le README).'
                  : !webhook
                  ? 'Clé Stripe présente, mais le webhook manque (STRIPE_WEBHOOK_SECRET) : les paiements ne seraient pas confirmés.'
                  : '${stripe['coachesReady'] ?? 0} coach(s) encaissent par carte.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.percent),
            title: Text('Commission Coach212 : $fee %'),
            subtitle: const Text('Gardée sur chaque paiement par carte, le reste est reversé au coach.'),
            trailing: TextButton(onPressed: () => editFee(context), child: const Text('Modifier')),
          ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Réglages de la plateforme'),
            subtitle: const Text('Stripe, CMI, prix des formules, paiements des coachs'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlatformScreen()));
              onChanged();
            },
          ),
        ],
      ),
    );
  }
}
