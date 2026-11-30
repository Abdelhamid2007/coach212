// Tableau de bord des clients à risque : qui décroche, avec un score et des actions rapides.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/risk.dart';
import '../common.dart';

class RiskBoard extends StatefulWidget {
  const RiskBoard({super.key, required this.clients, required this.onOpen});

  /// Lignes de /coach/clients (le tableau se recharge quand la liste change).
  final List<Map<String, dynamic>> clients;

  /// Ouvre la fiche du client sur l'onglet donné (1 journal, 3 nutrition, 4 entraînement, 5 messages).
  final void Function(Map<String, dynamic> client, int tab) onOpen;

  @override
  State<RiskBoard> createState() => _RiskBoardState();
}

class _RiskBoardState extends State<RiskBoard> {
  Future<List<Map<String, dynamic>>>? future;
  bool showAll = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    future ??= AppScope.of(context).api.coachRisk();
  }

  @override
  void didUpdateWidget(RiskBoard old) {
    super.didUpdateWidget(old);
    if (!identical(old.clients, widget.clients)) future = AppScope.of(context).api.coachRisk();
  }

  Future<void> nudge(Map<String, dynamic> c, RiskAssessment r) async {
    final first = (c['name'] as String).split(' ').first;
    final quick = riskQuickReplies(first, r);
    final text = TextEditingController(text: quick.first);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('Relancer $first')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.factors.map((f) => f.label).join(' · '), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text(tr('Messages rapides'), style: TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final q in quick)
                    ActionChip(label: Text(q, maxLines: 2, overflow: TextOverflow.ellipsis), onPressed: () => set(() => text.text = q)),
                ]),
                const SizedBox(height: 12),
                TextField(controller: text, maxLines: 5, minLines: 2, decoration: InputDecoration(labelText: tr('Message au client'))),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.send), label: Text(tr('Envoyer'))),
          ],
        ),
      ),
    );
    final body = text.text.trim();
    if (ok != true || body.isEmpty || !mounted) return;
    await guard(context, () => AppScope.of(context).api.sendMessage(c['id'] as String, body), success: tr('Message envoyé à $first'));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        // Sans signaux (chargement, erreur, ancienne API) : rien à afficher.
        if (!snap.hasData) return const SizedBox.shrink();
        final signals = {for (final s in snap.data!) s['id']: s};
        final risky = [
          for (final c in widget.clients)
            if (signals.containsKey(c['id'])) (client: c, risk: assessRisk(c, signals[c['id']])),
        ].where((x) => x.risk.level != RiskLevel.faible).toList()
          ..sort((a, b) => b.risk.score - a.risk.score);
        if (risky.isEmpty) return const SizedBox.shrink();
        final shown = showAll ? risky : risky.take(3).toList();
        final high = risky.where((x) => x.risk.level == RiskLevel.eleve).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionTitle(
            tr('Clients à risque (${risky.length})'),
            trailing: risky.length > 3
                ? TextButton(onPressed: () => setState(() => showAll = !showAll), child: Text(showAll ? tr('Réduire') : tr('Voir tout')))
                : null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              high > 0 ? (high > 1 ? tr('$high clients risquent de décrocher : relance-les aujourd\'hui.') : tr('1 client risque de décrocher : relance-le aujourd\'hui.')) : tr('Quelques signaux faibles à surveiller.'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          for (final x in shown)
            _RiskCard(
              client: x.client,
              risk: x.risk,
              onNudge: () => nudge(x.client, x.risk),
              onOpen: (tab) => widget.onOpen(x.client, tab),
            ),
        ]);
      },
    );
  }
}

Color riskColor(RiskLevel l) => switch (l) { RiskLevel.eleve => Colors.redAccent, RiskLevel.moyen => accent, RiskLevel.faible => stepsColor };

IconData riskIcon(RiskReason r) => switch (r) {
      RiskReason.accueil => Icons.assignment_late_outlined,
      RiskReason.journal => Icons.edit_off,
      RiskReason.seances => Icons.fitness_center,
      RiskReason.stagnation => Icons.trending_flat,
      RiskReason.pesee => Icons.monitor_weight_outlined,
      RiskReason.bilan => Icons.fact_check_outlined,
    };

class _RiskCard extends StatelessWidget {
  const _RiskCard({required this.client, required this.risk, required this.onNudge, required this.onOpen});
  final Map<String, dynamic> client;
  final RiskAssessment risk;
  final VoidCallback onNudge;
  final void Function(int tab) onOpen;

  @override
  Widget build(BuildContext context) {
    final color = riskColor(risk.level);
    final cs = Theme.of(context).colorScheme;
    // « Adapter le plan » ouvre la nutrition si le poids stagne, sinon l'entraînement.
    final nutrition = risk.main?.reason == RiskReason.stagnation || (risk.has(RiskReason.stagnation) && !risk.has(RiskReason.seances));
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: color.withValues(alpha: 0.7), width: 1.4)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            UserAvatar(name: client['name'] as String, url: client['avatarUrl'] as String?, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(client['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(risk.level.label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
            _ScoreRing(score: risk.score, color: color),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in risk.factors) Pill(f.label, color: f == risk.main ? color : cs.onSurfaceVariant, icon: riskIcon(f.reason)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: onNudge, icon: const Icon(Icons.send), label: Text(tr('Relancer'))),
            if (risk.main?.reason != RiskReason.accueil)
              OutlinedButton.icon(
                onPressed: () => onOpen(nutrition ? 3 : 4),
                icon: const Icon(Icons.tune),
                label: Text(nutrition ? tr('Adapter la nutrition') : tr('Adapter le programme')),
              ),
            TextButton.icon(onPressed: () => onOpen(1), icon: const Icon(Icons.event_note), label: Text(tr('Journal'))),
          ]),
        ]),
      ),
    );
  }
}

/// Score de 0 à 100 dans un anneau coloré.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.score, required this.color});
  final int score;
  final Color color;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Score de risque sur 100'),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: score / 100,
                strokeWidth: 5,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
              ),
            ),
            Text('$score', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
          ]),
        ),
      );
}
