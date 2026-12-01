// Onglet Paiements du coach : brancher son contrat CMI (banque marocaine) pour que ses clients
// paient par carte, en dirhams, sur la page sécurisée du CMI.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/billing_api.dart';
import '../common.dart';

/// Carte « Paiement par carte (CMI) ». Cachée tant que le CMI n'est pas activé sur Coach212.
class CmiCard extends StatefulWidget {
  const CmiCard({super.key});
  @override
  State<CmiCard> createState() => _CmiCardState();
}

class _CmiCardState extends State<CmiCard> {
  Map<String, dynamic>? data;
  bool busy = false;
  bool testing = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Retour dans l'app après un paiement d'essai : on relit le résultat.
    _life = AppLifecycleListener(onResume: () {
      if (testing) load();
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
      final d = await AppScope.of(context).api.cmiStatus();
      if (mounted) setState(() => data = d);
    } catch (_) {
      // API sans CMI (ancienne version) : la carte reste cachée.
    }
  }

  /// Saisie de l'identifiant marchand et de la clé de hachage, en test ou en production.
  Future<void> configure({String? forceMode}) async {
    final d = data ?? const {};
    final idCtrl = TextEditingController(text: d['clientId'] as String? ?? '');
    final keyCtrl = TextEditingController();
    var mode = forceMode ?? (d['status'] == 'live' ? 'live' : 'test');
    final hasKey = d['hasStoreKey'] == true;
    final saved = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr('Identifiants CMI')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                tr('Recopie les identifiants envoyés par le CMI après la signature du contrat avec ta banque. '
                'Le CMI donne des identifiants de test, puis d\'autres pour la production.'),
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'test', label: Text(tr('Test')), icon: Icon(Icons.science_outlined)),
                  ButtonSegment(value: 'live', label: Text(tr('Production')), icon: Icon(Icons.verified_outlined)),
                ],
                selected: {mode},
                onSelectionChanged: (s) => setD(() => mode = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: idCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('Identifiant marchand (Client ID)'), hintText: tr('ex. 600000000')),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: keyCtrl,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: tr('Clé de hachage (store key)'),
                  helperText: hasKey ? tr('Laisse vide pour garder la clé déjà enregistrée.') : tr('Gardée chiffrée sur le serveur, jamais affichée.'),
                  helperMaxLines: 2,
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, {'clientId': idCtrl.text.trim(), 'storeKey': keyCtrl.text.trim(), 'mode': mode}),
              child: Text(tr('Enregistrer')),
            ),
          ],
        ),
      ),
    );
    idCtrl.dispose();
    keyCtrl.dispose();
    if (saved == null || !mounted) return;
    setState(() => busy = true);
    await guard(context, () async {
      final r = await AppScope.of(context).api.saveCmi(clientId: saved['clientId'] as String, storeKey: saved['storeKey'] as String, mode: saved['mode'] as String);
      if (mounted) setState(() => data = r);
    }, success: saved['mode'] == 'live' ? tr('CMI en production : tes clients peuvent payer par carte') : tr('Identifiants de test enregistrés'));
    if (mounted) setState(() => busy = false);
  }

  Future<void> testPayment() async {
    setState(() => busy = true);
    await guard(context, () async {
      final url = await AppScope.of(context).api.testCmi();
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) throw Exception(tr('Impossible d\'ouvrir la page de paiement'));
      testing = true;
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Retirer le CMI ?')),
        content: Text(tr('Tes clients ne pourront plus payer par carte CMI dans l\'app. Tes identifiants sont effacés de Coach212 ; ton contrat avec la banque ne change pas.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Retirer'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      await AppScope.of(context).api.removeCmi();
      await load();
    }, success: tr('CMI retiré'));
  }

  void showGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Obtenir un contrat CMI')),
        content: SingleChildScrollView(child: Text(cmiBankGuide, style: TextStyle(fontSize: 13))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Compris')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null || d['available'] != true) return const SizedBox.shrink();
    final status = d['status'] as String? ?? 'none';
    final last = d['lastTest'] as Map<String, dynamic>?;
    final tested = d['testedAt'] != null;
    final cs = Theme.of(context).colorScheme;
    final (IconData icon, Color color, String title, String text) = switch (status) {
      'live' => (
          Icons.verified,
          stepsColor,
          tr('Paiement par carte CMI actif'),
          tr('Tes clients paient leur formule par carte bancaire (3D Secure). L\'argent arrive sur ton compte bancaire, l\'abonnement est prolongé tout seul. Aucune commission Coach212.'),
        ),
      'test' => (
          Icons.science_outlined,
          accent,
          tr('CMI en mode test'),
          tested
              ? tr('Paiement d\'essai réussi. Quand le CMI t\'envoie tes identifiants de production, passe en production.')
              : last?['status'] == 'failed'
                  ? tr('Le dernier essai a été refusé${last?['error'] != null ? ' (${last?['error']})' : ''}. Vérifie la clé de hachage et réessaie avec une carte de test du CMI.')
                  : tr('Fais un paiement d\'essai avec une carte de test du CMI (aucun vrai débit). Tes clients ne voient pas encore la carte.'),
        ),
      _ => (
          Icons.credit_card,
          waterColor,
          tr('Paiement par carte (CMI)'),
          tr('Pour les coachs au Maroc : tes clients paient en dirhams par carte, sur la page sécurisée du CMI. Il faut un contrat « paiement en ligne » avec ta banque.'),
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
                if (status != 'none' && d['clientId'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(tr('Identifiant marchand : ${d['clientId']}'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                  ),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: tr('Plus'),
              onSelected: (v) {
                switch (v) {
                  case 'guide':
                    showGuide();
                  case 'modifier':
                    configure();
                  case 'test':
                    configure(forceMode: 'test');
                  default:
                    remove();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'guide', child: Text(tr('Comment obtenir un contrat CMI'))),
                if (status != 'none') PopupMenuItem(value: 'modifier', child: Text(tr('Modifier mes identifiants'))),
                if (status == 'live') PopupMenuItem(value: 'test', child: Text(tr('Repasser en mode test'))),
                if (status != 'none') PopupMenuItem(value: 'retirer', child: Text(tr('Retirer le CMI'))),
              ],
            ),
          ]),
          Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
            if (status == 'none') TextButton(onPressed: showGuide, child: Text(tr('Comment l\'obtenir ?'))),
            if (status == 'none') FilledButton.tonal(onPressed: busy ? null : () => configure(), child: Text(tr('Brancher le CMI'))),
            if (status == 'test') TextButton(onPressed: busy ? null : testPayment, child: Text(tr('Paiement d\'essai'))),
            if (status == 'test') FilledButton.tonal(onPressed: busy ? null : () => configure(forceMode: 'live'), child: Text(tr('Passer en production'))),
          ]),
        ]),
      ),
    );
  }
}

