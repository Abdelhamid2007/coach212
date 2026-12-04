import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/home_widget.dart';
import '../../services/session.dart';
import '../account_deletion.dart';
import '../ai_coach_card.dart' show aiColor;
import '../common.dart';
import '../settings_screen.dart';
import 'ai_chat_screen.dart';
import 'ai_plan_screen.dart';
import 'meals_tab.dart';
import 'offline_banner.dart';
import 'progress_tab.dart';
import 'subscription_screen.dart';
import 'today_tab.dart';
import 'training_tab.dart';
import 'week_bravo.dart';
import '../../services/sounds.dart';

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
    // Toucher une ligne du widget d'écran d'accueil ouvre l'onglet correspondant, sur aujourd'hui.
    final asked = HomeWidgetBridge.instance.openTab.value;
    if (asked != null) {
      tab = asked.clamp(0, 4);
      HomeWidgetBridge.instance.openTab.value = null;
    }
    HomeWidgetBridge.instance.openTab.addListener(_openFromWidget);
    HomeWidgetBridge.instance.takeLaunchTab().then((t) {
      if (t != null) HomeWidgetBridge.instance.openTab.value = t;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppScope.of(context).startHealthAutoSync();
      // Semaine passée réussie : Bravo puis invitation des amis (une fois par semaine).
      if (!widget.client.aiExpired) maybeShowWeekBravo(context, widget.client);
    });
  }

  @override
  void dispose() {
    HomeWidgetBridge.instance.openTab.removeListener(_openFromWidget);
    super.dispose();
  }

  void _openFromWidget() {
    final t = HomeWidgetBridge.instance.openTab.value;
    if (t == null || !mounted) return;
    HomeWidgetBridge.instance.openTab.value = null;
    setState(() {
      tab = t.clamp(0, 4);
      date = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.client,
        // Essai fini sans abonnement : écran d'abonnement à la place de l'app (données gardées).
        builder: (context, _) => widget.client.aiExpired ? AiPlanScreen(client: widget.client, blocking: true) : _home(context),
      );

  Widget _home(BuildContext context) {
    final s = AppScope.of(context);
    final c = widget.client;
    final pages = [
      TodayTab(client: c, date: date, onMessageCoach: () => setState(() => tab = 4), onOpenTab: (i) => setState(() => tab = i)),
      MealsTab(client: c, date: date),
      TrainingTab(client: c, date: date),
      ProgressTab(client: c),
      const AiChatScreen(),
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
                    const Icon(Icons.auto_awesome, color: aiColor),
                    const SizedBox(width: 10),
                    Flexible(child: Text(tr('Coach IA'), overflow: TextOverflow.ellipsis)),
                  ])
                : Text(tr('Ma progression')),
        actions: [
          const ThemeShortcut(),
          const LangShortcut(),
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
        OfflineBanner(client: c),
        const SubscriptionBanner(),
        AiTrialBanner(client: c),
        const NoticesBanner(),
        Expanded(child: ListenableBuilder(listenable: c, builder: (_, _) => pages[tab.clamp(0, pages.length - 1)])),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) {
          if (i != tab) Sounds.play(Sfx.tab);
          setState(() => tab = i);
        },
        destinations: [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: tr('Jour')),
          NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), selectedIcon: Icon(Icons.restaurant_menu), label: tr('Repas')),
          NavigationDestination(icon: Icon(Icons.fitness_center_outlined), selectedIcon: Icon(Icons.fitness_center), label: tr('Séance')),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: tr('Progrès')),
          NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: tr('Coach')),
        ],
      ),
    );
  }
}
