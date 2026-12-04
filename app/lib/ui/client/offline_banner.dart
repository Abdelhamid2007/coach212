// Bandeau « Hors ligne » : l'app reste utilisable sans réseau, les saisies partent au retour du réseau.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/session.dart';
import '../common.dart';

class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, required this.client});
  final ClientData client;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  bool _trying = false;

  Future<void> _retry() async {
    setState(() => _trying = true);
    final online = await widget.client.sync();
    if (!mounted) return;
    setState(() => _trying = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(online ? tr('De retour en ligne : tout est envoyé.') : tr('Toujours pas de réseau. Nouvel essai automatique dans un instant.')),
    ));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.client,
        builder: (context, _) {
          final c = widget.client;
          final n = c.pendingWrites;
          if (!c.offline && n == 0) return const SizedBox.shrink();
          final since = c.offlineSince;
          final title = c.offline ? tr('Hors ligne') : tr('Envoi en cours');
          final waiting = n == 0 ? '' : (n == 1 ? tr('1 saisie en attente d\'envoi') : tr('$n saisies en attente d\'envoi'));
          final subtitle = c.offline
              ? [
                  tr('Séances et repas restent disponibles. Tes saisies sont gardées sur le téléphone.'),
                  if (waiting.isNotEmpty) waiting,
                  if (since != null && n == 0) tr('Données du ${frDate(since)} à ${hhmm(since)}'),
                ].join('\n')
              : waiting;
          return Material(
            key: const Key('offline-banner'),
            color: Colors.blueGrey.withValues(alpha: 0.16),
            child: ListTile(
              dense: true,
              leading: Icon(c.offline ? Icons.cloud_off : Icons.cloud_upload_outlined, color: Colors.blueGrey),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(subtitle),
              trailing: _trying
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : TextButton(key: const Key('offline-retry'), onPressed: _retry, child: Text(tr('Réessayer'))),
            ),
          );
        },
      );
}