/// Ce qu'un coach doit demander à sa banque pour avoir le paiement par carte CMI.
String get cmiBankGuide => tr('''Le CMI (Centre Monétique Interbancaire) est la passerelle de paiement des banques marocaines. Le contrat se signe avec TA banque (celle de ton compte professionnel), pas avec Coach212.

1. Prends rendez-vous avec ton conseiller et demande un « contrat d'acceptation de paiement par carte sur Internet (e-commerce) via le CMI ».

2. Prépare : ta pièce d'identité, ton statut (auto-entrepreneur, SARL…), ton identifiant fiscal (IF), ton ICE, ton RC si société, ton RIB professionnel et l'adresse de ton site (ta page Coach212).

3. Précise que tu veux la solution « 3D Secure, page de paiement hébergée par le CMI » (3D Pay Hosting) et le paiement en dirhams.

4. Le CMI vérifie ta page : elle doit montrer tes prix, tes conditions de vente et de remboursement, et tes coordonnées.

5. Le CMI t'envoie un identifiant marchand (Client ID) et une clé de hachage (store key) de test. Saisis-les ici en mode Test et fais un paiement d'essai.

6. Après validation, le CMI envoie les identifiants de production : saisis-les ici en mode Production. Tes clients peuvent alors payer par carte.

Coûts : la banque fixe des frais d'ouverture éventuels et une commission par paiement (souvent 1,5 à 3 %). Coach212 ne prend rien.''');
