import 'package:material_ui/material_ui.dart';

import 'l10n/l10n.dart';

import 'services/api.dart';
import 'services/session.dart';
import 'ui/app_update.dart';
import 'ui/auth_screen.dart';
import 'ui/client/client_home.dart';
import 'ui/client/subscription_screen.dart';
import 'ui/coach/coach_home.dart';
import 'ui/common.dart';
import 'ui/lock_screen.dart';
import 'ui/onboarding.dart';
import 'ui/password_recovery.dart';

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
      child: ListenableBuilder(
        listenable: session,
        builder: (_, _) => MaterialApp(
          title: session.user?.brand?.name.isNotEmpty == true ? session.user!.brand!.name : 'Coach212',
          debugShowCheckedModeBanner: false,
          // Couleur d'accent du coach (ou du coach du client) : chaque coach a son app à ses couleurs.
          theme: buildTheme(Brightness.light, accentColor: session.accentColor),
          darkTheme: buildTheme(Brightness.dark, accentColor: session.accentColor),
          themeMode: session.themeMode,
          // Langue choisie dans Mon compte ; l'arabe passe toute l'app de droite à gauche.
          locale: Locale(appLang.name),
          supportedLocales: [for (final l in AppLang.values) Locale(l.name)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // Android affiche l'app sous la barre de navigation système (bord à bord) :
          // on réserve cet espace partout pour que le bas des écrans ne soit jamais coupé.
          builder: (context, child) => ColoredBox(
            color: session.user == null ? navyDeep : Theme.of(context).scaffoldBackgroundColor,
            child: SafeArea(top: false, left: false, right: false, child: child!),
          ),
          home: const _Root(),
        ),
      ),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = AppScope.of(context);
    if (state == AppLifecycleState.paused) {
      s.paused();
      s.stopHealthAutoSync();
    } else if (state == AppLifecycleState.resumed) {
      s.resumed();
      s.startHealthAutoSync();
      _checkUpdate();
    }
  }

  bool _offering = false;
  bool _updateChecked = false;

  /// Nouvelle version de l'APK (Android hors Play Store) : proposée à l'ouverture et au retour dans l'app.
  void _checkUpdate() {
    final s = AppScope.of(context);
    if (s.starting || s.locked || s.quickLoginOffer != null) return;
    maybeOfferUpdate(context, s.api);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.starting) return const _Splash();
    if (!_updateChecked && !s.locked && s.quickLoginOffer == null) {
      _updateChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkUpdate();
      });
    }
    final user = s.user;
    if (user == null) return const AuthScreen();
    if (s.locked) return const LockScreen();
    // Connexion par mot de passe : on propose une fois l'empreinte / le visage pour ne plus le taper.
    if (s.quickLoginOffer != null && !_offering) {
      _offering = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted) await offerQuickLogin(context);
        _offering = false;
      });
    }
    if (user.isCoach) return const CoachHome();
    // Nouveau client : il choisit le Coach IA ou un coach humain de l'annuaire.
    final client = s.client!;
    return ListenableBuilder(
      listenable: client,
      builder: (context, _) {
        if (client.loading && client.profile == null) return const _Splash();
        if (client.suspended) return SuspendedScreen(onRetry: client.load);
        if (client.error != null && client.profile == null) {
          return Scaffold(
            body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Impossible de charger tes données.\n${client.error}'), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: client.load, child: Text(tr('Réessayer'))),
              TextButton(onPressed: s.logout, child: Text(tr('Se déconnecter'))),
            ])),
          );
        }
        if (client.profile == null) return OnboardingScreen(client: client);
        return ClientHome(client: client);
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        // Même écran que le démarrage Android et le chargement du site : fond encre, logo, logotype.
        backgroundColor: inkDeep,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BrandLogo(size: 112),
            SizedBox(height: 18),
            BrandWordmark(size: 34, color: Colors.white),
            SizedBox(height: 28),
            SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: brandRed, strokeWidth: 3)),
          ]),
        ),
      );
}
