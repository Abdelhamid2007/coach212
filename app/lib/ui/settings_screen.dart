// Mon compte : photo de visage, apparence, connexion par empreinte / visage, synchro santé.
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/daily.dart';
import '../services/session.dart';
import 'account_deletion.dart';
import 'admin/admin_screen.dart';
import 'coach/brand_cards.dart';
import 'common.dart';
import 'onboarding.dart';
import 'password_recovery.dart';
import 'guides.dart';
import 'marketplace/marketplace.dart';
import 'client/subscription_screen.dart';
import 'client/week_plan.dart';
import 'watch_widgets.dart';

/// Choisit une photo de visage (caméra frontale ou galerie), réduite pour rester légère.
Future<Uint8List?> pickFacePhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text('Photo de visage, bien éclairée et de face', style: TextStyle(fontWeight: FontWeight.w700))),
        ListTile(leading: const IconBadge(Icons.photo_camera), title: const Text('Prendre un selfie'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
        ListTile(leading: const IconBadge(Icons.photo_library), title: const Text('Choisir dans la galerie'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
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
      appBar: AppBar(title: const Text('Mon compte')),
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
                    tooltip: 'Changer ma photo',
                    icon: const Icon(Icons.photo_camera, size: 20),
                    onPressed: () => guard(context, () async {
                      final bytes = await pickFacePhoto(context);
                      if (bytes != null) await s.setMyAvatar(bytes);
                    }, success: 'Photo mise à jour'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Text(u.name, style: Theme.of(context).textTheme.titleLarge),
              Text(u.email, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Pill(u.isCoach ? 'Coach' : 'Client${(u.brand?.name ?? u.coachName) == null ? '' : ' de ${u.brand?.name ?? u.coachName}'}', icon: u.isCoach ? Icons.verified : Icons.person),
              if (u.avatarUrl == null) ...[
                const SizedBox(height: 12),
                Text(
                  u.isCoach ? 'Ajoute une photo : tes clients te reconnaîtront.' : 'Ajoute une photo de visage : ton coach te reconnaîtra tout de suite.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else
                TextButton(onPressed: () => guard(context, s.removeMyAvatar), child: const Text('Retirer la photo')),
            ]),
          ),
        ),

        // ---------- Marque et abonnement (coach) ----------
        if (u.isCoach) ...[
          const SectionTitle('Ma marque'),
          const BrandCard(),
          if (u.subscription != null) ...[
            const SectionTitle('Mon abonnement Coach212'),
            SubscriptionCard(sub: u.subscription!),
          ],
          if (u.isAdmin)
            Card(
              child: ListTile(
                leading: const IconBadge(Icons.admin_panel_settings),
                title: const Text('Tableau de bord Coach212'),
                subtitle: const Text('Tous les coachs, leurs chiffres et leurs abonnements'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen())),
              ),
            ),
        ],

        // ---------- Mon coach (client) ----------
        if (!u.isCoach && u.hasClientSpace) ...[
          const SectionTitle('Mon coach'),
          const MyCoachCard(),
        ],

        // ---------- Sécurité ----------
        const SectionTitle('Connexion rapide'),
        const _SecurityCard(),

        // ---------- Identifiants : nom, email, mot de passe, code de secours ----------
        const SectionTitle('Identifiants'),
        const CredentialsCard(),

        // ---------- Apparence ----------
        const SectionTitle('Apparence'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('Auto')),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text('Clair')),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text('Sombre')),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => s.setThemeMode(v.first),
            ),
          ),
        ),

        // ---------- Santé ----------
        if (client != null && s.health.supported) ...[
          const SectionTitle('Montre et santé'),
          const Card(child: HealthSourceTile()),
          Card(
            child: SwitchListTile(
              secondary: const IconBadge(Icons.directions_walk, color: stepsColor),
              title: const Text('Synchro automatique des pas'),
              subtitle: const Text('Toutes les 30 secondes quand l\'app est ouverte. Astuce : ouvre Samsung Health pour que ta montre envoie ses données tout de suite.'),
              value: s.autoHealthSync,
              onChanged: (on) => guard(context, () async {
                if (on && !await s.health.connect()) throw Exception('Autorise Coach212 dans Health Connect.');
                await s.setAutoHealthSync(on);
                on ? s.startHealthAutoSync() : s.stopHealthAutoSync();
              }),
            ),
          ),
        ],

        const SizedBox(height: 16),
        if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.menu_book, color: stepsColor),
              title: const Text('Guides illustrés'),
              subtitle: const Text('Se peser, mensurations, photos, matériel'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GuidesScreen(profile: client!.profile))),
            ),
          ),
        if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.credit_card, color: waterColor),
              title: const Text('Mon abonnement'),
              subtitle: const Text('Échéance, paiements, comment payer'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen())),
            ),
          ),
        if (client != null)
          Card(
            child: ListTile(
              key: const ValueKey('settings_week_plan'),
              leading: const IconBadge(Icons.calendar_month, color: mint),
              title: const Text('Mon planning de la semaine'),
              subtitle: Text(weekPlanSummary(client!.profile!) ?? 'Tes jours, tes heures libres, les prières : l\'app place tes séances'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openWeekPlan(context, client!),
            ),
          ),
        if (client != null)
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.edit_note),
              title: const Text('Modifier mon profil'),
              subtitle: const Text('Mensurations, santé, objectif, horaires'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client!, editing: true))),
            ),
          ),
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.logout, color: Colors.red),
            title: const Text('Se déconnecter'),
            onTap: () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              s.logout();
            },
          ),
        ),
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
  String bioLabel = 'Empreinte ou visage';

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
          title: Text('Déverrouiller avec : $bioLabel'),
          subtitle: Text(bioAvailable == false
              ? 'Aucune empreinte ou visage enregistré dans les réglages du téléphone.'
              : 'Demandé à l\'ouverture de l\'app et après 3 minutes d\'absence.'),
          value: s.biometricLock,
          onChanged: bioAvailable == false
              ? null
              : (on) => guard(context, () async {
                    if (!await s.setBiometricLock(on)) throw Exception('Vérification annulée.');
                  }, success: on ? 'Déverrouillage biométrique activé' : 'Déverrouillage biométrique désactivé'),
        ),
      );
    }
    if (!s.passkeys.supported) {
      return const Card(
        child: ListTile(
          leading: IconBadge(Icons.fingerprint),
          title: Text('Empreinte / visage'),
          subtitle: Text('Ce navigateur ne gère pas la connexion biométrique. Utilise Chrome, Edge ou Safari récents, ou l\'app Android.'),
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
                const Text('Connexion par empreinte ou visage', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(n == 0 ? 'Pas encore activée sur ce compte' : '$n appareil${n > 1 ? 's' : ''} enregistré${n > 1 ? 's' : ''}',
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            'Windows Hello, Touch ID, Face ID ou l\'empreinte de ton téléphone. Ton empreinte reste sur ton appareil : Coach212 ne la reçoit jamais.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.add),
            label: Text(n == 0 ? 'Activer sur cet appareil' : 'Ajouter cet appareil'),
            onPressed: () => guard(context, () => s.addPasskey('Navigateur'), success: 'C\'est prêt : la prochaine fois, connecte-toi avec ton empreinte ou ton visage.'),
          ),
        ]),
      ),
    );
  }
}
