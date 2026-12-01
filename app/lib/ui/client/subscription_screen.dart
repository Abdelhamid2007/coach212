// Espace client : mon abonnement, bandeau d'échéance et écran d'accès suspendu.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/billing_api.dart';
import '../common.dart';
import '../messages_screen.dart';

Color subStateColor(String state) => switch (state) {
  'active' => stepsColor,
  'due_soon' => accent,
  'grace' => Colors.deepOrange,
  'overdue' || 'suspended' => Colors.redAccent,
  _ => Colors.blueGrey,
};

String _day(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  return d == null ? '' : frDate(d, weekday: false);
}

/// Détail de l'abonnement, instructions de paiement du coach et bouton « J'ai payé ».
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key, this.embedded = false, this.onChanged});
  final bool embedded;
  final VoidCallback? onChanged;
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  late Future<Map<String, dynamic>> future;
  /// Paiement par carte ouvert dans le navigateur : on actualise au retour dans l'app.
  bool paying = false;
  bool opening = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: () {
      if (paying && mounted) refresh();
    });
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> payByCard() async {
    setState(() => opening = true);
    await guard(context, () async {
      final url = await AppScope.of(context).api.subscriptionCheckout();
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) throw Exception(tr('Impossible d\'ouvrir la page de paiement'));
      if (mounted) setState(() => paying = true);
    });
    if (mounted) setState(() => opening = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = AppScope.of(context).api.mySubscription();
  }

  void refresh() {
    setState(() {
      future = AppScope.of(context).api.mySubscription();
    });
    widget.onChanged?.call();
  }

  Future<void> declare(Map<String, dynamic> data) async {
    var method = 'virement';
    final ref = TextEditingController();
    final note = TextEditingController();
    final sub = data['subscription'] as Map<String, dynamic>;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('J\'ai payé')),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Montant : ${money(sub['price'] as num)}'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in ['virement', 'especes', 'cheque', 'autre']) ChoiceChip(label: Text(paymentMethodLabels[m]!), selected: method == m, onSelected: (_) => set(() => method = m)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (method == 'virement' || method == 'cheque')
                    TextField(
                      controller: ref,
                      decoration: InputDecoration(labelText: tr('Référence (facultatif)'), helperText: tr('Numéro du virement ou du chèque')),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: tr('Message au coach (facultatif)')),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Prévenir mon coach'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.declarePayment(method: method, reference: ref.text.trim(), note: note.text.trim());
      refresh();
    }, success: tr('Ton coach est prévenu. Il confirmera ton paiement.'));
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snap.error}'),
                TextButton(onPressed: refresh, child: Text(tr('Réessayer'))),
              ],
            ),
          );
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final data = snap.data!;
        final sub = data['subscription'] as Map<String, dynamic>?;
        final cs = Theme.of(context).colorScheme;
        if (sub == null) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(tr('Ton coach n\'a pas encore configuré d\'abonnement pour toi. Ton accès est libre.'), textAlign: TextAlign.center),
            ),
          );
        }
        final state = sub['state'] as String;
        final color = subStateColor(state);
        final pending = data['pending'] as Map<String, dynamic>?;
        final instructions = (data['instructions'] as String? ?? '').trim();
        final online = data['onlinePayment'] == true;
        final viaCmi = data['onlineProvider'] == 'cmi';
        final history = (data['history'] as List? ?? []).cast<Map<String, dynamic>>();
        final daysLeft = (sub['daysLeft'] as num?)?.toInt();
        final status = switch (state) {
          'active' || 'due_soon' => daysLeft == 0 ? tr('Dernier jour payé aujourd\'hui') : tr('Payé jusqu\'au ${_day(sub['paidUntil'] as String?)} ($daysLeft j)'),
          'grace' => tr('Échéance dépassée depuis le ${_day(sub['paidUntil'] as String?)}. Règle vite pour garder ton accès.'),
          'overdue' => tr('Paiement non reçu : ton accès est suspendu.'),
          'suspended' => tr('Ton coach a suspendu ton accès.'),
          _ => '',
        };
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(22)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.workspace_premium, color: electric),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sub['planName'] as String,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                        ),
                      ),
                      Pill(subStateLabels[state] ?? state, color: state == 'active' ? electric : color),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${money(sub['price'] as num)} / ${periodLabel((sub['months'] as num).toInt())}',
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(status, style: const TextStyle(color: Colors.white70)),
                ],
              ),
            ),
            if (pending != null) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const IconBadge(Icons.hourglass_top, color: waterColor),
                  title: Text(tr('Paiement en attente de confirmation')),
                  subtitle: Text(tr('${money(pending['amount'] as num)} · ${paymentMethodLabels[pending['method']] ?? pending['method']}. Ton coach va le confirmer.')),
                ),
              ),
            ],
            if (paying) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const IconBadge(Icons.credit_card, color: waterColor),
                  title: Text(tr('Paiement par carte en cours')),
                  subtitle: Text(tr('Une fois payé sur la page ${viaCmi ? 'du CMI' : 'Stripe'}, ton abonnement est prolongé tout seul (quelques secondes).')),
                  trailing: TextButton(onPressed: refresh, child: Text(tr('Actualiser'))),
                ),
              ),
            ],
            if (state != 'active' || online) ...[
              const SizedBox(height: 16),
              if (online && state != 'suspended') ...[
                FilledButton.icon(
                  onPressed: opening ? null : payByCard,
                  icon: opening ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.credit_card),
                  label: Text(state == 'active' ? tr('Payer la prochaine période par carte') : tr('Payer ${money(sub['price'] as num)} par carte')),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(viaCmi ? tr('Paiement sécurisé 3D Secure par le CMI, versé directement à ton coach.') : tr('Paiement sécurisé par Stripe, versé directement à ton coach.'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                ),
              ],
              if (pending == null && state != 'suspended' && state != 'active') ...[
                const SizedBox(height: 8),
                FilledButton.tonalIcon(onPressed: () => declare(data), icon: const Icon(Icons.check_circle_outline), label: Text(tr('J\'ai payé'))),
              ],
            ],
            if (instructions.isNotEmpty) ...[
              SectionTitle(tr('Comment payer')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(instructions),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          icon: const Icon(Icons.copy, size: 18),
                          label: Text(tr('Copier')),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: instructions));
                            toast(context, tr('Copié'));
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (history.isNotEmpty) ...[
              SectionTitle(tr('Mes paiements')),
              Card(
                child: Column(
                  children: [
                    for (final p in history)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.receipt_long, color: cs.primary),
                        title: Text('${money(p['amount'] as num)} · ${paymentMethodLabels[p['method']] ?? p['method']}'),
                        subtitle: Text(tr('Du ${_day(p['periodStart'] as String?)} au ${_day(p['periodEnd'] as String?)}')),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon abonnement'))),
      body: body,
    );
  }
}

/// Bandeau en haut de l'espace client quand l'échéance approche ou est dépassée.
class SubscriptionBanner extends StatefulWidget {
  const SubscriptionBanner({super.key});
  @override
  State<SubscriptionBanner> createState() => _SubscriptionBannerState();
}

class _SubscriptionBannerState extends State<SubscriptionBanner> {
  Map<String, dynamic>? data;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    try {
      final d = await AppScope.of(context).api.mySubscription();
      if (mounted) setState(() => data = d);
    } catch (_) {
      // Sans réponse (API ancienne, hors ligne), pas de bandeau.
    }
  }

  @override
  Widget build(BuildContext context) {
    final sub = data?['subscription'] as Map<String, dynamic>?;
    final state = sub?['state'] as String?;
    if (sub == null || !(state == 'due_soon' || state == 'grace')) return const SizedBox.shrink();
    final pending = data!['pending'] != null;
    final days = (sub['daysLeft'] as num?)?.toInt() ?? 0;
    final color = subStateColor(state!);
    final text = pending
        ? tr('Paiement envoyé : ton coach va le confirmer.')
        : state == 'grace'
        ? tr('Ton abonnement est à régler (${money(sub['price'] as num)}).')
        : days == 0
        ? tr('Ton abonnement se termine aujourd\'hui.')
        : tr('Ton abonnement se termine dans $days jour${days > 1 ? 's' : ''}.');
    return Material(
      color: color.withValues(alpha: 0.14),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SubscriptionScreen(onChanged: load))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(pending ? Icons.hourglass_top : Icons.credit_card, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Text(
                pending ? tr('Voir') : tr('Payer'),
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
              Icon(Icons.chevron_right, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

/// Écran affiché quand l'accès est coupé pour impayé : abonnement et messagerie restent ouverts.
class SuspendedScreen extends StatefulWidget {
  const SuspendedScreen({super.key, required this.onRetry});
  final VoidCallback onRetry;
  @override
  State<SuspendedScreen> createState() => _SuspendedScreenState();
}

class _SuspendedScreenState extends State<SuspendedScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final coachId = s.user?.coachId;
    return Scaffold(
      appBar: AppBar(
        title: Text(tab == 0 ? tr('Accès suspendu') : (s.user?.coachName ?? tr('Mon coach'))),
        actions: [
          IconButton(tooltip: tr('Réessayer'), icon: const Icon(Icons.refresh), onPressed: widget.onRetry),
          IconButton(tooltip: tr('Se déconnecter'), icon: const Icon(Icons.logout), onPressed: s.logout),
        ],
      ),
      body: tab == 0 || coachId == null
          ? Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
                  child: Text(tr('Ton accès à tes repas, séances et progrès est en pause. Tes données sont gardées : tout revient dès que ton coach confirme ton paiement.')),
                ),
                Expanded(child: SubscriptionScreen(embedded: true, onChanged: widget.onRetry)),
              ],
            )
          : MessagesScreen(otherId: coachId, otherName: s.user?.coachName ?? tr('Coach'), embedded: true),
      bottomNavigationBar: coachId == null
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                NavigationDestination(icon: Icon(Icons.credit_card), label: tr('Abonnement')),
                NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: tr('Coach')),
              ],
            ),
    );
  }
}
