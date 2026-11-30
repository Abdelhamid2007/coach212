// Suivi de charge : courbes par exercice, records et historique des séries (client et coach).
import 'package:coach212/l10n/l10n.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../core/strength.dart';
import '../core/training.dart';
import 'common.dart';

/// Liste des exercices suivis, avec dernière performance, record et tendance. Toucher ouvre la courbe.
class StrengthOverview extends StatelessWidget {
  const StrengthOverview({super.key, required this.sessions, this.emptyText});
  final List<Map<String, dynamic>> sessions;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final ids = trackedExercises(sessions);
    if (ids.isEmpty) {
      return emptyText == null ? const SizedBox.shrink() : Card(child: ListTile(leading: const Icon(Icons.show_chart), title: Text(emptyText!)));
    }
    return Card(
      child: Column(children: [
        for (final id in ids) _ExerciseRow(sessions: sessions, exerciseId: id),
      ]),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.sessions, required this.exerciseId});
  final List<Map<String, dynamic>> sessions;
  final String exerciseId;

  @override
  Widget build(BuildContext context) {
    final history = exerciseHistory(sessions, exerciseId);
    final rec = ExerciseRecords.of(history);
    final last = history.last;
    final trend = strengthTrend(history);
    return ListTile(
      dense: true,
      leading: const Icon(Icons.emoji_events, color: Colors.amber),
      title: Text(exerciseById[exerciseId]?.name ?? exerciseId),
      subtitle: Text(tr('Dernière fois : ${last.summary}')),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(rec.best1Rm > 0 ? tr('~${rec.best1Rm.round()} kg') : '${rec.maxReps} reps', style: const TextStyle(fontWeight: FontWeight.bold)),
        if (trend != null)
          Text(trend, style: TextStyle(fontSize: 11, color: trend.startsWith('+') ? Colors.green : (trend.startsWith('-') ? accent : null))),
      ]),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseProgressScreen(sessions: sessions, exerciseId: exerciseId))),
    );
  }
}

/// Évolution entre la première et la dernière séance (« +7,5 kg » ou « +3 reps »), null s'il n'y a qu'une séance.
String? strengthTrend(List<ExercisePerf> history) {
  if (history.length < 2) return null;
  final a = history.first, b = history.last;
  if (a.weighted && b.weighted) {
    final d = b.best1Rm - a.best1Rm;
    return '${d >= 0 ? '+' : '-'}${formatKg(d.abs().roundToDouble())} kg';
  }
  if (!a.weighted && !b.weighted) {
    final d = b.maxReps - a.maxReps;
    return '${d >= 0 ? '+' : '-'}${d.abs()} reps';
  }
  return null;
}

/// Écran d'un exercice : records, courbe et séries de chaque séance.
class ExerciseProgressScreen extends StatelessWidget {
  const ExerciseProgressScreen({super.key, required this.sessions, required this.exerciseId});
  final List<Map<String, dynamic>> sessions;
  final String exerciseId;

  @override
  Widget build(BuildContext context) {
    final history = exerciseHistory(sessions, exerciseId);
    final rec = ExerciseRecords.of(history);
    final weighted = history.any((p) => p.weighted);
    return Scaffold(
      appBar: AppBar(title: Text(exerciseById[exerciseId]?.name ?? exerciseId)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (rec.best1Rm > 0) InfoChip(Icons.emoji_events, tr('1RM estimé ~${rec.best1Rm.round()} kg')),
          if (rec.topWeight > 0) InfoChip(Icons.fitness_center, tr('Charge max ${formatKg(rec.topWeight)} kg')),
          if (rec.maxReps > 0) InfoChip(Icons.repeat, tr('Record ${rec.maxReps} reps')),
          InfoChip(Icons.event, tr('${history.length} séance${history.length > 1 ? 's' : ''}')),
        ]),
        const SizedBox(height: 12),
        if (history.length >= 2)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 8),
                  child: Text(weighted ? tr('1RM estimé (trait plein) et charge max (pointillés), en kg') : tr('Meilleure série, en répétitions'),
                      style: Theme.of(context).textTheme.bodySmall),
                ),
                SizedBox(height: 200, child: StrengthChart(history: history)),
              ]),
            ),
          )
        else
          Card(child: ListTile(leading: Icon(Icons.show_chart), title: Text(tr('La courbe apparaîtra après deux séances avec cet exercice.')))),
        SectionTitle(tr('Historique')),
        for (final p in history.reversed)
          Card(
            child: ListTile(
              dense: true,
              title: Text(frDate(p.date)),
              subtitle: Text(p.summary),
              trailing: p.weighted ? Text(tr('~${p.best1Rm.round()} kg'), style: const TextStyle(fontWeight: FontWeight.bold)) : null,
            ),
          ),
      ]),
    );
  }
}

/// Courbe d'un exercice : 1RM estimé et charge max par séance (ou répétitions max au poids du corps).
class StrengthChart extends StatelessWidget {
  const StrengthChart({super.key, required this.history});
  final List<ExercisePerf> history;

  @override
  Widget build(BuildContext context) {
    final weighted = history.any((p) => p.weighted);
    final t0 = history.first.date;
    double x(DateTime d) => d.difference(t0).inHours / 24;
    final main = [for (final p in history) if (!weighted || p.weighted) FlSpot(x(p.date), weighted ? p.best1Rm : p.maxReps.toDouble())];
    final top = weighted ? [for (final p in history) if (p.weighted) FlSpot(x(p.date), p.topWeight)] : <FlSpot>[];
    final ys = [...main, ...top].map((s) => s.y);
    final minY = ys.reduce((a, b) => a < b ? a : b);
    final maxY = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((maxY - minY) * 0.15).clamp(1.0, 20.0);
    final span = x(history.last.date);
    final primary = Theme.of(context).colorScheme.primary;
    return LineChart(LineChartData(
      minY: (minY - pad).floorToDouble().clamp(0, double.infinity),
      maxY: (maxY + pad).ceilToDouble(),
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40, getTitlesWidget: (v, m) => Text(v.toStringAsFixed(0), style: const TextStyle(fontSize: 11)))),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 24,
            interval: (span / 4).clamp(1, 1000).toDouble(),
            getTitlesWidget: (v, m) {
              final d = t0.add(Duration(hours: (v * 24).round()));
              return Text('${d.day}/${d.month}', style: const TextStyle(fontSize: 11));
            },
          ),
        ),
      ),
      lineBarsData: [
        if (top.isNotEmpty)
          LineChartBarData(spots: top, color: accent, barWidth: 2, dashArray: const [6, 4], dotData: const FlDotData(show: false)),
        LineChartBarData(spots: main, color: primary, barWidth: 3, dotData: FlDotData(show: main.length < 40)),
      ],
    ));
  }
}
