// Mon compte : photo de visage, apparence, connexion par empreinte / visage, synchro santé.
import 'package:coach212/l10n/l10n.dart';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/daily.dart';
import '../services/session.dart';
import '../services/sounds.dart';
import '../services/app_update.dart';
import 'account_deletion.dart';
import 'app_update.dart';
import 'admin/owner_dashboard.dart';
import 'coach/brand_cards.dart';
import 'common.dart';
import 'onboarding.dart';
import 'password_recovery.dart';
import 'guides.dart';
import 'client/ai_plan_screen.dart';
import 'client/subscription_screen.dart';
import 'client/sport_reset.dart';
import 'client/week_plan.dart';
import 'client/food_budget.dart';
import 'watch_widgets.dart';

/// Choisit une photo de visage (caméra frontale ou galerie), réduite pour rester légère.
Future<Uint8List?> pickFacePhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text(tr('Photo de visage, bien éclairée et de face'), style: TextStyle(fontWeight: FontWeight.w700))),
        ListTile(leading: const IconBadge(Icons.photo_camera), title: Text(tr('Prendre un selfie')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ListTile(leading: const IconBadge(Icons.photo_library), title: Text(tr('Choisir dans la galerie')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (source == null) return null;
  final f = await ImagePicker().pickImage(source: source, preferredCameraDevice: CameraDevice.front, maxWidth: 600, maxHeight: 600, imageQuality: 80);
  return f?.readAsBytes();
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.client});
  final ClientData? client;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user;
    if (u == null) return const Scaffold();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon compte'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        // ---------- Identité ----------
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Stack(children: [
                UserAvatar(name: u.name, url: u.avatarUrl, size: 104, ring: true),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: IconButton.filled(
                    tooltip: tr('Changer ma photo'),
                    icon: const Icon(Icons.photo_camera, size: 20),
                    onPressed: () => guard(context, () async {
                      final bytes = await pickFacePhoto(context);
                      if (bytes != null) await s.setMyAvatar(bytes);
                    }, success: tr('Photo mise à jour')),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Text(u.name, style: Theme.of(context).textTheme.titleLarge),
              Text(u.email, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              // Propriétaire de Coach212 : badge « Fondateur · Admin » à la place du type de compte.
              if (u.isAdmin)
                Pill(tr('Fondateur · Admin'), icon: Icons.workspace_premium, color: stepsColor)
              else
                Pill(u.isCoach ? tr('Coach') : tr('Client${(u.brand?.name ?? u.coachName) == null ? '' : ' de ${u.brand?.name ?? u.coachName}'}'), icon: u.isCoach ? Icons.verified : Icons.person),
              if (u.avatarUrl == null) ...[
                const SizedBox(height: 12),
                Text(
                  u.isCoach ? tr('Ajoute une photo : tes clients te reconnaîtront.') : tr('Ajoute une photo de visage : ton coach te reconnaîtra tout de suite.'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else
                TextButton(onPressed: () => guard(context, s.removeMyAvatar), child: Text(tr('Retirer la photo'))),
            ]),
          ),
        ),

        // ---------- Propriétaire de Coach212 ----------
        if (u.isAdmin)
          Card(
            child: ListTile(
              key: const ValueKey('settings_owner_dashboard'),
              leading: const IconBadge(Icons.insights, color: stepsColor),
              title: const Text('Tableau de bord propriétaire'),
              subtitle: const Text('Utilisateurs, usage, coût de l\'IA, paiements, blocage'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OwnerDashboard())),
            ),
          ),

        // ---------- Marque et abonnement (coach) ----------
        if (u.isCoach) ...[
          SectionTitle(tr('Ma marque')),
          const BrandCard(),
          if (u.subscription != null) ...[
            SectionTitle(tr('Mon abonnement Coach212')),
            SubscriptionCard(sub: u.subscription!),
          ],
        ],


        // ---------- Sécurité ----------
        SectionTitle(tr('Connexion rapide')),
        const _SecurityCard(),

        // ---------- Identifiants : nom, email, mot de passe, code de secours ----------
        SectionTitle(tr('Identifiants')),
        const CredentialsCard(),

        // ---------- Confidentialité ----------
        SectionTitle(tr('Confidentialité')),
        Card(
          child: ListTile(
            key: const ValueKey('settings_privacy'),
            leading: const IconBadge(Icons.privacy_tip_outlined),
            title: Text(tr('Politique de confidentialité')),
            subtitle: Text(tr('Tes données et tes droits (loi 09-08, CNDP)')),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: openPrivacyPolicy,
          ),
        ),

        // ---------- Langue ----------
        SectionTitle(tr('Langue')),
        const Card(child: Padding(padding: EdgeInsets.all(16), child: LanguagePicker())),

        // ---------- Apparence ----------
        SectionTitle(tr('Apparence')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text(tr('Auto'))),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text(tr('Clair'))),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text(tr('Sombre'))),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) {
                Sounds.play(Sfx.tap);
                s.setThemeMode(v.first);
              },
            ),
          ),
        ),
        Card(
          child: StatefulBuilder(
            builder: (context, setLocal) => SwitchListTile(
              key: const Key('sounds-switch'),
              secondary: const Icon(Icons.volume_up_outlined),
              title: Text(tr('Sons de l\'app')),
              subtitle: Text(tr('Petits sons quand tu coches un repas, bois un verre, termines une séance ou parles au coach IA.')),
              value: Sounds.enabled,
              onChanged: (on) async {
                await Sounds.setEnabled(on);
                setLocal(() {});
              },
            ),
          ),
        ),

        // ---------- Santé ----------
        if (client != null && s.health.supported) ...[
          SectionTitle(tr('Montre et santé')),
          const Card(child: HealthSourceTile()),
          Card(
            child: SwitchListTile(
              secondary: const IconBadge(Icons.directions_walk, color: stepsColor),
              title: Text(tr('Synchro automatique Health Connect')),
              subtitle: Text([
                tr('Pas, poids, sommeil, calories, cardio et séances de la montre, remplis tout seuls (7 derniers jours compris). Une saisie à la main n\'est jamais écrasée.'),
                if (s.autoHealthSync && s.lastHealthSync != null) tr('Dernière synchro : ${formatMinutes(s.lastHealthSync!.hour * 60 + s.lastHealthSync!.minute)}'),
              ].join('\n')),
              isThreeLine: true,
              value: s.autoHealthSync,
              onChanged: (on) => guard(context, () async {
                if (on && !await s.health.connect()) throw Exception(tr('Autorise Coach212 dans Health Connect.'));
                await s.setAutoHealthSync(on);
                on ? s.startHealthAutoSync() : s.stopHealthAutoSync();
              }),
            ),
          ),
          if (s.autoHealthSync)
            Card(
              child: ListTile(
                key: const ValueKey('health_resync_week'),
                leading: const IconBadge(Icons.history, color: stepsColor),
                title: Text(tr('Relire les 7 derniers jours')),
                subtitle: Text(tr('Utile après avoir autorisé une nouvelle donnée (poids, sommeil) dans Health Connect.')),
                onTap: () => guard(context, () async {
                  if (!await s.health.connect()) throw Exception(tr('Autorise Coach212 dans Health Connect.'));
                  await s.syncHealthNow(lastWeek: true);
                }, success: tr('Health Connect synchronisé')),
              ),
            ),
        ],

        const SizedBox(height: 16),
        if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.menu_book, color: stepsColor),
              title: Text(tr('Guides illustrés')),
              subtitle: Text(tr('Se peser, mensurations, photos, matériel')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GuidesScreen(profile: client!.profile))),
            ),
          ),
        if (client != null && client!.aiPlan != null)
          Card(
            child: ListTile(
              key: const ValueKey('settings_ai_plan'),
              leading: const IconBadge(Icons.auto_awesome, color: waterColor),
              title: Text(tr('Mon abonnement Coach IA')),
              subtitle: Text(client!.aiPlan!['paid'] == true
                  ? tr('Actif jusqu\'au ${frDate(DateTime.parse(client!.aiPlan!['accessUntil'] as String), weekday: false)}')
                  : tr('Essai gratuit, prix, paiement par carte')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AiPlanScreen(client: client!))),
            ),
          )
        else if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.credit_card, color: waterColor),
              title: Text(tr('Mon abonnement')),
              subtitle: Text(tr('Échéance, paiements, comment payer')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
            ),
          ),
        if (client != null)
          Card(
            child: ListTile(
              key: const ValueKey('settings_week_plan'),
              leading: const IconBadge(Icons.calendar_month, color: mint),
              title: Text(tr('Mon planning de la semaine')),
              subtitle: Text(weekPlanSummary(client!.profile!) ?? tr('Tes jours, tes heures libres, les prières : l\'app place tes séances')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openWeekPlan(context, client!),
            ),
          ),
        if (client != null)
          ListenableBuilder(
            listenable: client!,
            builder: (context, _) => Card(
              child: ListTile(
                key: const ValueKey('settings_food_budget'),
                leading: const IconBadge(Icons.savings_outlined, color: mint),
                title: Text(tr('Mon budget repas')),
                subtitle: Text(tr('${foodBudgetLabel(client!.profile?.foodBudgetDh)} · prix de ${client!.profile?.city ?? 'Casablanca'}')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showFoodBudgetSheet(context, client!),
              ),
            ),
          ),
        if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.edit_note),
              title: Text(tr('Modifier mon profil')),
              subtitle: Text(tr('Mensurations, santé, objectif, horaires')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client!, editing: true))),
            ),
          ),
        // Mise à jour de l'APK Android (hors Play Store, temporaire).
        if (AppUpdates.instance.supported) AppVersionCard(api: s.api),
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.logout, color: Colors.red),
            title: Text(tr('Se déconnecter')),
            onTap: () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              s.logout();
            },
          ),
        ),
        // « Recommencer à zéro » : tout est effacé, profil compris (le compte reste), puis questionnaire d'accueil.
        if (client != null) ...[
          const SizedBox(height: 24),
          SportResetTile(client: client!),
        ],
        // Le compte propriétaire de Coach212 ne se supprime pas depuis l'app.
        if (!u.isAdmin) ...[
          const SizedBox(height: 24),
          const DeleteAccountTile(),
        ],
      ]),
    );
  }
}

