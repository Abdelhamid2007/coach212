// Onglet Paiements du coach : relier son compte Stripe pour que ses clients paient par carte.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/billing_api.dart';
import '../common.dart';

/// Carte « Paiement par carte (Stripe) ». Cachée tant que Stripe n'est pas activé sur Coach212.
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
          title: const Text('Pays de ton entreprise'),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Stripe ouvre des comptes pour les entreprises de ces pays. Une activité enregistrée seulement au Maroc ne peut pas avoir de compte Stripe : garde alors les autres moyens de paiement.',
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

  Future<void> disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Délier ton compte Stripe ?'),
        content: const Text('Tes clients ne pourront plus payer par carte dans l\'app. Ton compte Stripe et l\'argent déjà reçu restent à toi.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Délier')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.disconnectStripe();
      await load();
    }, success: 'Compte Stripe délié');
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null || d['available'] != true) return const SizedBox.shrink();
    final status = d['status'] as String? ?? 'none';
    final fee = (d['feePercent'] as num? ?? 0);
    final cs = Theme.of(context).colorScheme;
    final (IconData icon, Color color, String title, String text) = switch (status) {
      'ready' => (
          Icons.verified,
          stepsColor,
          'Paiement par carte actif',
          'Tes clients peuvent payer leur formule par carte dans l\'app. L\'argent arrive sur ton compte Stripe, l\'abonnement est prolongé tout seul. '
              '${fee > 0 ? 'Commission Coach212 : ${fee.toString().replaceAll('.', ',')} %.' : 'Aucune commission Coach212.'}',
        ),
      'review' => (Icons.hourglass_top, accent, 'Stripe vérifie ton compte', 'Ça prend en général quelques minutes à 2 jours. Touche « Vérifier » pour voir si c\'est validé.'),
      'incomplete' => (Icons.pending_actions, accent, 'Inscription Stripe à terminer', 'Il manque des informations sur Stripe (identité, IBAN…). Continue là où tu t\'es arrêté.'),
      _ => (
          Icons.credit_card,
          waterColor,
          'Paiement par carte (Stripe)',
          'Tes clients paient en ligne et l\'argent arrive directement sur ton compte Stripe. Il faut une entreprise dans un pays pris en charge par Stripe (pas le Maroc). Les virements, Cashplus et espèces restent possibles.',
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
                tooltip: 'Plus',
                onSelected: (_) => disconnect(),
                itemBuilder: (_) => const [PopupMenuItem(value: 'delier', child: Text('Délier mon compte Stripe'))],
              ),
          ]),
          Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
            if (status == 'ready')
              TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Tableau de bord Stripe'),
                onPressed: () => launchUrl(Uri.parse('https://dashboard.stripe.com'), mode: LaunchMode.externalApplication),
              ),
            if (status == 'review' || status == 'incomplete') TextButton(onPressed: busy ? null : () => check(), child: const Text('Vérifier')),
            if (status == 'incomplete') FilledButton.tonal(onPressed: busy ? null : connect, child: const Text('Continuer sur Stripe')),
            if (status == 'none') FilledButton.tonal(onPressed: busy ? null : connect, child: const Text('Relier mon compte Stripe')),
          ]),
        ]),
      ),
    );
  }
}
