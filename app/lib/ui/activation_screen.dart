// Espace client en attente : tout est grisé tant que le code du coach n'est pas saisi.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'settings_screen.dart';

class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});
  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final code = TextEditingController();
  bool busy = false;

  Future<void> _submit() async {
    if (code.text.trim().length < 4) {
      toast(context, tr('Entre le code reçu de ton coach.'));
      return;
    }
    setState(() => busy = true);
    await guard(context, () async {
      await AppScope.of(context).activate(code.text);
      // Ouvert depuis « Choisis ton coach » : on revient à l'accueil, qui affiche l'espace client.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    }, success: tr('Ton espace est activé. Bienvenue !'));
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.user!;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Bonjour ${u.name.split(' ').first}')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
              child: Tooltip(message: tr('Mon compte'), child: UserAvatar(name: u.name, url: u.avatarUrl, size: 36)),
            ),
          ),
        ],
      ),
      body: Stack(children: [
        // Aperçu grisé et inactif de l'espace client.
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.28,
              child: ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  0.33, 0.33, 0.33, 0, 0, //
                  0.33, 0.33, 0.33, 0, 0, //
                  0.33, 0.33, 0.33, 0, 0, //
                  0, 0, 0, 1, 0,
                ]),
                child: const _Preview(),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 30, offset: const Offset(0, 10))],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const IconBadge(Icons.lock_outline, color: stepsColor, size: 46),
                    const SizedBox(width: 12),
                    Expanded(child: Text(tr('Active ton espace'), style: Theme.of(context).textTheme.titleLarge)),
                  ]),
                  const SizedBox(height: 10),
                  Text(
                    tr('Ton compte est créé. Entre le code d\'activation que ton coach t\'a envoyé (par WhatsApp) : tu ne le saisis qu\'une seule fois.'),
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 6),
                    decoration: const InputDecoration(hintText: 'CODE', prefixIcon: Icon(Icons.key_outlined)),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: busy ? null : _submit,
                    child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(tr('Activer mon espace')),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('Pas encore de code ? Demande-le à ton coach : il le génère depuis son espace et te l\'envoie sur WhatsApp.'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
      bottomNavigationBar: IgnorePointer(
        child: Opacity(
          opacity: 0.35,
          child: NavigationBar(selectedIndex: 0, destinations: [
            NavigationDestination(icon: Icon(Icons.today_outlined), label: tr('Jour')),
            NavigationDestination(icon: Icon(Icons.restaurant_menu_outlined), label: tr('Repas')),
            NavigationDestination(icon: Icon(Icons.fitness_center_outlined), label: tr('Séance')),
            NavigationDestination(icon: Icon(Icons.insights_outlined), label: tr('Progrès')),
          ]),
        ),
      ),
    );
  }
}

/// Faux tableau de bord affiché derrière, grisé.
class _Preview extends StatelessWidget {
  const _Preview();
  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(height: 10, width: w, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(99)));
    return ListView(physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
      Container(
        height: 200,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(28)),
        child: Row(children: [
          const RingProgress(value: 0.65, size: 120, stroke: 12, color: electric),
          const SizedBox(width: 20),
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [bar(140), bar(110), bar(160), bar(90)])),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        for (final c in const [waterColor, stepsColor, sleepColor])
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(child: RingProgress(value: 0.6, size: 60, stroke: 7, color: c)),
              ),
            ),
          ),
      ]),
      for (var i = 0; i < 3; i++) const Card(child: SizedBox(height: 90)),
    ]);
  }
}
