// Réglages de la plateforme Coach212 (propriétaire) : état des paiements par carte, commission,
// prix des formules des coachs, contrat CMI de la plateforme et abonnements payés par les coachs.
// Les clés secrètes (Stripe, chiffrement CMI) restent dans Cloudflare : l'app montre seulement leur état.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../coach/brand_cards.dart';
import '../common.dart';
import 'admin_screen.dart';

class PlatformScreen extends StatefulWidget {
  const PlatformScreen({super.key});
  @override
  State<PlatformScreen> createState() => _PlatformScreenState();
}

class _PlatformScreenState extends State<PlatformScreen> {
  Map<String, dynamic>? data;
  Map<String, dynamic>? stripeAccount;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    try {
      final d = await AppScope.of(context).api.platformSettings();
      if (mounted) setState(() => (data = d, error = null));
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  void apply(Map<String, dynamic> d) => setState(() => data = d);

  String money(num cents) => '${(cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2)} MAD';

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Réglages de la plateforme')),
        actions: [IconButton(tooltip: tr('Actualiser'), icon: const Icon(Icons.refresh), onPressed: load)],
      ),
      body: d == null
          ? Center(child: error == null ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center)))
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                SectionTitle(tr('Argent encaissé')),
                _Payments(payments: (d['payments'] as Map).cast<String, dynamic>(), money: money),
                SectionTitle(tr('Commission et prix')),
                _PricesCard(data: d, onSaved: apply, onFeeChanged: load),
                SectionTitle(tr('Stripe (carte, compte plateforme)')),
                _StripeCard(stripe: (d['stripe'] as Map).cast<String, dynamic>(), account: stripeAccount, onChecked: (a) => setState(() => stripeAccount = a)),
                SectionTitle(tr('CMI (carte au Maroc)')),
                _CmiCard(cmi: (d['cmi'] as Map).cast<String, dynamic>(), onSaved: apply),
                const SizedBox(height: 12),
                Text(
                  tr('Les clés secrètes (STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, CMI_ENCRYPTION_KEY) se règlent dans Cloudflare > Workers & Pages > coach212-api > Settings > Variables and Secrets. '
                  'Elles ne transitent jamais par l\'app.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ]),
            ),
    );
  }
}

class _Payments extends StatelessWidget {
  const _Payments({required this.payments, required this.money});
  final Map<String, dynamic> payments;
  final String Function(num) money;

  @override
  Widget build(BuildContext context) {
    final recent = (payments['recent'] as List? ?? []).cast<Map<String, dynamic>>();
    final muted = Theme.of(context).textTheme.bodySmall;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 24, runSpacing: 12, children: [
            _Figure(tr('Abonnements coachs ce mois'), money(payments['monthCents'] as num? ?? 0)),
            _Figure(tr('Abonnements coachs (total)'), money(payments['totalCents'] as num? ?? 0)),
            _Figure(tr('Commission ce mois'), money(payments['commissionMonthCents'] as num? ?? 0)),
            _Figure(tr('Commission (total)'), money(payments['commissionTotalCents'] as num? ?? 0)),
          ]),
          const SizedBox(height: 12),
          Text(tr('Derniers abonnements payés par carte'), style: Theme.of(context).textTheme.titleSmall),
          if (recent.isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Aucun pour l\'instant.'), style: muted)),
          for (final p in recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(p['provider'] == 'cmi' ? Icons.account_balance : Icons.credit_card),
              title: Text(tr('${p['coachName']} · ${planLabel(p['plan'] as String)} · ${p['months']} mois')),
              subtitle: Text(tr('${frShortDate((p['paidAt'] as String? ?? '').split(' ').first)} · jusqu\'au ${frShortDate(p['paidUntil'] as String? ?? '')}${p['test'] == true ? ' · test' : ''}')),
              trailing: Text('${p['amount']} ${p['currency']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          Text(tr('Les paiements de test ne comptent pas dans les totaux. Commission : prélevée sur les paiements des clients par carte (Stripe).'), style: muted),
        ]),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

class _PricesCard extends StatefulWidget {
  const _PricesCard({required this.data, required this.onSaved, required this.onFeeChanged});
  final Map<String, dynamic> data;
  final ValueChanged<Map<String, dynamic>> onSaved;
  final VoidCallback onFeeChanged;
  @override
  State<_PricesCard> createState() => _PricesCardState();
}

