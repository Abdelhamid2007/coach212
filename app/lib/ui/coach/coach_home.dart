// Espace coach : tableau de bord des clients et bibliothèque de plats.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../common.dart';
import '../settings_screen.dart';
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
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Tooltip(message: 'Mon compte', child: UserAvatar(name: s.user!.name, url: s.user!.avatarUrl, size: 36)),
            ),
          ),
        ],
      ),
      body: Row(children: [
        if (wide)
          NavigationRail(
            selectedIndex: tab,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: Text('Clients')),
              NavigationRailDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: Text('Plats')),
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
                NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Clients'),
                NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: 'Plats'),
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
        final unread = all.fold<int>(0, (n, c) => n + ((c['unread'] as num?)?.toInt() ?? 0));
        final q = query.trim().toLowerCase();
        final shown = all
            .where((c) => filter != 'alertes' || alerts(c).isNotEmpty)
            .where((c) => q.isEmpty || (c['name'] as String).toLowerCase().contains(q))
            .toList();
        final first = AppScope.of(context).user!.name.split(' ').first;
        return RefreshIndicator(
          onRefresh: () async => refresh(),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            Text('Bonjour $first 👋', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(withAlerts == 0 ? 'Tous tes clients sont à jour.' : '$withAlerts client${withAlerts > 1 ? 's demandent' : ' demande'} ton attention.',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Row(children: [
              _StatTile(icon: Icons.people, label: 'Clients', value: '${all.length}', gradient: true),
              const SizedBox(width: 10),
              _StatTile(icon: Icons.warning_amber_rounded, label: 'À suivre', value: '$withAlerts', color: accent),
              const SizedBox(width: 10),
              _StatTile(icon: Icons.chat_bubble, label: 'Non lus', value: '$unread', color: waterColor),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(hintText: 'Rechercher un client', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => query = v),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(onPressed: invite, icon: const Icon(Icons.person_add), label: Text(MediaQuery.sizeOf(context).width < 480 ? 'Inviter' : 'Inviter un client')),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: Text('Tous (${all.length})'), selected: filter == 'tous', onSelected: (_) => setState(() => filter = 'tous')),
              ChoiceChip(label: Text('À suivre ($withAlerts)'), selected: filter == 'alertes', onSelected: (_) => setState(() => filter = 'alertes')),
            ]),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(children: [
                  Icon(Icons.group_add, size: 56, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 8),
                  Text(all.isEmpty ? 'Aucun client pour le moment. Crée un code d\'invitation.' : 'Aucun client ne correspond.', textAlign: TextAlign.center),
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
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ClientDetail(clientId: c['id'] as String, name: c['name'] as String, avatarUrl: c['avatarUrl'] as String?),
          ));
          refresh();
        },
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
                    if (profile != null && profile.conditions.isNotEmpty) '${profile.conditions.length} condition(s) de santé',
                    if (profile != null && profile.allergies.isNotEmpty) '${profile.allergies.length} allergie(s)',
                  ].join(' · '),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (profile != null) Pill(profile.goal.label, icon: Icons.flag),
                  for (final x in a) Pill(x, color: Colors.deepOrange, icon: Icons.error_outline),
                  if (a.isEmpty && profile != null) const Pill('À jour', color: stepsColor, icon: Icons.check_circle),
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