class _SecurityCard extends StatefulWidget {
  const _SecurityCard();
  @override
  State<_SecurityCard> createState() => _SecurityCardState();
}

class _SecurityCardState extends State<_SecurityCard> {
  bool? bioAvailable;
  String bioLabel = tr('Empreinte ou visage');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (bioAvailable == null) _probe();
  }

  Future<void> _probe() async {
    final s = AppScope.of(context);
    final ok = await s.biometric.available();
    final l = await s.biometric.label();
    if (!mounted) return;
    setState(() {
      bioAvailable = ok;
      bioLabel = l;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.biometric.platformSupported) {
      return Card(
        child: SwitchListTile(
          secondary: const IconBadge(Icons.fingerprint),
          title: Text(tr('Déverrouiller avec : $bioLabel')),
          subtitle: Text(bioAvailable == false
              ? tr('Aucune empreinte ou visage enregistré dans les réglages du téléphone.')
              : tr('Demandé à l\'ouverture de l\'app et après 3 minutes d\'absence.')),
          value: s.biometricLock,
          onChanged: bioAvailable == false
              ? null
              : (on) => guard(context, () async {
                    if (!await s.setBiometricLock(on)) throw Exception(tr('Vérification annulée.'));
                  }, success: on ? tr('Déverrouillage biométrique activé') : tr('Déverrouillage biométrique désactivé')),
        ),
      );
    }
    if (!s.passkeys.supported) {
      return Card(
        child: ListTile(
          leading: IconBadge(Icons.fingerprint),
          title: Text(tr('Empreinte / visage')),
          subtitle: Text(tr('Ce navigateur ne gère pas la connexion biométrique. Utilise Chrome, Edge ou Safari récents, ou l\'app Android.')),
        ),
      );
    }
    final n = s.user?.passkeys ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.fingerprint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Connexion par empreinte ou visage'), style: TextStyle(fontWeight: FontWeight.w700)),
                Text(n == 0 ? tr('Pas encore activée sur ce compte') : tr('$n appareil${n > 1 ? 's' : ''} enregistré${n > 1 ? 's' : ''}'),
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            tr('Windows Hello, Touch ID, Face ID ou l\'empreinte de ton téléphone. Ton empreinte reste sur ton appareil : Coach212 ne la reçoit jamais.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add),
            label: Text(n == 0 ? tr('Activer sur cet appareil') : tr('Ajouter cet appareil')),
            onPressed: () => guard(context, () => s.addPasskey(tr('Navigateur')), success: tr('C\'est prêt : la prochaine fois, connecte-toi avec ton empreinte ou ton visage.')),
          ),
        ]),
      ),
    );
  }
}
