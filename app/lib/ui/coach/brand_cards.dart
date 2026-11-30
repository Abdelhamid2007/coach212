// Espace coach : sa marque (nom, logo, couleur vus par ses clients) et son abonnement Coach212.
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/api.dart';
import '../common.dart';

/// Couleurs d'accent proposées (la première est le rouge Coach212).
const brandColors = <int>[0xFFE5383B, 0xFF2F80ED, 0xFF7B61FF, 0xFFE91E63, 0xFFFF8A3D, 0xFFF2C94C, 0xFF00BFA5, 0xFF1FE27A, 0xFF795548, 0xFF0B1E3F];

class BrandCard extends StatefulWidget {
  const BrandCard({super.key});
  @override
  State<BrandCard> createState() => _BrandCardState();
}

class _BrandCardState extends State<BrandCard> {
  late final TextEditingController name;
  int? color;
  bool busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final u = AppScope.of(context).user!;
    if (!_ready) {
      _ready = true;
      name = TextEditingController(text: u.brand?.name ?? u.name);
      color = u.brand?.color;
    }
  }

  bool _ready = false;

  Future<void> pickLogo() async {
    final s = AppScope.of(context);
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (f == null || !mounted) return;
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    await guard(context, () => s.setLogo(bytes), success: 'Logo mis à jour');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    final preview = CoachBrand(name: name.text.trim().isEmpty ? u.name : name.text.trim(), color: color, logoUrl: u.brand?.logoUrl);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tes clients voient ton nom, ton logo et ta couleur dans leur app.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 14),
          Row(children: [
            BrandBadge(brand: preview, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(icon: const Icon(Icons.image_outlined, size: 18), label: Text(u.brand?.logoUrl == null ? 'Ajouter un logo' : 'Changer le logo'), onPressed: pickLogo),
                if (u.brand?.logoUrl != null) TextButton(onPressed: () => guard(context, s.removeLogo), child: const Text('Retirer')),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Nom de ton activité', hintText: 'Ex. Fit by Sara', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          const Text('Couleur', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in brandColors)
              Semantics(
                button: true,
                label: 'Couleur ${CoachBrand.colorHex(c)}',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => color = c == brandColors.first ? null : c),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(width: 3, color: (color ?? brandColors.first) == c ? Theme.of(context).colorScheme.onSurface : Colors.transparent),
                    ),
                    child: (color ?? brandColors.first) == c ? Icon(Icons.check, size: 18, color: ThemeData.estimateBrightnessForColor(Color(c)) == Brightness.dark ? Colors.white : navyDeep) : null,
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      await guard(context, () => s.saveBrand(name: name.text, color: color), success: 'Ta marque est enregistrée');
                      if (mounted) setState(() => busy = false);
                    },
              child: const Text('Enregistrer ma marque'),
            ),
          ),
        ]),
      ),
    );
  }
}

String planLabel(String plan) => switch (plan) {
      'essai' => 'Essai gratuit',
      'fondateur' => 'Fondateur',
      'solo' => 'Solo',
      'pro' => 'Pro',
      _ => plan,
    };

/// Libellé et couleur de l'état d'un abonnement.
(String, Color) accessLabel(CoachSubscription sub) => switch (sub.access) {
      'essai' => ('Essai${sub.daysLeft == null ? '' : ' : ${sub.daysLeft} j restants'}', waterColor),
      'actif' => ('Actif${sub.paidUntil == null ? '' : ' jusqu\'au ${frShortDate(sub.paidUntil!)}'}', stepsColor),
      'essai_termine' => ('Essai terminé', accent),
      'expire' => ('Abonnement expiré', accent),
      'suspendu' => ('Suspendu', Colors.red),
      _ => (sub.access, Colors.grey),
    };

