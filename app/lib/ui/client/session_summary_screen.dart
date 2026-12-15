// Écran de fin de séance : durée, séries, charge totale, records et mot du Coach IA.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/countdown.dart';
import '../../core/session_summary.dart';
import 'steps_victory.dart' show showVictory;

class SessionSummaryScreen extends StatefulWidget {
  const SessionSummaryScreen({super.key, required this.workout, required this.stats, required this.status, this.note});
  final String workout;
  final SessionStats stats;
  /// « Séance enregistrée » ou « gardée sur le téléphone » (sans réseau).
  final String status;
  /// Mot de fin à la place de celui de la musculation (séance de posture).
  final String? note;

  @override
  State<SessionSummaryScreen> createState() => _SessionSummaryScreenState();
}

class _SessionSummaryScreenState extends State<SessionSummaryScreen> {
  @override
  void initState() {
    super.initState();
    // Fin de séance : la même fête que l'objectif de pas (confettis, trophée, vibration, fanfare).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = widget.stats;
      showVictory(
        context,
        title: tr('Séance terminée !'),
        headline: '${tr(widget.workout)} · ${formatClock(s.duration)}',
        detail: s.records.isNotEmpty ? tr('Records battus : ${s.records.length}. Bravo, tu progresses !') : tr('Bravo, tu as tout donné !'),
        trophyKey: const Key('session-victory'),
        okKey: const Key('session-victory-ok'),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String value, String label, {Key? key}) => Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(height: 6),
              Text(value, key: key, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(label, style: t.bodySmall),
            ]),
          ),
        );
    final tiles = [
      tile(Icons.timer_outlined, formatClock(s.duration), tr('Durée'), key: const ValueKey('summary_duration')),
      tile(Icons.check_circle_outline, '${s.setsDone}/${s.setsPlanned}', tr('Séries faites'), key: const ValueKey('summary_sets')),
      if (s.volumeKg > 0) tile(Icons.fitness_center, formatVolume(s.volumeKg), tr('Charge totale soulevée'), key: const ValueKey('summary_volume')),
      if (s.effortSec > 0) tile(Icons.local_fire_department_outlined, formatClock(Duration(seconds: s.effortSec)), tr('Temps d\'effort'), key: const ValueKey('summary_effort')),
      if (s.heartRateAvg != null)
        tile(Icons.favorite_border, tr('${s.heartRateAvg} bpm'), tr('Cardio moyen (max ${s.heartRateMax})'), key: const ValueKey('summary_hr')),
      if (s.kcal > 0) tile(Icons.whatshot_outlined, tr('~${s.kcal} kcal'), tr('Calories brûlées (estimation)'), key: const ValueKey('summary_kcal')),
      tile(Icons.view_list_outlined, '${s.exercisesDone}/${s.exercisesPlanned}', tr('Exercices terminés')),
      if (s.records.isNotEmpty) tile(Icons.emoji_events_outlined, '${s.records.length}', tr('Records battus')),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Séance terminée')), automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('Bien joué 💪'), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        Text(tr(widget.workout), style: t.titleMedium),
        const SizedBox(height: 4),
        Text(widget.status, key: const ValueKey('summary_status'), style: t.bodySmall),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 10) / 2;
          return Wrap(spacing: 10, runSpacing: 10, children: [for (final x in tiles) SizedBox(width: w, child: x)]);
        }),
        if (s.records.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(tr('🏆 Records'), style: t.titleMedium),
          for (final r in s.records)
            ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.emoji_events, color: Colors.amber), title: Text(r)),
        ],
        const SizedBox(height: 16),
        Card(
          key: const ValueKey('summary_coach'),
          color: scheme.primaryContainer,
          child: ListTile(
            leading: const Icon(Icons.smart_toy_outlined),
            title: Text(tr('Le mot du Coach IA')),
            subtitle: Text(widget.note ?? coachNote(s)),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(key: const ValueKey('summary_close'), onPressed: () => Navigator.pop(context), child: Text(tr('Fermer'))),
        ),
      ),
    );
  }
}