class _PricesCardState extends State<_PricesCard> {
  late final solo = TextEditingController(text: _fmt((widget.data['prices'] as Map)['solo']));
  late final pro = TextEditingController(text: _fmt((widget.data['prices'] as Map)['pro']));

  static String _fmt(Object? v) => '$v'.replaceAll(RegExp(r'\.0$'), '');

  @override
  Widget build(BuildContext context) {
    final fee = '${widget.data['feePercent'] ?? 0}'.replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBadge(Icons.percent),
            title: Text(tr('Commission Coach212 : $fee %')),
            subtitle: Text(tr('Gardée sur chaque paiement d\'un client par carte, le reste est reversé à son coach.')),
            trailing: TextButton(
              onPressed: () async {
                if (await editPlatformFee(context, widget.data['feePercent'] as num? ?? 0, 30)) widget.onFeeChanged();
              },
              child: Text(tr('Modifier')),
            ),
          ),
          const Divider(),
          Text(tr('Prix mensuel des formules coach'), style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: solo, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Solo'), suffixText: tr('MAD / mois')))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: pro, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Pro'), suffixText: tr('MAD / mois')))),
          ]),
          const SizedBox(height: 8),
          Text(tr('Prix payés par les coachs pour leur abonnement Coach212 (1 mois ou 12 mois). Les abonnements déjà payés ne changent pas.'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => guard(context, () async {
              final s = num.tryParse(solo.text.trim().replaceAll(',', '.'));
              final p = num.tryParse(pro.text.trim().replaceAll(',', '.'));
              if (s == null || p == null) throw Exception(tr('Indique deux prix en dirhams.'));
              widget.onSaved(await AppScope.of(context).api.savePlatformPrices(solo: s, pro: p));
            }, success: tr('Prix enregistrés')),
            child: Text(tr('Enregistrer les prix')),
          ),
        ]),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine(this.ok, this.text, {this.warn = false});
  final bool ok;
  final bool warn;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ok ? Icons.check_circle : (warn ? Icons.info : Icons.cancel), size: 18, color: ok ? stepsColor : (warn ? accent : Colors.red)),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}

class _CopyLine extends StatelessWidget {
  const _CopyLine(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(label),
        subtitle: SelectableText(value),
        trailing: IconButton(
          tooltip: tr('Copier'),
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (context.mounted) toast(context, tr('Adresse copiée'));
          },
        ),
      );
}

class _StripeCard extends StatelessWidget {
  const _StripeCard({required this.stripe, required this.account, required this.onChecked});
  final Map<String, dynamic> stripe;
  final Map<String, dynamic>? account;
  final ValueChanged<Map<String, dynamic>> onChecked;

