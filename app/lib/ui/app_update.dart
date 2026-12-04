// « Nouvelle version disponible » : proposition, téléchargement et installation de l'APK
// (mécanisme temporaire avant le Play Store, voir core/app_update.dart).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_update.dart';
import '../services/api.dart';
import '../services/app_update.dart';

/// Vérifie en arrière-plan et propose la mise à jour si une version plus récente existe.
Future<void> maybeOfferUpdate(BuildContext context, Api api) async {
  final updates = AppUpdates.instance;
  final r = await updates.check(api);
  if (r == null || !context.mounted || !await updates.shouldOffer(r) || !context.mounted) return;
  final now = await showDialog<bool>(context: context, builder: (_) => _OfferDialog(release: r));
  if (!context.mounted) return;
  if (now == true) {
    await showUpdateProgress(context, r);
  } else {
    await updates.snooze(r);
  }
}

class _OfferDialog extends StatelessWidget {
  const _OfferDialog({required this.release});
  final AppRelease release;

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.system_update, size: 36),
        title: Text(tr('Nouvelle version disponible')),
        content: Text([
          tr('Coach212 ${release.version} est prête. Tu as la version $appVersion.'),
          if (release.sizeLabel.isNotEmpty) tr('Téléchargement : ${release.sizeLabel}, de préférence en Wi-Fi.'),
          tr('Tes données restent sur ton compte.'),
        ].join('\n\n')),
        actions: [
          TextButton(key: const Key('update-later'), onPressed: () => Navigator.pop(context, false), child: Text(tr('Plus tard'))),
          FilledButton.icon(
            key: const Key('update-now'),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.download),
            label: Text(tr('Mettre à jour')),
          ),
        ],
      );
}

/// Télécharge puis ouvre l'installeur Android, avec la progression.
Future<void> showUpdateProgress(BuildContext context, AppRelease r) =>
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _ProgressDialog(release: r));

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({required this.release});
  final AppRelease release;
  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  double _progress = 0;
  String? _path;
  String? _error;
  bool _needsPermission = false;

  @override
  void initState() {
    super.initState();
    _download();
  }

  Future<void> _download() async {
    setState(() {
      _error = null;
      _progress = 0;
    });
    try {
      final path = await AppUpdates.instance.download(widget.release, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() => _path = path);
      await _install();
    } catch (e) {
      if (mounted) setState(() => _error = tr('Téléchargement impossible. Vérifie ta connexion et réessaie.'));
    }
  }

  Future<void> _install() async {
    try {
      final res = await AppUpdates.instance.install(_path!);
      if (!mounted) return;
      if (res == 'permission') {
        setState(() => _needsPermission = true);
      } else {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) setState(() => _error = tr('Impossible d\'ouvrir l\'installation.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloading = _path == null && _error == null;
    return AlertDialog(
      title: Text(tr('Mise à jour de Coach212')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (downloading) ...[
          Text(_progress < 0 ? tr('Téléchargement…') : tr('Téléchargement… ${(_progress * 100).round()} %')),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _progress < 0 ? null : _progress),
        ] else if (_error != null)
          Text(_error!)
        else if (_needsPermission)
          Text(tr('Android demande ton accord : active « Autoriser depuis cette source » pour Coach212, reviens ici puis touche « Installer ».'))
        else
          Text(tr('Android va te demander de confirmer l\'installation.')),
      ]),
      actions: [
        if (!downloading) TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Fermer'))),
        if (_error != null && _path == null) FilledButton(onPressed: _download, child: Text(tr('Réessayer'))),
        if (_path != null && (_needsPermission || _error != null))
          FilledButton(key: const Key('update-install'), onPressed: _install, child: Text(tr('Installer'))),
      ],
    );
  }
}

/// Carte « Version de l'app » de Mon compte (Android installé depuis l'APK).
class AppVersionCard extends StatefulWidget {
  const AppVersionCard({super.key, required this.api});
  final Api api;
  @override
  State<AppVersionCard> createState() => _AppVersionCardState();
}

class _AppVersionCardState extends State<AppVersionCard> {
  bool _checking = false;
  String? _status;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    AppRelease? r;
    try {
      r = await AppUpdates.instance.check(widget.api, force: true);
      _status = r == null ? tr('Tu as la dernière version.') : null;
    } catch (_) {
      _status = tr('Vérification impossible. Vérifie ta connexion.');
    }
    if (!mounted) return;
    setState(() => _checking = false);
    if (r != null) await showUpdateProgress(context, r);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppUpdates.instance,
        builder: (context, _) {
          final r = AppUpdates.instance.available;
          return Card(
            child: ListTile(
              key: const Key('app-version'),
              leading: Icon(r != null ? Icons.system_update : Icons.verified_outlined),
              title: Text(r != null ? tr('Mettre à jour vers la version ${r.version}') : tr('Version $appVersion')),
              subtitle: Text(_status ?? (r != null ? tr('Une nouvelle version de l\'app est disponible.') : tr('Rechercher une mise à jour'))),
              trailing: _checking ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.chevron_right),
              onTap: _checking ? null : (r != null ? () => showUpdateProgress(context, r) : _check),
            ),
          );
        },
      );
}
