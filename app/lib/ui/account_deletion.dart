// Suppression du compte par l'utilisateur (« Mon compte ») et avis laissés à l'autre partie.
import 'package:material_ui/material_ui.dart';

import '../services/api.dart';
import 'common.dart';

/// Ligne « Supprimer mon compte », tout en bas de « Mon compte ».
class DeleteAccountTile extends StatelessWidget {
  const DeleteAccountTile({super.key});

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const IconBadge(Icons.delete_forever, color: Colors.red),
          title: const Text('Supprimer mon compte', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
          subtitle: const Text('Efface définitivement ton compte et tes données'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DeleteAccountScreen())),
        ),
      );
}

class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final password = TextEditingController();
  bool understood = false;
  bool hidden = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final s = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await s.deleteAccount(password.text);
      nav.popUntil((r) => r.isFirst);
      messenger.showSnackBar(const SnackBar(content: Text('Ton compte et tes données ont été supprimés. Merci d\'avoir utilisé Coach212.')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = e is ApiException ? e.message : 'Suppression impossible pour le moment. Réessaie.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = AppScope.of(context).user;
    if (u == null) return const Scaffold();
    final cs = Theme.of(context).colorScheme;
    final coachName = u.brand?.name ?? u.coachName;
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: cs.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ]),
        );
    final ready = understood && password.text.isNotEmpty && !busy;
    return Scaffold(
      appBar: AppBar(title: const Text('Supprimer mon compte')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Card(
          color: Colors.red.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text('C\'est définitif : tes données ne pourront pas être récupérées.',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
        const SectionTitle('Ce qui sera effacé'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (u.isCoach) ...[
                line(Icons.storefront, 'Ta page de vente, ta fiche dans l\'annuaire et les avis reçus.'),
                line(Icons.restaurant_menu, 'Tes plats, tes modèles, tes formules et tes réglages de paiement.'),
                line(Icons.chat_bubble_outline, 'Tes conversations et messages vocaux avec tes clients.'),
                line(Icons.credit_card_off, 'Ton compte Stripe est délié de Coach212 (il reste à toi chez Stripe).'),
              ] else ...[
                line(Icons.health_and_safety_outlined, 'Ton profil, tes informations de santé et tes objectifs.'),
                line(Icons.insights_outlined, 'Ton journal, tes mesures, tes séances, tes charges et tes plans.'),
                line(Icons.photo_library_outlined, 'Tes photos de progression et ta photo de profil.'),
                line(Icons.chat_bubble_outline, 'Tes conversations et messages vocaux avec ton coach.'),
              ],
              line(Icons.fingerprint, 'Ta connexion par empreinte ou visage.'),
            ]),
          ),
        ),
        const SectionTitle('Bon à savoir'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (u.isCoach) ...[
                line(Icons.smart_toy_outlined, 'Tes clients sont prévenus et passent au Coach IA. Ils gardent leurs données et leur programme, et peuvent choisir un autre coach.'),
                line(Icons.receipt_long, 'Les paiements déjà encaissés restent dans l\'historique de tes clients, sans ton nom. Les paiements en attente sont annulés.'),
              ] else ...[
                if (u.coachId != null) line(Icons.notifications_none, '${coachName ?? 'Ton coach'} est prévenu que tu as supprimé ton compte.'),
                if (u.coachId != null) line(Icons.receipt_long, 'Ton abonnement s\'arrête. Les paiements déjà faits restent chez ton coach pour sa comptabilité, sans ton nom ni ton email.'),
                line(Icons.star_outline, 'Si tu as laissé un avis, il reste affiché sans ton nom (signé « Client »).'),
              ],
              line(Icons.alternate_email, 'Ton adresse email est libérée : tu pourras recréer un compte plus tard.'),
            ]),
          ),
        ),
        const SectionTitle('Confirmer'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                key: const Key('delete-password'),
                controller: password,
                obscureText: hidden,
                autofillHints: const [AutofillHints.password],
                onChanged: (_) => setState(() => error = null),
                decoration: InputDecoration(
                  labelText: 'Ton mot de passe',
                  errorText: error,
                  suffixIcon: IconButton(
                    tooltip: hidden ? 'Afficher' : 'Masquer',
                    icon: Icon(hidden ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => hidden = !hidden),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: understood,
                onChanged: busy ? null : (v) => setState(() => understood = v ?? false),
                title: const Text('Je comprends que mon compte et mes données seront supprimés définitivement.'),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  icon: busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.delete_forever),
                  label: const Text('Supprimer définitivement'),
                  onPressed: ready ? submit : null,
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Avis à lire une fois, en haut de l'app : « Sara a supprimé son compte », « Ton coach a fermé son compte »…
class NoticesBanner extends StatelessWidget {
  const NoticesBanner({super.key, this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 0)});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final notices = s.user?.notices ?? const <AppNotice>[];
    if (notices.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final n in notices)
        Padding(
          padding: padding,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
              child: Row(children: [
                IconBadge(n.kind == 'coach_deleted' ? Icons.smart_toy_outlined : Icons.person_off_outlined, size: 34),
                const SizedBox(width: 10),
                Expanded(child: Text(n.body, style: Theme.of(context).textTheme.bodySmall)),
                IconButton(tooltip: 'Fermer', icon: const Icon(Icons.close), onPressed: () => guard(context, () => s.dismissNotice(n))),
              ]),
            ),
          ),
        ),
    ]);
  }
}
