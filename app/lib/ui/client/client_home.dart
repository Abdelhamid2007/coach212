import 'package:material_ui/material_ui.dart';

import '../../services/session.dart';
import '../common.dart';
import '../messages_screen.dart';
import '../onboarding.dart';
import 'meals_tab.dart';
import 'progress_tab.dart';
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
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = widget.client;
    final pages = [
      TodayTab(client: c, date: date),
      MealsTab(client: c, date: date),
      TrainingTab(client: c, date: date),
      ProgressTab(client: c),
      if (s.user!.coachId != null) MessagesScreen(otherId: s.user!.coachId!, otherName: s.user!.coachName ?? 'Coach', embedded: true),
    ];
    final today = DateTime.now();
    final isToday = isoDate(date) == isoDate(today);
    return Scaffold(
      appBar: AppBar(
        title: tab <= 2
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => date = date.subtract(const Duration(days: 1)))),
                Flexible(child: Text(isToday ? 'Aujourd\'hui' : frDate(date), overflow: TextOverflow.ellipsis)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: date.isBefore(today.add(const Duration(days: 6))) ? () => setState(() => date = date.add(const Duration(days: 1))) : null,
                ),
              ])
            : Text(['', '', '', 'Ma progression', 'Mon coach'][tab]),
        actions: [
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: c.load),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'profil':
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: c, editing: true)));
                case 'logout':
                  s.logout();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'profil', child: Text('Modifier mon profil')),
              PopupMenuItem(value: 'logout', child: Text('Se déconnecter')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(listenable: c, builder: (_, _) => pages[tab.clamp(0, pages.length - 1)]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.today), label: 'Jour'),
          const NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Repas'),
          const NavigationDestination(icon: Icon(Icons.fitness_center), label: 'Séance'),
          const NavigationDestination(icon: Icon(Icons.show_chart), label: 'Progrès'),
          if (s.user!.coachId != null) const NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Coach'),
        ],
      ),
    );
  }
}