String frShortDate(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class SubscriptionCard extends StatefulWidget {
  const SubscriptionCard({super.key, required this.sub});
  final CoachSubscription sub;
  @override
  State<SubscriptionCard> createState() => _SubscriptionCardState();
}

class _SubscriptionCardState extends State<SubscriptionCard> {
  /// Moyens de paiement de l'abonnement Coach212 (null tant que non chargés ou si l'API ne répond pas).
  Map<String, dynamic>? pay;
  String plan = 'solo';
  int months = 1;
  bool opened = false;

  @override
  void initState() {
    super.initState();
    if (widget.sub.plan == 'pro') plan = 'pro';
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    try {
      final p = await AppScope.of(context).api.coachPlanPay();
      if (mounted) setState(() => pay = p);
    } catch (_) {}
  }

  num priceOf(String id) => ((pay?['plans'] as List?) ?? []).cast<Map>().firstWhere((p) => p['id'] == id, orElse: () => {'price': 0})['price'] as num;

  String fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  Future<void> checkout(String provider) async {
    final s = AppScope.of(context);
    await guard(context, () async {
      final url = await s.api.coachPlanCheckout(plan: plan, months: months, provider: provider);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (mounted) setState(() => opened = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final sub = widget.sub;
    final (label, color) = accessLabel(sub);
    final p = pay;
    final cards = p != null && (p['stripe'] == true || p['cmi'] == true);
    final total = priceOf(plan) * months;
    final history = ((p?['history'] as List?) ?? []).cast<Map<String, dynamic>>();
    final muted = Theme.of(context).textTheme.bodySmall;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(Icons.workspace_premium, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Formule ${planLabel(sub.plan)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Pill(label, color: color),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (!cards)
            Text(
              sub.canInvite
                  ? 'Le paiement en ligne de l\'abonnement arrive bientôt. En attendant, contacte Coach212 pour passer à une formule payante.'
                  : 'Tes clients actuels gardent leur accès, mais tu ne peux plus inviter de nouveaux clients. Contacte Coach212 pour réactiver ton compte.',
              style: muted,
            )
          else ...[
            Text(sub.access == 'actif' && sub.plan != 'essai' ? 'Prolonger mon abonnement' : 'Passer à une formule payante', style: const TextStyle(fontWeight: FontWeight.w700)),
            if (p['testOnly'] == true) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Mode test : utilise une carte de test, aucun vrai débit.', style: muted?.copyWith(color: accent))),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'solo', label: Text('Solo · ${fmt(priceOf('solo'))} MAD')),
                ButtonSegment(value: 'pro', label: Text('Pro · ${fmt(priceOf('pro'))} MAD')),
              ],
              selected: {plan},
              onSelectionChanged: (v) => setState(() => plan = v.first),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [ButtonSegment(value: 1, label: Text('1 mois')), ButtonSegment(value: 12, label: Text('12 mois'))],
              selected: {months},
              onSelectionChanged: (v) => setState(() => months = v.first),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (p['cmi'] == true)
                FilledButton.icon(
                  icon: const Icon(Icons.credit_card),
                  label: Text(p['stripe'] == true ? 'Carte marocaine · ${fmt(total)} MAD' : 'Payer ${fmt(total)} MAD par carte'),
                  onPressed: () => checkout('cmi'),
                ),
              if (p['stripe'] == true)
                (p['cmi'] == true ? OutlinedButton.icon : FilledButton.icon)(
                  icon: const Icon(Icons.credit_card),
                  label: Text(p['cmi'] == true ? 'Carte internationale · ${fmt(total)} MAD' : 'Payer ${fmt(total)} MAD par carte'),
                  onPressed: () => checkout('stripe'),
                ),
            ]),
            if (opened) ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: Text('Paiement terminé ? Ton abonnement se met à jour en quelques secondes.', style: muted)),
                TextButton(
                  onPressed: () => guard(context, () async {
                    await AppScope.of(context).reloadMe();
                    await load();
                  }),
                  child: const Text('Actualiser'),
                ),
              ]),
            ],
            if (history.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Derniers paiements', style: Theme.of(context).textTheme.titleSmall),
              for (final h in history.take(3))
                Text('${frShortDate((h['paidAt'] as String? ?? '').split(' ').first)} · ${planLabel(h['plan'] as String)} ${h['months']} mois · ${fmt(h['amount'] as num)} ${h['currency']}', style: muted),
            ],
          ],
        ]),
      ),
    );
  }
}

/// Bandeau en haut de l'espace coach : fin d'essai proche ou invitations bloquées.
class SubscriptionBanner extends StatelessWidget {
  const SubscriptionBanner({super.key, required this.sub});
  final CoachSubscription sub;

  @override
  Widget build(BuildContext context) {
    final soon = sub.access == 'essai' && (sub.daysLeft ?? 99) <= 5;
    if (sub.canInvite && !soon) return const SizedBox.shrink();
    final text = sub.canInvite
        ? 'Ton essai gratuit se termine dans ${sub.daysLeft} jour${sub.daysLeft == 1 ? '' : 's'}.'
        : '${accessLabel(sub).$1} : tu ne peux plus inviter de nouveaux clients.';
    return MaterialBanner(
      backgroundColor: accent.withValues(alpha: 0.12),
      leading: const Icon(Icons.workspace_premium, color: accent),
      content: Text(text),
      actions: const [SizedBox.shrink()],
    );
  }
}
