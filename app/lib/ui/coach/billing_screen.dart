// Espace coach : abonnements des clients, formules, paiements à confirmer et relances.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/billing_api.dart';
import '../client/subscription_screen.dart' show subStateColor;
import '../common.dart';
import 'coach_home.dart' show whatsappUrl;
import 'cmi_card.dart';
import 'stripe_card.dart';

String _day(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  return d == null ? '' : frDate(d, weekday: false);
}

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});
  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  late Future<Map<String, dynamic>> future;
  String filter = 'tous';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = AppScope.of(context).api.billingOverview();
  }

  void refresh() => setState(() {
    future = AppScope.of(context).api.billingOverview();
  });

  Future<void> run(Future<void> Function() action, {String? success}) async {
    await guard(context, () async {
      await action();
      refresh();
    }, success: success);
  }

  // ----- Formules -----
  Future<void> editPlan([Map<String, dynamic>? plan]) async {
    final name = TextEditingController(text: plan?['name'] as String? ?? '');
    final price = TextEditingController(text: plan == null ? '' : '${plan['price']}'.replaceAll(RegExp(r'\.0$'), ''));
    final desc = TextEditingController(text: plan?['description'] as String? ?? '');
    var months = (plan?['months'] as num?)?.toInt() ?? 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(plan == null ? 'Nouvelle formule' : 'Modifier la formule'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nom', hintText: 'Ex. Suivi complet'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Prix', suffixText: 'DH'),
                  ),
                  const SizedBox(height: 12),
                  const Text('Durée payée à chaque fois'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in [1, 3, 6, 12]) ChoiceChip(label: Text(m == 1 ? '1 mois' : '$m mois'), selected: months == m, onSelected: (_) => set(() => months = m)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: desc,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Ce qui est inclus (facultatif)'),
                  ),
                  if (plan != null) ...[
                    const SizedBox(height: 8),
                    Text('Les clients déjà abonnés gardent leur prix actuel.', style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final p = num.tryParse(price.text.replaceAll(',', '.').replaceAll(' ', ''));
    if (name.text.trim().isEmpty || p == null) return toast(context, 'Nom et prix requis');
    final api = AppScope.of(context).api;
    await run(
      () => plan == null
          ? api.createBillingPlan(name: name.text.trim(), price: p, months: months, description: desc.text.trim())
          : api.updateBillingPlan(plan['id'] as String, name: name.text.trim(), price: p, months: months, description: desc.text.trim()),
      success: 'Formule enregistrée',
    );
  }

  // ----- Réglages -----
  Future<void> editSettings(Map<String, dynamic> s) async {
    final instructions = TextEditingController(text: s['instructions'] as String? ?? '');
    var grace = (s['graceDays'] as num?)?.toInt() ?? 3;
    var reminders = s['remindersEnabled'] != false;
    var autoSuspend = s['autoSuspend'] != false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Réglages des paiements'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: instructions,
                    maxLines: 5,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Comment te payer',
                      hintText: 'Ex. Virement : RIB 000 000 0000000000000000 00 (Nom Prénom)\nCashplus / Wafacash au 06…\nEspèces à la salle',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Tolérance après l\'échéance : $grace jour${grace > 1 ? 's' : ''}'),
                  Slider(value: grace.toDouble(), min: 0, max: 15, divisions: 15, label: '$grace j', onChanged: (v) => set(() => grace = v.round())),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Relances automatiques'),
                    subtitle: const Text('3 jours avant, le jour de l\'échéance et à la coupure, dans la messagerie'),
                    value: reminders,
                    onChanged: (v) => set(() => reminders = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Couper l\'accès en cas d\'impayé'),
                    subtitle: const Text('Après la tolérance. Le client garde la messagerie et son abonnement.'),
                    value: autoSuspend,
                    onChanged: (v) => set(() => autoSuspend = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final api = AppScope.of(context).api;
    await run(
      () => api.saveBillingSettings({'instructions': instructions.text.trim(), 'graceDays': grace, 'remindersEnabled': reminders, 'autoSuspend': autoSuspend}),
      success: 'Réglages enregistrés',
    );
  }

  // ----- Abonnement d'un client -----
  Future<void> assignPlan(Map<String, dynamic> client, List<Map<String, dynamic>> plans) async {
    if (plans.isEmpty) {
      toast(context, 'Crée d\'abord une formule');
      return editPlan();
    }
    final sub = client['subscription'] as Map<String, dynamic>?;
    String planId = (sub?['planId'] as String?) ?? plans.first['id'] as String;
    if (!plans.any((p) => p['id'] == planId)) planId = plans.first['id'] as String;
    final price = TextEditingController(text: sub == null ? '' : '${sub['price']}'.replaceAll(RegExp(r'\.0$'), ''));
    var start = DateTime.tryParse(sub?['startDate'] as String? ?? '') ?? DateTime.now();
    var alreadyPaid = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Abonnement de ${(client['name'] as String).split(' ').first}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final p in plans)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(planId == p['id'] ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: Theme.of(ctx).colorScheme.primary),
                      onTap: () => set(() {
                        planId = p['id'] as String;
                        price.text = '';
                      }),
                      title: Text(p['name'] as String),
                      subtitle: Text('${money(p['price'] as num)} / ${periodLabel((p['months'] as num).toInt())}'),
                    ),
                  TextField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Prix personnalisé (facultatif)', suffixText: 'DH', helperText: 'Vide = prix de la formule'),
                  ),
                  if (sub == null) ...[
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event),
                      title: const Text('Début de l\'abonnement'),
                      subtitle: Text(frDate(start)),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: ctx,
                          initialDate: start,
                          firstDate: DateTime.now().subtract(const Duration(days: 365)),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (d != null) set(() => start = d);
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: alreadyPaid,
                      onChanged: (v) => set(() => alreadyPaid = v ?? false),
                      title: const Text('Le client a déjà payé la première période'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final api = AppScope.of(context).api;
    final custom = num.tryParse(price.text.replaceAll(',', '.').replaceAll(' ', ''));
    final cid = client['id'] as String;
    await run(() async {
      await api.setSubscription(cid, {'planId': planId, 'price': ?custom, if (sub == null) 'startDate': isoDate(start)});
      if (sub == null && alreadyPaid) await api.recordPayment(cid, method: 'especes', note: 'Première période');
    }, success: 'Abonnement enregistré');
  }

  Future<void> markPaid(Map<String, dynamic> client) async {
    final sub = client['subscription'] as Map<String, dynamic>;
    var method = 'virement';
    var months = (sub['months'] as num).toInt();
    final unit = (sub['price'] as num) / months;
    final amount = TextEditingController(text: _num(sub['price'] as num));
    final ref = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Paiement de ${(client['name'] as String).split(' ').first}'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in ['virement', 'especes', 'cheque', 'autre']) ChoiceChip(label: Text(paymentMethodLabels[m]!), selected: method == m, onSelected: (_) => set(() => method = m)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Durée payée'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in {months, 1, 3, 6, 12}.toList()..sort())
                        ChoiceChip(
                          label: Text('$m mois'),
                          selected: months == m,
                          onSelected: (_) => set(() {
                            months = m;
                            amount.text = _num(unit * m);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Montant reçu', suffixText: 'DH'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: ref,
                    decoration: const InputDecoration(labelText: 'Référence (facultatif)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Marquer payé')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final api = AppScope.of(context).api;
    final a = num.tryParse(amount.text.replaceAll(',', '.').replaceAll(' ', ''));
    await guard(context, () async {
      final r = await api.recordPayment(client['id'] as String, method: method, months: months, amount: a, reference: ref.text.trim().isEmpty ? null : ref.text.trim());
      refresh();
      if (mounted) toast(context, 'Payé jusqu\'au ${_day(r['periodEnd'] as String?)}');
    });
  }

  Future<void> remind(Map<String, dynamic> client) async {
    final api = AppScope.of(context).api;
    await guard(context, () async {
      final msg = await api.remindClient(client['id'] as String);
      if (!mounted) return;
      final phone = (client['phone'] as String? ?? '').replaceAll(RegExp(r'[^\d]'), '');
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Relance envoyée'),
          content: SizedBox(width: 400, child: SingleChildScrollView(child: Text('Le message est dans la conversation de l\'app :\n\n$msg'))),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: msg)),
              child: const Text('Copier'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.chat),
              label: const Text('Aussi sur WhatsApp'),
              onPressed: () => launchUrl(whatsappUrl(phone, msg), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
      );
    });
  }

  Future<void> history(Map<String, dynamic> client) async {
    final api = AppScope.of(context).api;
    final cid = client['id'] as String;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.7,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: api.clientPayments(cid),
          builder: (ctx, snap) {
            if (snap.hasError) return Center(child: Text('${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!;
            final lastPaid = list.where((p) => p['status'] == 'paid').firstOrNull;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text('Paiements de ${client['name']}', style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Aucun paiement pour le moment.', textAlign: TextAlign.center),
                  ),
                for (final p in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      switch (p['status']) {
                        'paid' => Icons.check_circle,
                        'pending' => Icons.hourglass_top,
                        _ => Icons.cancel,
                      },
                      color: switch (p['status']) {
                        'paid' => stepsColor,
                        'pending' => waterColor,
                        _ => Colors.grey,
                      },
                    ),
                    title: Text('${money(p['amount'] as num)} · ${paymentMethodLabels[p['method']] ?? p['method']}'),
                    subtitle: Text(
                      [
                        switch (p['status']) {
                          'paid' => 'Du ${_day(p['periodStart'] as String?)} au ${_day(p['periodEnd'] as String?)}',
                          'pending' => 'À confirmer',
                          'rejected' => 'Refusé',
                          _ => 'Annulé',
                        },
                        if ((p['reference'] as String? ?? '').isNotEmpty) 'Réf. ${p['reference']}',
                      ].join(' · '),
                    ),
                    trailing: p == lastPaid
                        ? TextButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await run(() => api.cancelPayment(p['id'] as String), success: 'Paiement annulé');
                            },
                            child: const Text('Annuler'),
                          )
                        : null,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> clientActions(Map<String, dynamic> client, List<Map<String, dynamic>> plans) async {
    final sub = client['subscription'] as Map<String, dynamic>?;
    if (sub == null) return assignPlan(client, plans);
    final api = AppScope.of(context).api;
    final cid = client['id'] as String;
    final suspendedByCoach = sub['status'] == 'suspended';
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const IconBadge(Icons.payments, color: stepsColor),
              title: const Text('Marquer un paiement reçu'),
              onTap: () => Navigator.pop(ctx, 'paid'),
            ),
            ListTile(
              leading: const IconBadge(Icons.notifications_active, color: accent),
              title: const Text('Relancer le client'),
              onTap: () => Navigator.pop(ctx, 'remind'),
            ),
            ListTile(leading: const IconBadge(Icons.receipt_long), title: const Text('Historique des paiements'), onTap: () => Navigator.pop(ctx, 'history')),
            ListTile(leading: const IconBadge(Icons.swap_horiz), title: const Text('Changer de formule ou de prix'), onTap: () => Navigator.pop(ctx, 'plan')),
            ListTile(
              leading: IconBadge(suspendedByCoach ? Icons.lock_open : Icons.block, color: suspendedByCoach ? stepsColor : Colors.redAccent),
              title: Text(suspendedByCoach ? 'Réactiver l\'accès' : 'Suspendre l\'accès maintenant'),
              onTap: () => Navigator.pop(ctx, 'toggle'),
            ),
            ListTile(
              leading: const IconBadge(Icons.card_giftcard, color: Colors.blueGrey),
              title: const Text('Retirer l\'abonnement (accès libre)'),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'paid':
        return markPaid(client);
      case 'remind':
        return remind(client);
      case 'history':
        return history(client);
      case 'plan':
        return assignPlan(client, plans);
      case 'toggle':
        return run(() => api.setSubscription(cid, {'status': suspendedByCoach ? 'active' : 'suspended'}), success: suspendedByCoach ? 'Accès réactivé' : 'Accès suspendu');
      case 'remove':
        return run(() => api.removeSubscription(cid), success: 'Abonnement retiré : accès libre');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snap.error}'),
                TextButton(onPressed: refresh, child: const Text('Réessayer')),
              ],
            ),
          );
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final d = snap.data!;
        final totals = d['totals'] as Map<String, dynamic>;
        final settings = d['settings'] as Map<String, dynamic>;
        final plans = (d['plans'] as List).cast<Map<String, dynamic>>();
        final clients = (d['clients'] as List).cast<Map<String, dynamic>>();
        final pending = [
          for (final c in clients)
            for (final p in (c['pending'] as List).cast<Map<String, dynamic>>()) (client: c, payment: p),
        ];
        int rank(Map<String, dynamic> c) => switch ((c['subscription'] as Map?)?['state']) {
          'overdue' => 0,
          'suspended' => 1,
          'grace' => 2,
          'due_soon' => 3,
          'active' => 4,
          _ => 5,
        };
        final late = clients.where((c) => rank(c) <= 3).toList()..sort((a, b) => rank(a) - rank(b));
        final shown = filter == 'retard' ? late : (filter == 'libre' ? clients.where((c) => c['subscription'] == null).toList() : ([...clients]..sort((a, b) => rank(a) - rank(b))));
        final cs = Theme.of(context).colorScheme;
        return RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Row(
                children: [
                  _Tile(icon: Icons.trending_up, label: 'Revenu mensuel', value: money(totals['monthlyRevenue'] as num), gradient: true),
                  const SizedBox(width: 10),
                  _Tile(icon: Icons.savings, label: 'Encaissé ce mois', value: money(totals['collectedThisMonth'] as num), color: stepsColor),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Tile(icon: Icons.warning_amber_rounded, label: 'En retard', value: '${totals['late']}', color: accent),
                  const SizedBox(width: 10),
                  _Tile(icon: Icons.block, label: 'Accès coupé', value: '${totals['suspended']}', color: Colors.redAccent),
                ],
              ),
              const CmiCard(),
              const StripeConnectCard(),
              if (pending.isNotEmpty) ...[
                const SectionTitle('Paiements à confirmer'),
                for (final x in pending)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(name: x.client['name'] as String, url: x.client['avatarUrl'] as String?, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(x.client['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                                    Text(
                                      [
                                        '${money(x.payment['amount'] as num)} · ${paymentMethodLabels[x.payment['method']] ?? x.payment['method']}',
                                        if ((x.payment['reference'] as String? ?? '').isNotEmpty) 'Réf. ${x.payment['reference']}',
                                      ].join(' · '),
                                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if ((x.payment['note'] as String? ?? '').isNotEmpty) ...[const SizedBox(height: 6), Text('« ${x.payment['note']} »', style: const TextStyle(fontStyle: FontStyle.italic))],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () => run(() => AppScope.of(context).api.confirmPayment(x.payment['id'] as String), success: 'Paiement confirmé, accès prolongé'),
                                icon: const Icon(Icons.check),
                                label: const Text('Reçu'),
                              ),
                              OutlinedButton(
                                onPressed: () => run(() => AppScope.of(context).api.rejectPayment(x.payment['id'] as String), success: 'Le client est prévenu'),
                                child: const Text('Pas reçu'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              SectionTitle(
                'Clients',
                trailing: IconButton(tooltip: 'Réglages des paiements', icon: const Icon(Icons.settings), onPressed: () => editSettings(settings)),
              ),
              if ((settings['instructions'] as String? ?? '').isEmpty)
                Card(
                  color: accent.withValues(alpha: 0.12),
                  child: ListTile(
                    leading: const Icon(Icons.info_outline, color: accent),
                    title: const Text('Indique comment te payer'),
                    subtitle: const Text('RIB, Cashplus, espèces… Ces infos sont montrées au client et dans les relances.'),
                    onTap: () => editSettings(settings),
                  ),
                ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: Text('Tous (${clients.length})'), selected: filter == 'tous', onSelected: (_) => setState(() => filter = 'tous')),
                  ChoiceChip(label: Text('À relancer (${late.length})'), selected: filter == 'retard', onSelected: (_) => setState(() => filter = 'retard')),
                  ChoiceChip(label: const Text('Sans abonnement'), selected: filter == 'libre', onSelected: (_) => setState(() => filter = 'libre')),
                ],
              ),
              const SizedBox(height: 8),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Aucun client ici.', textAlign: TextAlign.center),
                ),
              for (final c in shown) _clientTile(c, plans),
              SectionTitle(
                'Formules',
                trailing: TextButton.icon(onPressed: () => editPlan(), icon: const Icon(Icons.add), label: const Text('Ajouter')),
              ),
              if (plans.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.lightbulb_outline),
                    title: Text('Crée ta première formule'),
                    subtitle: Text('Ex. « Suivi complet », 400 DH par mois. Tu l\'attribues ensuite à chaque client.'),
                  ),
                ),
              for (final p in plans)
                Card(
                  child: ListTile(
                    leading: const IconBadge(Icons.workspace_premium, color: electric),
                    title: Text(p['name'] as String),
                    subtitle: Text(
                      ['${money(p['price'] as num)} / ${periodLabel((p['months'] as num).toInt())}', if ((p['description'] as String? ?? '').isNotEmpty) p['description'] as String].join('\n'),
                    ),
                    onTap: () => editPlan(p),
                    trailing: IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => run(() => AppScope.of(context).api.deleteBillingPlan(p['id'] as String), success: 'Formule retirée'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _clientTile(Map<String, dynamic> c, List<Map<String, dynamic>> plans) {
    final sub = c['subscription'] as Map<String, dynamic>?;
    final state = sub?['state'] as String? ?? 'none';
    final color = subStateColor(state);
    final days = (sub?['daysLeft'] as num?)?.toInt();
    final detail = sub == null
        ? 'Aucun abonnement : toucher pour en ajouter un'
        : '${sub['planName']} · ${money(sub['price'] as num)} / ${periodLabel((sub['months'] as num).toInt())}\n'
              '${days != null && days >= 0 ? 'Payé jusqu\'au ${_day(sub['paidUntil'] as String?)}' : 'Échéance dépassée depuis le ${_day(sub['paidUntil'] as String?)}'}';
    return Card(
      child: ListTile(
        onTap: () => clientActions(c, plans),
        leading: UserAvatar(name: c['name'] as String, url: c['avatarUrl'] as String?, size: 44),
        title: Row(
          children: [
            Expanded(
              child: Text(
                c['name'] as String,
                style: const TextStyle(fontWeight: FontWeight.w800),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Pill(sub?['suspended'] == true ? 'Accès coupé' : subStateLabels[state] ?? state, color: color),
          ],
        ),
        subtitle: Text(detail),
        isThreeLine: sub != null,
        trailing: sub == null ? const Icon(Icons.add_circle_outline) : const Icon(Icons.more_vert),
      ),
    );
  }
}

String _num(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.value, this.color, this.gradient = false});
  final IconData icon;
  final String label;
  final String value;
  final Color? color;
  final bool gradient;
  @override
  Widget build(BuildContext context) {
    final fg = gradient ? electric : (color ?? brand);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: gradient ? brandGradient : null,
          color: gradient ? null : Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(20),
          border: gradient ? null : Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: gradient ? Colors.white : null),
              ),
            ),
            Text(label, style: TextStyle(fontSize: 12, color: gradient ? Colors.white70 : Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
