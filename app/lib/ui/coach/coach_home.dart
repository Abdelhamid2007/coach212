// Espace coach : tableau de bord des clients, bibliothèque de plats et modèles.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../admin/admin_screen.dart';
import '../account_deletion.dart';
import '../common.dart';
import '../password_recovery.dart';
import 'brand_cards.dart';
import '../settings_screen.dart';
import 'billing_screen.dart';
import 'client_detail.dart';
import 'dishes_screen.dart';
import 'sales_page.dart';
import 'risk_board.dart';
import 'templates_screen.dart';
import '../../services/sounds.dart';

class CoachHome extends StatefulWidget {
  const CoachHome({super.key});
  @override
  State<CoachHome> createState() => _CoachHomeState();
}

class _CoachHomeState extends State<CoachHome> {
  int tab = 0;
  int newLeads = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Pastille « Ma page » : demandes d'inscription en attente.
    AppScope.of(context).api.leads().then((l) => _setLeads(l.where((x) => x['status'] == 'new').length), onError: (_) {});
  }

  void _setLeads(int n) {
    if (mounted && n != newLeads) setState(() => newLeads = n);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width > 900;
    final pages = [const _ClientsPage(), const DishesScreen(), const TemplatesScreen(), SalesPageTab(onLeadsChanged: _setLeads), const BillingScreen()];
    Widget pageIcon(IconData i) => Badge(isLabelVisible: newLeads > 0, label: Text('$newLeads'), child: Icon(i));
    return Scaffold(
      appBar: AppBar(
        title: Text(['Mes clients', tr('Mes plats'), tr('Mes modèles'), tr('Ma page'), 'Abonnements'][tab]),
        actions: [
          if (s.user!.isAdmin)
            IconButton(
              tooltip: tr('Tableau de bord Coach212'),
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen())),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Tooltip(message: tr('Mon compte'), child: UserAvatar(name: s.user!.name, url: s.user!.avatarUrl, size: 36)),
            ),
          ),
        ],
      ),
      body: Row(children: [
        if (wide)
          NavigationRail(
            selectedIndex: tab,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) {
              if (i != tab) Sounds.play(Sfx.tab);
              setState(() => tab = i);
            },
            destinations: [
              NavigationRailDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: Text(tr('Clients'))),
              NavigationRailDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: Text(tr('Plats'))),
              NavigationRailDestination(icon: Icon(Icons.library_books_outlined), selectedIcon: Icon(Icons.library_books), label: Text(tr('Modèles'))),
              NavigationRailDestination(icon: pageIcon(Icons.storefront_outlined), selectedIcon: pageIcon(Icons.storefront), label: Text(tr('Ma page'))),
              NavigationRailDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: Text(tr('Paiements'))),
            ],
          ),
        Expanded(
          child: Column(children: [
            if (s.user!.subscription != null) SubscriptionBanner(sub: s.user!.subscription!),
            Expanded(child: pages[tab]),
          ]),
        ),
      ]),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) {
              if (i != tab) Sounds.play(Sfx.tab);
              setState(() => tab = i);
            },
              destinations: [
                NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: tr('Clients')),
                NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: tr('Plats')),
                NavigationDestination(icon: Icon(Icons.library_books_outlined), selectedIcon: Icon(Icons.library_books), label: tr('Modèles')),
                NavigationDestination(icon: pageIcon(Icons.storefront_outlined), selectedIcon: pageIcon(Icons.storefront), label: tr('Ma page')),
                NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: tr('Paiements')),
              ],
            ),
    );
  }
}

class _ClientsPage extends StatefulWidget {
  const _ClientsPage();
  @override
  State<_ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<_ClientsPage> {
  late Future<List<Map<String, dynamic>>> future;
  String filter = 'tous';
  String query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = AppScope.of(context).api.clients();
  }

  void refresh() => setState(() => future = AppScope.of(context).api.clients());

  int? daysSince(String? date) => date == null ? null : DateTime.now().difference(DateTime.parse(date)).inDays;

