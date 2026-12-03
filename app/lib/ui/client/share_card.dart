// « Invite tes amis » : code de parrainage, jours gagnés, partage des progrès (WhatsApp ou copier).
// En carte (page Mon abonnement) ou en pop-up après une semaine réussie (`InviteFriendsDialog`).
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/share_progress.dart';
import '../../services/session.dart';
import '../common.dart';

class ShareProgressCard extends StatelessWidget {
  const ShareProgressCard({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) => Card(
        key: const Key('share-card'),
        child: Padding(padding: const EdgeInsets.all(16), child: InviteFriendsPanel(client: client)),
      );
}

/// Pop-up « Invite tes amis », proposé après le Bravo d'une semaine réussie.
class InviteFriendsDialog extends StatelessWidget {
  const InviteFriendsDialog({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const Key('invite-dialog'),
        title: Row(children: [
          const IconBadge(Icons.card_giftcard, color: mint),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('Invite tes amis'))),
        ]),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: InviteFriendsPanel(client: client, header: false))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Plus tard')))],
      );
}

/// Contenu commun : avantage, code promo, amis inscrits, message à partager.
class InviteFriendsPanel extends StatefulWidget {
  const InviteFriendsPanel({super.key, required this.client, this.header = true});
  final ClientData client;
  /// Titre « Invite tes amis » (absent dans le pop-up, qui a déjà le sien).
  final bool header;
  @override
  State<InviteFriendsPanel> createState() => _InviteFriendsPanelState();
}

class _InviteFriendsPanelState extends State<InviteFriendsPanel> {
  Map<String, dynamic>? info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await widget.client.api.referral();
      if (mounted) setState(() => info = r);
    } catch (_) {
      // Hors ligne : on partage sans code.
    }
  }

  String get _message => shareMessage(
        progressSummary(measurements: widget.client.measurements, sessions: widget.client.sessions, now: DateTime.now()),
        code: info?['code'] as String?,
        days: (info?['daysPerFriend'] as num?)?.toInt() ?? 7,
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final code = info?['code'] as String?;
    final invited = (info?['invited'] as num?)?.toInt() ?? 0;
    final bonus = (info?['bonusDays'] as num?)?.toInt() ?? 0;
    final perFriend = (info?['daysPerFriend'] as num?)?.toInt() ?? 7;
    final msg = _message;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (widget.header) ...[
        Row(children: [
          const IconBadge(Icons.card_giftcard, color: mint),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('Invite tes amis'), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 8),
      ],
      Text(perFriend == 1
          ? tr('Chaque ami qui s\'inscrit avec ton code : 1 jour de Coach IA offert pour toi et pour lui.')
          : tr('Chaque ami qui s\'inscrit avec ton code : $perFriend jours de Coach IA offerts pour toi et pour lui.')),
      if (code != null) ...[
        const SizedBox(height: 10),
        Text(tr('Ton code promo'), style: t.labelMedium),
        Row(children: [
          Expanded(
            child: SelectableText(code, key: const Key('referral-code'), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 4)),
          ),
          IconButton(
            tooltip: tr('Copier le code'),
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: referralLink(code)));
              toast(context, tr('Lien copié'));
            },
          ),
        ]),
        Text(tr('$invited ami(s) inscrit(s) · $bonus jours offerts gagnés'), style: t.bodySmall),
      ],
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: mint.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
        child: Text(msg, key: const Key('share-message'), style: t.bodySmall),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.icon(
          icon: const Icon(Icons.share),
          label: Text(tr('Partager sur WhatsApp')),
          onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}'), mode: LaunchMode.externalApplication),
        ),
        TextButton.icon(
          icon: const Icon(Icons.copy_all),
          label: Text(tr('Copier le message')),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: msg));
            toast(context, tr('Message copié : colle-le dans Instagram, Facebook ou un SMS.'));
          },
        ),
      ]),
    ]);
  }
}
