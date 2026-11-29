import 'package:material_ui/material_ui.dart';

import 'services/api.dart';
import 'services/session.dart';
import 'ui/auth_screen.dart';
import 'ui/client/client_home.dart';
import 'ui/coach/coach_home.dart';
import 'ui/common.dart';
import 'ui/onboarding.dart';

void main() {
  final session = AppSession(Api())..start();
  runApp(Coach212App(session: session));
}

class Coach212App extends StatelessWidget {
  const Coach212App({super.key, required this.session});
  final AppSession session;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      session: session,
      child: MaterialApp(
        title: 'Coach212',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const _Root(),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.starting) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final user = s.user;
    if (user == null) return const AuthScreen();
    if (user.isCoach) return const CoachHome();
    final client = s.client!;
    return ListenableBuilder(
      listenable: client,
      builder: (context, _) {
        if (client.loading && client.profile == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (client.error != null && client.profile == null) {
          return Scaffold(
            body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Impossible de charger tes données.\n${client.error}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: client.load, child: const Text('Réessayer')),
              TextButton(onPressed: s.logout, child: const Text('Se déconnecter')),
            ])),
          );
        }
        if (client.profile == null) return OnboardingScreen(client: client);
        return ClientHome(client: client);
      },
    );
  }
}
