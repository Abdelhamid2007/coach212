// Montre connectée / app sport : choix de la source et affichage du cœur et des séances.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../services/health_sync.dart';
import 'common.dart';

const heartColor = Color(0xFFE5484D);

HealthSource sourceById(String id) => healthSources.firstWhere((s) => s.id == id, orElse: () => healthSources.first);

/// Réglage « D'où viennent mes données ? » avec la marche à suivre par marque.
class HealthSourceTile extends StatelessWidget {
  const HealthSourceTile({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final current = sourceById(s.healthSource);
    return ListTile(
      leading: IconBadge(current.id == 'telephone' ? Icons.smartphone : Icons.watch, color: heartColor),
      title: Text(tr('Source des données')),
      subtitle: Text(current.label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _pick(context),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final s = AppScope.of(context);
    final picked = await showModalBottomSheet<HealthSource>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: ListView(shrinkWrap: true, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(tr('Avec quoi suis-tu ton activité ?'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ),
            for (final src in healthSources)
              ListTile(
                leading: Icon(src.id == 'telephone' ? Icons.smartphone : Icons.watch),
                title: Text(src.label),
                subtitle: src.works ? null : Text(tr('Partage limité ou absent')),
                trailing: src.id == s.healthSource ? const Icon(Icons.check_circle, color: brand) : null,
                onTap: () => Navigator.pop(ctx, src),
              ),
          ]),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    await s.setHealthSource(picked.id);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(picked.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            for (final (i, step) in picked.steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(radius: 12, backgroundColor: electric, child: Text('${i + 1}', style: const TextStyle(color: navyDeep, fontSize: 12))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(step)),
                ]),
              ),
            if (picked.works) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.link),
                label: Text(tr('Autoriser Coach212 dans Health Connect')),
                onPressed: () => guard(ctx, () async {
                  if (!await s.health.connect()) throw Exception(tr('Autorisation non accordée.'));
                  await s.setAutoHealthSync(true);
                  s.startHealthAutoSync();
                  if (ctx.mounted) Navigator.pop(ctx);
                }, success: tr('Connecté : synchro toutes les 30 secondes')),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Cœur et séances reçues de la montre pour une journée (journal du jour).
class WatchActivityCard extends StatelessWidget {
  const WatchActivityCard({super.key, required this.log});
  final Map<String, dynamic> log;

  static bool hasData(Map<String, dynamic> log) =>
      log['restingHr'] != null || log['maxHr'] != null || ((log['watchWorkouts'] as List?)?.isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    final workouts = ((log['watchWorkouts'] as List?) ?? []).cast<Map>();
    final device = log['device'] as String?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.favorite, color: heartColor, size: 34),
            const SizedBox(width: 10),
            Expanded(child: Text(tr('Cœur et séances'), style: Theme.of(context).textTheme.titleMedium)),
            if (device != null) Pill(device, icon: Icons.watch, color: heartColor),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (log['restingHr'] != null) Pill(tr('Repos ${log['restingHr']} bpm'), icon: Icons.favorite_border, color: heartColor),
            if (log['maxHr'] != null) Pill(tr('Max ${log['maxHr']} bpm'), icon: Icons.trending_up, color: accent),
          ]),
          for (final w in workouts) _WorkoutRow(w),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('Tire l\'écran vers le bas pour actualiser. Ouvre Samsung Health pour que la montre envoie ses données tout de suite.'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
          if (workouts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('Aucune séance enregistrée par la montre aujourd\'hui.'), style: Theme.of(context).textTheme.bodySmall),
            ),
        ]),
      ),
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow(this.w);
  final Map w;
  @override
  Widget build(BuildContext context) {
    final start = DateTime.tryParse(w['start'] as String? ?? '')?.toLocal();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        const IconBadge(Icons.directions_run, color: accent, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${workoutLabel(w['type'] as String? ?? '')}${start == null ? '' : ' · ${hhmm(start)}'}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(
              [
                '${w['minutes']} min',
                if (w['kcal'] != null) '${w['kcal']} kcal',
                if (w['avgHr'] != null) tr('moy. ${w['avgHr']} bpm'),
                if (w['maxHr'] != null) tr('max ${w['maxHr']} bpm'),
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ]),
        ),
      ]),
    );
  }
}