  List<String> alerts(Map<String, dynamic> c) {
    final out = <String>[];
    final al = c['alert'] as Map?;
    if (al != null) out.add('${al['urgent'] == true ? '🚨' : '🩺'} ${al['summary'] ?? 'Pas en forme'}');
    if (c['profile'] == null) out.add(tr('Formulaire d\'accueil non rempli'));
    final log = daysSince(c['lastLog'] as String?);
    if (c['profile'] != null && (log == null || log >= 3)) out.add(log == null ? tr('Aucun journal') : tr('Pas de journal depuis $log j'));
    final ck = daysSince(c['lastCheckin'] as String?);
    if (c['profile'] != null && (ck == null || ck > 7)) out.add(ck == null ? tr('Aucun bilan') : tr('Bilan en retard ($ck j)'));
    if ((c['unread'] as num? ?? 0) > 0) out.add(tr('${c['unread']} message(s) non lu(s)'));
    return out;
  }

  Future<void> openClient(Map<String, dynamic> c, {int tab = 0}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ClientDetail(clientId: c['id'] as String, name: c['name'] as String, avatarUrl: c['avatarUrl'] as String?, initialTab: tab),
    ));
    refresh();
  }

  /// Le coach marque l'alerte comme traitée, avec une réponse rapide facultative.
  Future<void> handle(Map<String, dynamic> c) async {
    final alert = c['alert'] as Map;
    final first = (c['name'] as String).split(' ').first;
    final reply = TextEditingController();
    final quick = [
      'Repose-toi bien $first, on met la séance en pause aujourd\'hui. Hydrate-toi et tiens-moi au courant demain.',
      tr('Merci de m\'avoir prévenu. On allège ta séance aujourd\'hui : -30 % sur les charges et une série de moins.'),
      tr('Je t\'appelle dans la journée pour voir comment tu vas.'),
      tr('Si ça ne s\'améliore pas d\'ici 48 h, consulte un médecin.'),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('Répondre à $first')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${alert['summary'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text(tr('Réponses rapides'), style: TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final q in quick)
                    ActionChip(label: Text(q, maxLines: 2, overflow: TextOverflow.ellipsis), onPressed: () => set(() => reply.text = q)),
                ]),
                const SizedBox(height: 12),
                TextField(controller: reply, maxLines: 4, minLines: 2, decoration: InputDecoration(labelText: tr('Message au client (facultatif)'))),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Envoyer et marquer traité'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () async {
      final text = reply.text.trim();
      await AppScope.of(context).api.handleAlert((alert['id'] as num).toInt(), reply: text.isEmpty ? null : text);
      refresh();
    }, success: reply.text.trim().isEmpty ? tr('Alerte traitée') : tr('Réponse envoyée à $first'));
  }

  Future<void> invite() async {
    final name = TextEditingController();
    final phone = TextEditingController(text: '+212 ');
    final form = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Inviter un client')),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: tr('Nom du client'), prefixIcon: Icon(Icons.person_outline))),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('Numéro WhatsApp'), prefixIcon: Icon(Icons.chat), helperText: tr('Ex. +212 6 12 34 56 78')),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Générer le code'))),
        ],
      ),
    );
    if (form != true || !mounted) return;
    await guard(context, () async {
      final digits = whatsappDigits(phone.text);
      final clientName = name.text.trim();
      final code = await AppScope.of(context).api.newInvite(name: clientName.isEmpty ? null : clientName, phone: digits.isEmpty ? null : '+$digits');
      if (!mounted) return;
      await showActivationCode(context, code: code, clientName: clientName, digits: digits);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('${snap.error}'), TextButton(onPressed: refresh, child: Text(tr('Réessayer')))]));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        final withAlerts = all.where((c) => alerts(c).isNotEmpty).length;
        final unread = all.fold<int>(0, (n, c) => n + ((c['unread'] as num?)?.toInt() ?? 0));
        final health = all.where((c) => c['alert'] != null).toList()
          ..sort((a, b) => ((b['alert'] as Map)['urgent'] == true ? 1 : 0) - ((a['alert'] as Map)['urgent'] == true ? 1 : 0));
        final q = query.trim().toLowerCase();
        final shown = all
            .where((c) => filter != 'alertes' || alerts(c).isNotEmpty)
            .where((c) => q.isEmpty || (c['name'] as String).toLowerCase().contains(q))
            .toList();
        final first = AppScope.of(context).user!.name.split(' ').first;
        return RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            Text(tr('Bonjour $first 👋'), style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(withAlerts == 0 ? tr('Tous tes clients sont à jour.') : (withAlerts > 1 ? tr('$withAlerts clients demandent ton attention.') : tr('1 client demande ton attention.')),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const NoticesBanner(padding: EdgeInsets.only(top: 10)),
            PasswordRequestsCard(key: ValueKey(future)),
            const SizedBox(height: 16),
            Row(children: [
              _StatTile(icon: Icons.people, label: tr('Clients'), value: '${all.length}', gradient: true),
              const SizedBox(width: 10),
              _StatTile(icon: Icons.warning_amber_rounded, label: tr('À suivre'), value: '$withAlerts', color: accent),
              const SizedBox(width: 10),
              _StatTile(icon: Icons.chat_bubble, label: tr('Non lus'), value: '$unread', color: waterColor),
            ]),
            if (health.isNotEmpty) ...[
              SectionTitle(tr('Alertes santé')),
              for (final c in health) _HealthAlertCard(client: c, onOpen: (tab) => openClient(c, tab: tab), onHandled: () => handle(c)),
            ],
            RiskBoard(clients: all, onOpen: (c, tab) => openClient(c, tab: tab)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(hintText: tr('Rechercher un client'), prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => query = v),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(onPressed: invite, icon: const Icon(Icons.person_add), label: Text(MediaQuery.sizeOf(context).width < 480 ? tr('Inviter') : tr('Inviter un client'))),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: Text(tr('Tous (${all.length})')), selected: filter == 'tous', onSelected: (_) => setState(() => filter = 'tous')),
              ChoiceChip(label: Text(tr('À suivre ($withAlerts)')), selected: filter == 'alertes', onSelected: (_) => setState(() => filter = 'alertes')),
            ]),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(children: [
                  Icon(Icons.group_add, size: 56, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 8),
                  Text(all.isEmpty ? tr('Aucun client pour le moment. Crée un code d\'invitation.') : tr('Aucun client ne correspond.'), textAlign: TextAlign.center),
                ]),
              ),
            for (final c in shown) _clientTile(c),
          ]),
        );
      },
    );
  }

  Widget _clientTile(Map<String, dynamic> c) {
    final profile = c['profile'] == null ? null : Profile.fromJson(c['profile'] as Map<String, dynamic>);
    final a = alerts(c);
    final weight = (c['lastMeasurement'] as Map?)?['weight'];
    final unread = (c['unread'] as num? ?? 0).toInt();
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openClient(c),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: UserAvatar(name: c['name'] as String, url: c['avatarUrl'] as String?, size: 52),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (weight != null) '$weight kg',
                    if (profile != null && profile.conditions.isNotEmpty) tr('${profile.conditions.length} condition(s) de santé'),
                    if (profile != null && profile.allergies.isNotEmpty) tr('${profile.allergies.length} allergie(s)'),
                  ].join(' · '),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (profile != null) Pill(profile.goal.label, icon: Icons.flag),
                  for (final x in a) Pill(x, color: Colors.deepOrange, icon: Icons.error_outline),
                  if (a.isEmpty && profile != null) Pill(tr('À jour'), color: stepsColor, icon: Icons.check_circle),
                ]),
              ]),
            ),
            Icon(Icons.chevron_right, color: cs.outline),
          ]),
        ),
      ),
    );
  }
}

