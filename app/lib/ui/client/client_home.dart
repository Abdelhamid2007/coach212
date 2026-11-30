import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/session.dart';
import '../account_deletion.dart';
import '../common.dart';
import '../messages_screen.dart';
import '../marketplace/marketplace.dart';
import '../settings_screen.dart';
import 'meals_tab.dart';
import 'progress_tab.dart';
import 'subscription_screen.dart';
import 'today_tab.dart';
import 'training_tab.dart';

class ClientHome extends StatefulWidget {
  const ClientHome({super.key, required this.client});
  final ClientData client;
  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  int tab = 0;
  DateTime date = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).startHealthAutoSync();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = widget.client;
    final pages = [
      TodayTab(client: c, date: date, onMessageCoach: s.user!.coachId != null ? () => setState(() => tab = 4) : null),
      MealsTab(client: c, date: date),
      TrainingTab(client: c, date: date),
      ProgressTab(client: c),
      if (s.user!.coachId != null) MessagesScreen(otherId: s.user!.coachId!, otherName: s.user!.coachName ?? tr('Coach'), embedded: true),
    ];
    final today = DateTime.now();
    final isToday = isoDate(date) == isoDate(today);
    final brand = s.user!.brand;
    return Scaffold(
      appBar: AppBar(
        // Logo et nom du coach : l'app est aux couleurs de son coach.
        leading: brand == null ? null : Padding(padding: const EdgeInsets.all(10), child: Tooltip(message: brand.name, child: BrandBadge(brand: brand, size: 36))),
        titleSpacing: tab <= 2 ? 4 : null,
        title: tab <= 2
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => date = date.subtract(const Duration(days: 1)))),
                Flexible(child: Text(isToday ? tr('Aujourd\'hui') : frDate(date), overflow: TextOverflow.ellipsis)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: date.isBefore(today.add(const Duration(days: 6))) ? () => setState(() => date = date.add(const Duration(days: 1))) : null,
                ),
              ])
            : tab == 4
                ? Row(children: [
                    UserAvatar(name: s.user!.coachName ?? tr('Coach'), url: s.user!.coachAvatarUrl, size: 36),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.user!.coachName ?? tr('Mon coach'), overflow: TextOverflow.ellipsis),
                        if (brand != null && brand.name != s.user!.coachName)
                          Text(brand.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                  ])
                : Text(tr('Ma progression')),
        actions: [
          IconButton(tooltip: tr('Actualiser'), icon: const Icon(Icons.refresh), onPressed: c.load),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(client: c))),
              child: Tooltip(message: tr('Mon compte'), child: UserAvatar(name: s.user!.name, url: s.user!.avatarUrl, size: 36)),
            ),
          ),
        ],
      ),
      body: Column(children: [
        const SubscriptionBanner(),
        const NoticesBanner(),
        const CoachStatusCard(),
        Expanded(child: ListenableBuilder(listenable: c, builder: (_, _) => pages[tab.clamp(0, pages.length - 1)])),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: tr('Jour')),
          NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: tr('Repas')),
          NavigationDestination(icon: Icon(Icons.fitness_center_outlined), selectedIcon: Icon(Icons.fitness_center), label: tr('Séance')),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: tr('Progrès')),
          if (s.user!.coachId != null) NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: tr('Coach')),
        ],
      ),
    );
  }
}