  @override
  Widget build(BuildContext context) {
    final configured = stripe['configured'] == true;
    final mode = stripe['mode'] as String?;
    final secrets = stripe['webhookSecrets'] as num? ?? 0;
    final a = account;
    final bank = a?['bank'] as Map?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _StatusLine(configured, configured ? tr('Clé Stripe présente (mode ${mode == 'test' ? 'test' : 'production'})') : tr('Pas de clé Stripe (STRIPE_SECRET_KEY)')),
          if (configured && mode == 'test') _StatusLine(false, tr('Mode test : seul toi peux payer, avec une carte de test. Les coachs ne voient pas encore le paiement par carte.'), warn: true),
          _StatusLine(secrets > 0, secrets > 0 ? tr('Webhook configuré ($secrets secret${secrets > 1 ? 's' : ''})') : tr('Webhook manquant (STRIPE_WEBHOOK_SECRET) : les paiements ne seraient pas confirmés')),
          _StatusLine(true, tr('${stripe['coachesReady'] ?? 0} coach(s) encaissent par carte, ${stripe['coachesLinked'] ?? 0} ont relié Stripe')),
          _CopyLine(tr('Adresse du webhook (événements du compte et des comptes connectés)'), stripe['webhookUrl'] as String? ?? ''),
          if (a != null) ...[
            const Divider(),
            _StatusLine(a['chargesEnabled'] == true, tr('Compte ${a['name'] ?? a['id']} (${a['country'] ?? '?'}) : paiements ${a['chargesEnabled'] == true ? 'actifs' : 'pas encore actifs'}')),
            _StatusLine(a['payoutsEnabled'] == true, tr('Virements vers ta banque ${a['payoutsEnabled'] == true ? 'actifs' : 'pas encore actifs'}')),
            _StatusLine(bank != null, bank != null ? tr('Compte bancaire : ${bank['bankName'] ?? 'banque'} •••• ${bank['last4'] ?? ''} (${'${bank['currency'] ?? ''}'.toUpperCase()})') : tr('Aucun compte bancaire visible : ajoute-le dans Stripe'), warn: bank == null),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (configured)
              OutlinedButton.icon(
                icon: const Icon(Icons.verified_outlined),
                label: Text(tr('Vérifier mon compte Stripe')),
                onPressed: () => guard(context, () async => onChecked(await AppScope.of(context).api.checkPlatformStripe())),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.account_balance_outlined),
              label: Text(tr('Compte bancaire (Stripe)')),
              onPressed: () => launchUrl(Uri.parse('https://dashboard.stripe.com/settings/payouts'), mode: LaunchMode.externalApplication),
            ),
          ]),
          const SizedBox(height: 6),
          Text(tr('Ton compte bancaire (IBAN) se règle chez Stripe : Paramètres > Virements. L\'argent des abonnements coachs et la commission y arrivent.'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _CmiCard extends StatefulWidget {
  const _CmiCard({required this.cmi, required this.onSaved});
  final Map<String, dynamic> cmi;
  final ValueChanged<Map<String, dynamic>> onSaved;
  @override
  State<_CmiCard> createState() => _CmiCardState();
}

class _CmiCardState extends State<_CmiCard> {
  late final clientId = TextEditingController(text: widget.cmi['clientId'] as String? ?? '');
  final storeKey = TextEditingController();
  late String mode = widget.cmi['status'] == 'live' ? 'live' : 'test';

  @override
  Widget build(BuildContext context) {
    final c = widget.cmi;
    final configured = c['configured'] == true;
    final status = c['status'] as String? ?? 'none';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _StatusLine(configured, configured ? tr('Chiffrement CMI actif (CMI_ENCRYPTION_KEY)') : tr('Secret CMI_ENCRYPTION_KEY manquant dans Cloudflare')),
          _StatusLine(status != 'none', switch (status) {
            'live' => tr('Contrat CMI de Coach212 en production : les coachs peuvent payer leur abonnement par carte'),
            'test' => tr('Contrat CMI de Coach212 en mode test : seul toi peux faire un paiement d\'essai'),
            _ => tr('Pas encore de contrat CMI pour Coach212'),
          }, warn: status == 'test'),
          _StatusLine(true, tr('${c['coachesLive'] ?? 0} coach(s) encaissent par CMI, ${c['coachesTest'] ?? 0} en test')),
          _CopyLine(tr('Adresse de callback à donner au CMI'), c['callbackUrl'] as String? ?? ''),
          if (configured) ...[
            const Divider(),
            Text(tr('Contrat marchand de Coach212 (abonnements des coachs)'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(controller: clientId, decoration: InputDecoration(labelText: tr('Identifiant marchand (Client ID)'))),
            const SizedBox(height: 8),
            TextField(
              controller: storeKey,
              obscureText: true,
              decoration: InputDecoration(labelText: tr('Clé de hachage (store key)'), helperText: status == 'none' ? null : tr('Laisse vide pour garder la clé enregistrée')),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [ButtonSegment(value: 'test', label: Text(tr('Test'))), ButtonSegment(value: 'live', label: Text(tr('Production')))],
              selected: {mode},
              onSelectionChanged: (v) => setState(() => mode = v.first),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              FilledButton(
                onPressed: () => guard(context, () async {
                  widget.onSaved(await AppScope.of(context).api.savePlatformCmi(clientId: clientId.text, storeKey: storeKey.text, mode: mode));
                  storeKey.clear();
                }, success: tr('Contrat CMI enregistré')),
                child: Text(tr('Enregistrer')),
              ),
              if (status != 'none')
                TextButton(
                  onPressed: () => guard(context, () async => widget.onSaved(await AppScope.of(context).api.deletePlatformCmi()), success: tr('Contrat CMI retiré')),
                  child: Text(tr('Retirer')),
                ),
            ]),
            const SizedBox(height: 6),
            Text(tr('La clé est chiffrée sur le serveur et n\'est jamais renvoyée à l\'app. L\'argent arrive sur le compte bancaire lié à ce contrat chez ta banque.'), style: Theme.of(context).textTheme.bodySmall),
          ],
        ]),
      ),
    );
  }
}
