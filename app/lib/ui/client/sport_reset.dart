// « Recommencer à zéro » (Mon compte) : le client efface toutes ses données, profil compris, et
// refait le questionnaire d'accueil comme un nouvel inscrit (voir api/src/full_reset.ts).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api.dart';
import '../../services/session.dart';
import '../common.dart';

/// Ligne « Recommencer à zéro » dans « Mon compte » (clients seulement).
class SportResetTile extends StatelessWidget {
  const SportResetTile({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          key: const ValueKey('settings_sport_reset'),
          leading: const IconBadge(Icons.restart_alt, color: Colors.deepOrange),
          title: Text(tr('Recommencer à zéro')),
          subtitle: Text(tr('Tout effacer, profil compris, et refaire mon dossier')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SportResetScreen(client: client))),
        ),
      );
}

class SportResetScreen extends StatefulWidget {
  const SportResetScreen({super.key, required this.client});
  final ClientData client;
  @override
  State<SportResetScreen> createState() => _SportResetScreenState();
}

class _SportResetScreenState extends State<SportResetScreen> {
  bool understood = false;
  bool busy = false;
  String? error;

  Future<void> submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 36),
        title: Text(tr('Tout effacer ?')),
        content: Text(tr('Ton profil et toutes tes données seront effacés pour de bon, puis tu referas ton dossier comme au premier jour. Ce n\'est pas réversible.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('Annuler'))),
          FilledButton(
            key: const Key('sport-reset-confirm'),
            style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('Oui, tout effacer')),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.client.resetAllData();
      nav.popUntil((r) => r.isFirst);
      messenger.showSnackBar(SnackBar(content: Text(tr('C\'est fait : tout est effacé. Refaisons ton dossier !'))));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = e is ApiException ? e.message : tr('Effacement impossible pour le moment. Réessaie.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget line(IconData icon, String text, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: color ?? cs.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Recommencer à zéro'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Card(
          color: Colors.red.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tr('C\'est définitif : les données effacées ne pourront pas être récupérées.'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
        SectionTitle(tr('Ce qui sera effacé')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              line(Icons.badge_outlined, tr('Ton dossier personnel : profil, objectif, santé, habitudes et questionnaire.'), color: Colors.red),
              line(Icons.restaurant, tr('Tes repas : le journal alimentaire et les repas cochés « mangé ».'), color: Colors.red),
              line(Icons.fitness_center, tr('Tes séances : séries, charges, records et courbes de progression.'), color: Colors.red),
              line(Icons.monitor_weight_outlined, tr('Ton poids, tes mensurations, tes photos de progression et tes analyses.'), color: Colors.red),
              line(Icons.water_drop_outlined, tr('L\'eau, les pas, le sommeil, les bilans et le calme noté.'), color: Colors.red),
              line(Icons.event_note, tr('Ton programme, ton plan de repas et ta discussion avec le Coach IA.'), color: Colors.red),
            ]),
          ),
        ),
        SectionTitle(tr('Ce qui est gardé')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              line(Icons.person_outline, tr('Ton compte (email, mot de passe, photo de visage) et ton abonnement.')),
              line(Icons.chat_bubble_outline, tr('Ton coach et vos messages.')),
            ]),
          ),
        ),
        SectionTitle(tr('Confirmer')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: understood,
                onChanged: busy ? null : (v) => setState(() => understood = v ?? false),
                title: Text(tr('Je comprends que tout sera effacé définitivement, profil compris.')),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(error!, style: TextStyle(color: cs.error)),
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  icon: busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.restart_alt),
                  label: Text(tr('Tout effacer et recommencer')),
                  onPressed: understood && !busy ? submit : null,
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
