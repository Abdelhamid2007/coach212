// Espace coach : tableau de bord des clients et bibliothèque de plats.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../common.dart';
import 'client_detail.dart';
import 'dishes_screen.dart';

class CoachHome extends StatefulWidget {
  const CoachHome({super.key});
  @override
  State<CoachHome> createState() => _CoachHomeState();
}

class _CoachHomeState extends State<CoachHome> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final wide = MediaQuery.sizeOf(context).width > 900;
    final pages = [const _ClientsPage(), const DishesScreen()];
    return Scaffold(
      appBar: AppBar(
        title: Text(tab == 0 ? 'Mes clients' : 'Mes plats'),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 8), child: Center(child: Text(s.user!.name))),
          IconButton(tooltip: 'Se déconnecter', icon: const Icon(Icons.logout), onPressed: s.logout),
        ],
      ),
      body: Row(children: [
        if (wide)
          NavigationRail(
            selectedIndex: tab,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.people), label: Text('Clients')),
              NavigationRailDestination(icon: Icon(Icons.restaurant_menu), label: Text('Plats')),
            ],
          ),
        Expanded(child: pages[tab]),
      ]),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.people), label: 'Clients'),
                NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Plats'),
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future = AppScope.of(context).api.clients();
  }

  void refresh() => setState(() => future = AppScope.of(context).api.clients());

  int? daysSince(String? date) => date == null ? null : DateTime.now().difference(DateTime.parse(date)).inDays;

  List<String> alerts(Map<String, dynamic> c) {
    final out = <String>[];
    if (c['profile'] == null) out.add('Formulaire d\'accueil non rempli');
    final log = daysSince(c['lastLog'] as String?);
    if (c['profile'] != null && (log == null || log >= 3)) out.add(log == null ? 'Aucun journal' : 'Pas de journal depuis $log j');
    final ck = daysSince(c['lastCheckin'] as String?);
    if (c['profile'] != null && (ck == null || ck > 7)) out.add(ck == null ? 'Aucun bilan' : 'Bilan en retard ($ck j)');
    if ((c['unread'] as num? ?? 0) > 0) out.add('${c['unread']} message(s) non lu(s)');
    return out;
  }

  Future<void> invite() async {
    await guard(context, () async {
      final code = await AppScope.of(context).api.newInvite();
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Code d\'invitation'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SelectableText(code, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 4)),
            const SizedBox(height: 8),
            const Text('Envoie ce code à ton client. Il le saisit en créant son compte (« Je suis client »). Chaque code ne sert qu\'une fois.'),
          ]),
          actions: [
            TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: code)), child: const Text('Copier')),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('${snap.error}'), TextButton(onPressed: refresh, child: const Text('Réessayer'))]));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        final withAlerts = all.where((c) => alerts(c).isNotEmpty).length;
        final shown = filter == 'alertes' ? all.where((c) => alerts(c).isNotEmpty).toList() : all;
        return RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              ChoiceChip(label: Text('Tous (${all.length})'), selected: filter == 'tous', onSelected: (_) => setState(() => filter = 'tous')),
              ChoiceChip(label: Text('À suivre ($withAlerts)'), selected: filter == 'alertes', onSelected: (_) => setState(() => filter = 'alertes')),
              FilledButton.icon(onPressed: invite, icon: const Icon(Icons.person_add), label: const Text('Inviter un client')),
            ]),
            const SizedBox(height: 12),
            if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Aucun client pour le moment. Crée un code d\'invitation.')),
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
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text((c['name'] as String).isEmpty ? '?' : (c['name'] as String)[0].toUpperCase())),
        title: Text(c['name'] as String),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text([
            if (profile != null) profile.goal.label,
            if (weight != null) '$weight kg',
            if (profile != null && profile.conditions.isNotEmpty) '${profile.conditions.length} condition(s) de santé',
            if (profile != null && profile.allergies.isNotEmpty) '${profile.allergies.length} allergie(s)',
          ].join(' · ')),
          if (a.isNotEmpty) Text(a.join(' · '), style: const TextStyle(color: Colors.deepOrange)),
        ]),
        trailing: (c['unread'] as num? ?? 0) > 0 ? Badge(label: Text('${c['unread']}'), child: const Icon(Icons.chat)) : const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClientDetail(clientId: c['id'] as String, name: c['name'] as String)));
          refresh();
        },
      ),
    );
  }
}