class _HealthAlertCard extends StatelessWidget {
  const _HealthAlertCard({required this.client, required this.onOpen, required this.onHandled});
  final Map<String, dynamic> client;
  final void Function(int tab) onOpen;
  final VoidCallback onHandled;

  @override
  Widget build(BuildContext context) {
    final a = client['alert'] as Map;
    final urgent = a['urgent'] == true;
    final color = urgent ? Colors.redAccent : accent;
    final note = (a['note'] as String? ?? '').trim();
    final date = DateTime.tryParse(a['date'] as String? ?? '');
    final cs = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: color.withValues(alpha: 0.7), width: 1.4)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            UserAvatar(name: client['name'] as String, url: client['avatarUrl'] as String?, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(client['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(
                  '${urgent ? 'À traiter en priorité' : 'Pas en forme'}${date == null ? '' : ' · ${isoDate(date) == isoDate(DateTime.now()) ? 'aujourd\'hui' : frDate(date)}'}',
                  style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ]),
            ),
            Icon(urgent ? Icons.emergency : Icons.healing, color: color),
          ]),
          const SizedBox(height: 10),
          Text('${a['summary'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('« $note »', style: TextStyle(fontStyle: FontStyle.italic, color: cs.onSurfaceVariant)),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: onHandled, icon: const Icon(Icons.reply), label: Text(tr('Répondre'))),
            OutlinedButton.icon(onPressed: () => onOpen(4), icon: const Icon(Icons.tune), label: Text(tr('Adapter la séance'))),
            TextButton.icon(onPressed: () => onOpen(5), icon: const Icon(Icons.chat_bubble_outline), label: Text(tr('Conversation'))),
          ]),
        ]),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.label, required this.value, this.color, this.gradient = false});
  final IconData icon;
  final String label;
  final String value;
  final Color? color;
  final bool gradient;
  @override
  Widget build(BuildContext context) {
    final fg = gradient ? Colors.white : (color ?? brand);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: gradient ? brandGradient : null,
          color: gradient ? null : Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(20),
          border: gradient ? null : Border.all(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(height: 10),
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: gradient ? Colors.white : null)),
          Text(label, style: TextStyle(fontSize: 12, color: gradient ? Colors.white70 : Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

/// Code d'activation d'un nouveau client, avec le message WhatsApp prêt à envoyer.
Future<void> showActivationCode(BuildContext context, {required String code, required String clientName, required String digits}) {
  final coachName = AppScope.of(context).user!.name;
  final msg = inviteMessage(clientName: clientName, coachName: coachName, code: code);
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Code d\'activation')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        SelectableText(code, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 4)),
        const SizedBox(height: 8),
        Text(tr('${clientName.isEmpty ? 'Ton client' : clientName} crée son compte (« Je suis client »), puis entre ce code une seule fois pour activer son espace.')),
      ]),
      actions: [
        TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: msg)), child: Text(tr('Copier le message'))),
        FilledButton.icon(
          icon: const Icon(Icons.chat),
          label: Text(tr('Envoyer sur WhatsApp')),
          onPressed: () => launchUrl(whatsappUrl(digits, msg), mode: LaunchMode.externalApplication),
        ),
      ],
    ),
  );
}

/// Chiffres du numéro WhatsApp au format international (06… devient 2126…).
String whatsappDigits(String input) {
  var d = input.replaceAll(RegExp(r'[^\d]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0') && d.length == 10) d = '212${d.substring(1)}';
  return d == '212' ? '' : d;
}

String inviteMessage({required String clientName, required String coachName, required String code}) =>
    'Salut${clientName.isEmpty ? '' : ' ${clientName.split(' ').first}'} 👋\n'
    'C\'est $coachName, ton coach sur Coach212.\n\n'
    '1. Ouvre https://coach212.pages.dev (ou l\'app Android) et crée ton compte avec « Je suis client ».\n'
    '2. Entre ce code d\'activation : *$code*\n\n'
    'À très vite !';

/// Lien WhatsApp : vers le numéro s'il est connu, sinon WhatsApp choisit le contact.
Uri whatsappUrl(String digits, String message) =>
    Uri.parse('https://wa.me/${digits.isEmpty ? '' : digits}?text=${Uri.encodeComponent(message)}');
