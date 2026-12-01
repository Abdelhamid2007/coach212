// Abonnement Coach IA : essai gratuit, prix au mois ou à l'année, paiement par carte (CMI ou Stripe),
// jours offerts par le parrainage. Bloquant quand l'essai est fini (le compte et les données restent).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/session.dart';
import '../common.dart';
import 'share_card.dart';

String _dh(num v) => '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(2).replaceAll('.', ',')} DH';

class AiPlanScreen extends StatefulWidget {
  const AiPlanScreen({super.key, required this.client, this.blocking = false});
  final ClientData client;
  /// Essai fini : écran à la place de l'app (pas de retour possible).
  final bool blocking;
  @override
  State<AiPlanScreen> createState() => _AiPlanScreenState();
}

class _AiPlanScreenState extends State<AiPlanScreen> {
  int months = 12;
  bool busy = false;

  Future<void> _pay() async {
    setState(() => busy = true);
    await guard(context, () async {
      final url = await widget.client.api.aiPlanCheckout(months);
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) toast(context, tr('Ouvre ce lien pour payer : $url'));
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> _refresh() async {
    await widget.client.load();
    if (!mounted) return;
    final active = widget.client.aiPlan?['active'] == true;
    toast(context, active ? tr('Merci ! Ton Coach IA est actif.') : tr('Paiement pas encore reçu : réessaie dans une minute.'));
    if (active && !widget.blocking && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final plan = widget.client.aiPlan ?? const {};
    final prices = (plan['prices'] as Map?) ?? const {'month': 79, 'year': 699};
    final month = prices['month'] as num;
    final year = prices['year'] as num;
    final canPay = plan['cmi'] == true || plan['stripe'] == true;
    final active = plan['active'] == true;
    final paid = plan['paid'] == true;
    final until = plan['accessUntil'] as String?;
    final daysLeft = (plan['daysLeft'] as num?)?.toInt();
    final s = AppScope.of(context);
    final saving = (month * 12 - year).round();

    Widget option(int m, String title, String price, String? note) => Card(
          key: ValueKey('ai-plan-$m'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: months == m ? Theme.of(context).colorScheme.primary : Colors.transparent, width: 2),
          ),
          child: ListTile(
            onTap: () => setState(() => months = m),
            leading: Icon(months == m ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: months == m ? Theme.of(context).colorScheme.primary : null),
            title: Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            subtitle: note == null ? null : Text(note),
            trailing: Text(price, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          ),
        );

    final body = ListView(padding: const EdgeInsets.all(16), children: [
      Icon(Icons.auto_awesome, size: 48, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 8),
      Text(
        !active ? tr('Ton essai gratuit est terminé') : paid ? tr('Ton Coach IA est actif') : tr('Essai gratuit : encore $daysLeft jour(s)'),
        key: const Key('ai-plan-title'),
        textAlign: TextAlign.center,
        style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 6),
      Text(
        active && until != null
            ? tr('Accès jusqu\'au ${frDate(DateTime.parse(until), weekday: false)}.')
            : tr('Tes données sont gardées : abonne-toi pour retrouver ton plan, tes séances et ton Coach IA.'),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final line in [
              tr('Plan repas marocain halal, ajusté chaque semaine'),
              tr('Séances adaptées à ton matériel et ton niveau'),
              tr('Chat avec ton Coach IA, en darija, 7 j/7'),
              tr('Analyse des photos de repas et bilan du vendredi'),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [const Icon(Icons.check_circle, color: mint, size: 20), const SizedBox(width: 8), Expanded(child: Text(line))]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      option(12, tr('1 an'), _dh(year), saving > 0 ? tr('Soit ${_dh((year / 12).round())} par mois · ${_dh(saving)} d\'économie') : null),
      option(1, tr('1 mois'), _dh(month), tr('Sans engagement')),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('ai-plan-pay'),
        onPressed: busy || !canPay ? null : _pay,
        icon: const Icon(Icons.lock),
        label: Text(tr('Je m\'abonne : ${_dh(months == 12 ? year : month)}')),
      ),
      if (!canPay)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(tr('Le paiement par carte ouvre très bientôt.'), textAlign: TextAlign.center, style: t.bodySmall),
        ),
      TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: Text(tr('J\'ai payé, actualiser'))),
      Text(tr('Paiement sécurisé par carte bancaire. Pas de renouvellement automatique : tu choisis quand prolonger.'), textAlign: TextAlign.center, style: t.bodySmall),
      const SizedBox(height: 16),
      ShareProgressCard(client: widget.client),
      if (widget.blocking) ...[
        const SizedBox(height: 8),
        TextButton.icon(onPressed: s.logout, icon: const Icon(Icons.logout), label: Text(tr('Se déconnecter'))),
      ],
    ]);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon abonnement Coach IA')), automaticallyImplyLeading: !widget.blocking),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: body))),
    );
  }
}

/// Bandeau en haut de l'app : fin de l'essai dans 3 jours ou moins.
class AiTrialBanner extends StatelessWidget {
  const AiTrialBanner({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: client,
      builder: (context, _) {
        final p = client.aiPlan;
        final days = (p?['daysLeft'] as num?)?.toInt();
        if (p == null || p['active'] != true || p['paid'] == true || days == null || days > 3) return const SizedBox.shrink();
        return Material(
          key: const Key('ai-trial-banner'),
          color: saffron.withValues(alpha: 0.16),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.hourglass_bottom, color: saffron),
            title: Text(days <= 1 ? tr('Dernier jour de ton essai gratuit') : tr('Essai gratuit : plus que $days jours')),
            trailing: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AiPlanScreen(client: client))),
              child: Text(tr('S\'abonner')),
            ),
          ),
        );
      },
    );
  }
}
