// Carte « Mon cycle » (femmes, facultatif) : phase du jour et conseil, réglage du suivi.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cycle.dart';
import '../../core/models.dart';
import '../../services/session.dart';
import '../common.dart';

const cycleColor = Color(0xFFE5487A);

/// Écran Jour : phase du cycle et conseil (seulement si le suivi est activé).
class CycleTodayCard extends StatelessWidget {
  const CycleTodayCard({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final p = client.profile;
    if (p == null || p.sex != Sex.femme) return const SizedBox.shrink();
    final c = cycleDay(p.lastPeriodStart, p.cycleLength, date);
    if (c == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: ListTile(
          key: const Key('cycle-today'),
          leading: const IconBadge(Icons.spa, color: cycleColor),
          title: Text(tr('Jour ${c.day} du cycle · ${c.phase.label}')),
          subtitle: Text(cycleTip(c.phase)),
        ),
      ),
    );
  }
}

/// Progrès : activer le suivi, noter le début des règles, régler la durée du cycle.
class CycleSettingsCard extends StatelessWidget {
  const CycleSettingsCard({super.key, required this.client});
  final ClientData client;

  Future<void> _save(BuildContext context, void Function(Profile p) change, String success) {
    final p = Profile.fromJson(client.profile!.toJson());
    change(p);
    return guard(context, () => client.saveProfile(p), success: success);
  }

  Future<void> _pickStart(BuildContext context) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      helpText: tr('Premier jour de tes dernières règles'),
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now,
      initialDate: now,
    );
    if (d != null && context.mounted) await _save(context, (p) => p.lastPeriodStart = isoDate(d), tr('Suivi du cycle activé'));
  }

  @override
  Widget build(BuildContext context) {
    final p = client.profile;
    if (p == null || p.sex != Sex.femme) return const SizedBox.shrink();
    final c = cycleDay(p.lastPeriodStart, p.cycleLength, DateTime.now());
    return Card(
      key: const Key('cycle-settings'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.spa, color: cycleColor),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('Mon cycle (facultatif)'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          if (c == null) ...[
            Text(tr('Le poids qui monte avant les règles, la faim, l\'énergie : l\'app t\'explique ce qui est normal et adapte ses conseils. Visible par toi seule.')),
            const SizedBox(height: 8),
            FilledButton.tonal(onPressed: () => _pickStart(context), child: Text(tr('Activer le suivi'))),
          ] else ...[
            Text(tr('Jour ${c.day} sur ${c.length} · ${c.phase.label} · prochaines règles dans ${c.daysToNext} j environ')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilledButton.tonal(
                onPressed: () => _save(context, (p) => p.lastPeriodStart = isoDate(DateTime.now()), tr('Noté : jour 1 du cycle')),
                child: Text(tr('Mes règles ont commencé')),
              ),
              DropdownButton<int>(
                value: p.cycleLength,
                items: [for (var n = 21; n <= 40; n++) DropdownMenuItem(value: n, child: Text(tr('Cycle de $n j')))],
                onChanged: (n) => n == null ? null : _save(context, (p) => p.cycleLength = n, tr('Cycle de $n j')),
              ),
              TextButton(onPressed: () => _save(context, (p) => p.lastPeriodStart = null, tr('Suivi du cycle arrêté')), child: Text(tr('Arrêter le suivi'))),
            ]),
          ],
        ]),
      ),
    );
  }
}
