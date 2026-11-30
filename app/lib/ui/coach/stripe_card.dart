// Onglet Paiements du coach : relier son compte Stripe pour que ses clients paient par carte.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/billing_api.dart';
import '../common.dart';

/// Carte « Paiement par carte (Stripe) », toujours visible (bouton grisé tant que Stripe n'est pas activé sur Coach212).
class StripeConnectCard extends StatefulWidget {
  const StripeConnectCard({super.key});
  @override
  State<StripeConnectCard> createState() => _StripeConnectCardState();
}

class _StripeConnectCardState extends State<StripeConnectCard> {
  Map<String, dynamic>? data;
  bool busy = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Retour dans l'app après l'inscription Stripe : on relit l'état du compte.
    _life = AppLifecycleListener(onResume: () {
      if (data?['status'] != null && data?['status'] != 'none' && data?['status'] != 'ready') check(silent: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final d = await AppScope.of(context).api.stripeStatus();
      if (mounted) setState(() => data = d);
    } catch (_) {
      // API sans Stripe (ancienne version) : la carte reste cachée.
    }
  }

  Future<void> check({bool silent = false}) async {
    final api = AppScope.of(context).api;
    if (silent) {
      try {
        final d = await api.refreshStripe();
        if (mounted) setState(() => data = d);
      } catch (_) {}
      return;
    }
    await guard(context, () async {
      final d = await api.refreshStripe();
      if (mounted) setState(() => data = d);
    });
  }

  Future<void> connect() async {
    String? country;
    if (data?['status'] == 'none') {
      final countries = (data?['countries'] as List? ?? const []).cast<Map>();
      country = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(tr('Pays de ton entreprise')),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                tr('Stripe ouvre des comptes pour les entreprises de ces pays. Une activité enregistrée seulement au Maroc ne peut pas avoir de compte Stripe : garde alors les autres moyens de paiement.'),
                style: TextStyle(fontSize: 13),
              ),
            ),
            for (final c in countries)
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, c['code'] as String), child: Text('${c['name']}')),
          ],
        ),
      );
      if (country == null || !mounted) return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      final url = await AppScope.of(context).api.connectStripe(country: country);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      await load();
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> openDashboard() async {
    await guard(context, () async {
      final url = await AppScope.of(context).api.stripeDashboard();
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    });
  }

  Future<void> disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Délier ton compte Stripe ?')),
        content: Text(tr('Tes clients ne pourront plus payer par carte dans l\'app. Ton compte Stripe et l\'argent déjà reçu restent à toi.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Délier'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.disconnectStripe();
      await load();
    }, success: tr('Compte Stripe délié'));
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    // API ancienne ou injoignable : rien à montrer.
    if (d == null) return const SizedBox.shrink();
    // Stripe pas encore activé sur Coach212 : la carte reste visible, le bouton est grisé avec une explication.
    final available = d['available'] == true;
    final admin = AppScope.of(context).user?.isAdmin == true;
    final status = d['status'] as String? ?? 'none';
    final fee = (d['feePercent'] as num? ?? 0);
    final cs = Theme.of(context).colorScheme;
    final (IconData icon, Color color, String title, String text) = switch (status) {
      'ready' => (
          Icons.verified,
          stepsColor,
          tr('Paiement par carte actif'),
          tr('Tes clients paient leur formule par carte dans l\'app et l\'abonnement est prolongé tout seul. Coach212 encaisse le paiement, '
              '${fee > 0 ? 'garde sa commission de ${fee.toString().replaceAll('.', ',')} % ' : 'ne prend aucune commission '}'
              'et Stripe te verse le reste sur ton compte bancaire.'),
        ),
      'review' => (Icons.hourglass_top, accent, tr('Stripe vérifie ton compte'), tr('Ça prend en général quelques minutes à 2 jours. Touche « Vérifier » pour voir si c\'est validé.')),
      'incomplete' => (Icons.pending_actions, accent, tr('Inscription Stripe à terminer'), tr('Il manque des informations sur Stripe (identité, IBAN…). Continue là où tu t\'es arrêté.')),
      _ => (
          Icons.credit_card,
          waterColor,
          tr('Paiement par carte (Stripe)'),
          available
              ? tr('Tes clients paient en ligne. Coach212 encaisse par Stripe, garde sa commission${fee > 0 ? ' (${fee.toString().replaceAll('.', ',')} %)' : ''} et te reverse le reste sur ton compte Stripe, puis ton compte bancaire. '
                  'Stripe demande une entreprise ou un statut dans un pays pris en charge (pas le Maroc). Les virements, Cashplus et espèces restent possibles.')
              : admin
                  ? tr('Pas encore activé : ajoute les secrets STRIPE_SECRET_KEY et STRIPE_WEBHOOK_SECRET au Worker Cloudflare (README, « Paiement par carte avec Stripe »). Le bouton ci-dessous marchera ensuite pour tous les coachs.')
                  : tr('Bientôt disponible : Coach212 active le paiement par carte. Tu pourras alors relier ton compte Stripe ici. En attendant, tes clients paient par virement, Cashplus ou espèces.'),
        ),
    };
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              ]),
            ),
            if (status != 'none')
              PopupMenuButton<String>(
                tooltip: tr('Plus'),
                onSelected: (_) => disconnect(),
                itemBuilder: (_) => [PopupMenuItem(value: 'delier', child: Text(tr('Délier mon compte Stripe')))],
              ),
          ]),
          Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
            if (status == 'ready')
              TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(tr('Tableau de bord Stripe')),
                onPressed: busy ? null : openDashboard,
              ),
            if (status == 'review' || status == 'incomplete') TextButton(onPressed: busy ? null : () => check(), child: Text(tr('Vérifier'))),
            if (status == 'incomplete') FilledButton.tonal(onPressed: busy ? null : connect, child: Text(tr('Continuer sur Stripe'))),
            if (status == 'none') FilledButton.tonal(onPressed: busy || !available ? null : connect, child: Text(tr('Relier mon compte Stripe'))),
          ]),
        ]),
      ),
    );
  }
}
