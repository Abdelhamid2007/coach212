// Carte « Invite tes amis » : code de parrainage, jours gagnés, partage des progrès (WhatsApp ou copier).
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/share_progress.dart';
import '../../services/session.dart';
import '../common.dart';

class ShareProgressCard extends StatefulWidget {
  const ShareProgressCard({super.key, required this.client});
  final ClientData client;
  @override
  State<ShareProgressCard> createState() => _ShareProgressCardState();
}

class _ShareProgressCardState extends State<ShareProgressCard> {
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
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final code = info?['code'] as String?;
    final invited = (info?['invited'] as num?)?.toInt() ?? 0;
    final bonus = (info?['bonusDays'] as num?)?.toInt() ?? 0;
    final perFriend = (info?['daysPerFriend'] as num?)?.toInt() ?? 7;
    final msg = _message;
    return Card(
      key: const Key('share-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.card_giftcard, color: mint),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('Invite tes amis'), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Text(tr('Chaque ami qui s\'inscrit avec ton code : $perFriend jours de Coach IA offerts pour toi et pour lui.')),
          if (code != null) ...[
            const SizedBox(height: 10),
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
        ]),
      ),
    );
  }
}
