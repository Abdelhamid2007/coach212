// Graphe « Calories brûlées » : marche (pas) + entraînement, par jour, semaine ou mois.
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/energy.dart';
import '../../services/session.dart';
import '../common.dart';

/// Couleur de l'entraînement dans le graphe (la marche garde la couleur des pas).
const trainingBurnColor = saffron;

String _periodLabel(BurnPeriod p) => switch (p) {
      BurnPeriod.week => tr('7 jours'),
      BurnPeriod.twoWeeks => tr('15 jours'),
      BurnPeriod.month => tr('30 jours'),
      BurnPeriod.quarter => tr('3 mois'),
      BurnPeriod.year => tr('1 an'),
    };

String _fmt(num n) => n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

class BurnChartCard extends StatefulWidget {
  const BurnChartCard({super.key, required this.client, this.now});
  final ClientData client;
  /// Pour les tests : jour affiché en dernier.
  final DateTime? now;

  @override
  State<BurnChartCard> createState() => _BurnChartCardState();
}

class _BurnChartCardState extends State<BurnChartCard> {
  BurnPeriod _period = BurnPeriod.week;

  String _barLabel(BurnDay d) {
    if (_period.groupDays == 0) return monthsFr[d.date.month - 1];
    return '${d.date.day}/${d.date.month}';
  }

  String _barTitle(BurnDay d) {
    if (_period.groupDays == 0) return '${monthsFr[d.date.month - 1]} ${d.date.year}';
    if (d.days > 1) {
      final e = d.date.add(Duration(days: d.days - 1));
      return tr('Du ${d.date.day}/${d.date.month} au ${e.day}/${e.month}');
    }
    return frDate(d.date);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final kg = c.profileWithLatestWeight.weightKg;
    final data = burnHistory(weightKg: kg, logs: c.dayLogs, sessions: c.sessions, today: widget.now ?? DateTime.now(), period: _period);
    final walk = data.fold(0.0, (a, d) => a + d.walkKcal);
    final training = data.fold(0.0, (a, d) => a + d.trainingKcal);
    final total = walk + training;
    final perDay = total / _period.days;
    final best = data.isEmpty ? null : data.reduce((a, b) => b.total > a.total ? b : a);
    final maxY = math.max(100.0, (best?.total ?? 0) * 1.15);
    final step = (maxY / 4 / 50).ceil() * 50.0;
    final n = data.length;
    final barW = math.max(4.0, math.min(22.0, 240 / math.max(n, 1)));
    final labelEvery = n <= 8 ? 1 : (n / 6).ceil();
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Card(
      key: const Key('burn-chart'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const IconBadge(Icons.local_fire_department, color: trainingBurnColor, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Calories brûlées'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text(tr('Marche (pas) + entraînement, en plus du repos'), style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in BurnPeriod.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      key: Key('burn-period-${p.name}'),
                      label: Text(_periodLabel(p)),
                      selected: p == _period,
                      onSelected: (_) => setState(() => _period = p),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              InfoChip(Icons.local_fire_department, tr('${_fmt(total)} kcal au total'), color: trainingBurnColor),
              InfoChip(Icons.today, tr('${_fmt(perDay)} kcal / jour en moyenne')),
            ]),
            const SizedBox(height: 14),
            SizedBox(
              height: 200,
              child: total <= 0
                  ? Center(
                      child: Text(
                        tr('Pas encore de pas ni de séance sur cette période.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    )
                  : BarChart(BarChartData(
                      minY: 0,
                      maxY: maxY,
                      alignment: BarChartAlignment.spaceAround,
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: step,
                        getDrawingHorizontalLine: (_) => FlLine(color: muted.withValues(alpha: 0.15), strokeWidth: 1),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 40,
                            interval: step,
                            getTitlesWidget: (v, m) => v == m.max ? const SizedBox.shrink() : Text(_fmt(v), style: const TextStyle(fontSize: 11)),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            getTitlesWidget: (v, m) {
                              final i = v.toInt();
                              if (i < 0 || i >= n || (n - 1 - i) % labelEvery != 0) return const SizedBox.shrink();
                              return Padding(padding: const EdgeInsets.only(top: 4), child: Text(_barLabel(data[i]), style: const TextStyle(fontSize: 10)));
                            },
                          ),
                        ),
                      ),
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => ink,
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItem: (g, gi, rod, ri) {
                            final d = data[g.x];
                            return BarTooltipItem(
                              '${_barTitle(d)}\n${tr('${_fmt(d.total)} kcal')}\n'
                              '${tr('Marche : ${_fmt(d.walkKcal)} kcal')}\n${tr('Entraînement : ${_fmt(d.trainingKcal)} kcal')}',
                              const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            );
                          },
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < n; i++)
                          BarChartGroupData(x: i, barRods: [
                            BarChartRodData(
                              toY: data[i].total,
                              width: barW,
                              borderRadius: BorderRadius.vertical(top: Radius.circular(barW / 3)),
                              rodStackItems: [
                                BarChartRodStackItem(0, data[i].walkKcal, stepsColor),
                                BarChartRodStackItem(data[i].walkKcal, data[i].total, trainingBurnColor),
                              ],
                            ),
                          ]),
                      ],
                    )),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 6, children: [
              _Legend(stepsColor, tr('Marche ${_fmt(walk)} kcal')),
              _Legend(trainingBurnColor, tr('Entraînement ${_fmt(training)} kcal')),
            ]),
            if (best != null && best.total > 0) ...[
              const SizedBox(height: 6),
              Text(
                _period.groupDays == 1
                    ? tr('Meilleur jour : ${_barTitle(best)} (${_fmt(best.total)} kcal)')
                    : tr('Meilleure période : ${_barTitle(best)} (${_fmt(best.total)} kcal)'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]);
}
