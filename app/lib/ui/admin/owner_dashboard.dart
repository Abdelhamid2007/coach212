// Tableau de bord du propriétaire de Coach212 : utilisateurs, usage, coût de l'IA, paiements et
// blocage de comptes. Réservé au propriétaire (l'API refuse tout autre compte).
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/api.dart';
import '../common.dart';
import 'admin_screen.dart';
import 'platform_screen.dart';

// Couleurs des séries (mêmes rôles partout dans le tableau de bord).
const _cActive = Color(0xFF2F80ED);
const _cSignup = Color(0xFF22A861);
const _cRevenue = Color(0xFF9BC400);
const _cChat = Color(0xFF7B61FF);
const _cPhoto = Color(0xFFF59E0B);
const _cCoach = Color(0xFF0EA5A4);
const statusColors = {'trial': Color(0xFF2F80ED), 'paid': Color(0xFF22A861), 'expired': Color(0xFF9CA3AF), 'blocked': Color(0xFFE5484D), 'coach': Color(0xFF7B61FF), 'admin': Color(0xFF0A0A0A)};
const statusLabels = {'trial': 'Essai', 'paid': 'Payant', 'expired': 'Expiré', 'blocked': 'Bloqué', 'coach': 'Coach', 'admin': 'Admin'};
const _kindLabels = {'chat': 'Chat', 'photo': 'Photos', 'coach': 'Bilan hebdo'};
const _kindColors = {'chat': _cChat, 'photo': _cPhoto, 'coach': _cCoach};

String dh(num v, {int digits = 0}) {
  final s = v.toStringAsFixed(v.abs() < 10 && v != v.roundToDouble() ? 2 : digits).replaceAll('.', ',');
  return '$s DH';
}

String _shortDay(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${int.parse(p[2])}/${int.parse(p[1])}' : iso;
}

String _ago(String? iso) {
  if (iso == null) return 'jamais';
  final d = DateTime.tryParse(iso.replaceFirst(' ', 'T'));
  if (d == null) return iso;
  final days = DateTime.now().difference(d).inDays;
  return days <= 0 ? "aujourd'hui" : days == 1 ? 'hier' : 'il y a $days j';
}

class OwnerDashboard extends StatefulWidget {
  const OwnerDashboard({super.key});
  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  int days = 30;
  Future<Map<String, dynamic>>? future;

  void load() {
    final next = AppScope.of(context).api.ownerSummary(days: days);
    setState(() {
      future = next;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (future == null) load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Coach212 · Propriétaire'),
          actions: [
            IconButton(
              tooltip: 'Coachs (ancien tableau)',
              icon: const Icon(Icons.groups_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen())),
            ),
            IconButton(
              tooltip: 'Réglages de la plateforme',
              icon: const Icon(Icons.tune),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlatformScreen())),
            ),
            IconButton(key: const Key('owner-refresh'), tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: load),
          ],
          bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(icon: Icon(Icons.insights), text: "Vue d'ensemble"),
            Tab(icon: Icon(Icons.auto_awesome), text: 'IA et coûts'),
            Tab(icon: Icon(Icons.people_alt_outlined), text: 'Utilisateurs'),
            Tab(icon: Icon(Icons.payments_outlined), text: 'Paiements'),
          ]),
        ),
        body: TabBarView(children: [
          _summaryTab((s) => _Overview(s: s, days: days, onDays: (d) {
                days = d;
                load();
              })),
          _summaryTab((s) => _AiTab(s: s, onSaved: load)),
          const _UsersTab(),
          const _PaymentsTab(),
        ]),
      ),
    );
  }

  Widget _summaryTab(Widget Function(Map<String, dynamic>) child) => FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return _ErrorView(error: snap.error, onRetry: load);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(onRefresh: () async => load(), child: child(snap.data!));
        },
      );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error is ApiException ? (error as ApiException).message : '$error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Réessayer')),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- Vue d'ensemble

class _Overview extends StatelessWidget {
  const _Overview({required this.s, required this.days, required this.onDays});
  final Map<String, dynamic> s;
  final int days;
  final ValueChanged<int> onDays;

  @override
  Widget build(BuildContext context) {
    final k = s['kpis'] as Map<String, dynamic>;
    final series = (s['series'] as List).cast<Map<String, dynamic>>();
    final margin = (k['mrrDh'] as num) - (k['aiCostMonthDh'] as num);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      Wrap(spacing: 8, children: [
        for (final d in const [7, 30, 90, 365])
          ChoiceChip(key: Key('owner-days-$d'), label: Text(d == 365 ? '1 an' : '$d j'), selected: days == d, onSelected: (_) => onDays(d)),
      ]),
      const SizedBox(height: 12),
      _KpiGrid(tiles: [
        _Kpi('Clients', '${k['clients']}', sub: '+${k['newClients']} sur $days j', icon: Icons.person_add_alt),
        _Kpi('Actifs 7 j', '${k['wau']}', sub: "${k['dau']} aujourd'hui · ${k['mau']} sur 30 j", icon: Icons.bolt),
        _Kpi('Abonnés payants', '${k['paid']}', sub: '${k['trial']} en essai · ${k['expired']} expirés', icon: Icons.workspace_premium_outlined),
        _Kpi('Revenu mensuel', dh(k['mrrDh'] as num), sub: 'MRR estimé', icon: Icons.trending_up, color: _cRevenue),
        _Kpi('Encaissé', dh(k['revenuePeriodDh'] as num), sub: '${dh(k['revenueTotalDh'] as num)} depuis le début', icon: Icons.account_balance_wallet_outlined),
        _Kpi('Coût IA du mois', dh(k['aiCostMonthDh'] as num), sub: '${dh(k['aiCostPerPaidDh'] as num)} par abonné', icon: Icons.memory, color: _cChat),
        _Kpi('Marge du mois', dh(margin), sub: 'MRR moins coût IA', icon: Icons.savings_outlined, color: margin >= 0 ? _cSignup : const Color(0xFFE5484D)),
        _Kpi('Conversion', '${k['conversionPct']} %', sub: 'inscrits devenus payants', icon: Icons.filter_alt_outlined),
      ]),
      if ((k['usersOverCap'] as num) > 0 || (k['usersNearCap'] as num) > 0 || (k['blocked'] as num) > 0 || (k['passwordRequests'] as num) > 0) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if ((k['usersOverCap'] as num) > 0) _Alert(Icons.block, '${k['usersOverCap']} client(s) au plafond IA', const Color(0xFFE5484D)),
          if ((k['usersNearCap'] as num) > 0) _Alert(Icons.warning_amber, '${k['usersNearCap']} client(s) à plus de 80 % du plafond', _cPhoto),
          if ((k['blocked'] as num) > 0) _Alert(Icons.person_off_outlined, '${k['blocked']} compte(s) bloqué(s)', Colors.grey),
          if ((k['passwordRequests'] as num) > 0) _Alert(Icons.lock_reset, '${k['passwordRequests']} demande(s) de mot de passe', _cActive),
        ]),
      ],
      _ChartCard(
        title: 'Utilisateurs actifs et inscriptions',
        legend: const {'Actifs': _cActive, 'Inscriptions': _cSignup},
        child: _DailyChart(series: series, lines: const {'active': _cActive, 'signups': _cSignup}),
      ),
      _ChartCard(
        title: 'Revenu encaissé par jour',
        legend: const {'DH': _cRevenue},
        child: _DailyChart(series: series, bars: const {'revenueDh': _cRevenue}),
      ),
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 640;
        final pie = _ChartCard(title: 'Statut des clients', child: _StatusPie(split: (s['statusSplit'] as Map).cast<String, dynamic>()));
        final funnel = _ChartCard(title: 'Parcours client', child: _Funnel(steps: (s['funnel'] as List).cast<Map<String, dynamic>>()));
        return wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: pie), const SizedBox(width: 12), Expanded(child: funnel)]) : Column(children: [pie, funnel]);
      }),
      _ChartCard(title: 'Langue des clients', child: _Bars(values: (s['langs'] as Map).map((k, v) => MapEntry({'fr': 'Français', 'ar': 'العربية', 'en': 'English', 'dar': 'Darija'}[k] ?? '$k', (v as num).toDouble())))),
    ]);
  }
}

class _Kpi {
  const _Kpi(this.label, this.value, {this.sub, required this.icon, this.color});
  final String label, value;
  final String? sub;
  final IconData icon;
  final Color? color;
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.tiles});
  final List<_Kpi> tiles;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 560 ? 3 : 2;
      final w = (c.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final k in tiles)
          SizedBox(
            width: w,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(k.icon, size: 18, color: k.color ?? cs.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(child: Text(k.label, style: t.labelMedium?.copyWith(color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 6),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(k.value, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
                  if (k.sub != null) Text(k.sub!, style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
          ),
      ]);
    });
  }
}

class _Alert extends StatelessWidget {
  const _Alert(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Chip(avatar: Icon(icon, size: 18, color: color), label: Text(text), side: BorderSide(color: color.withValues(alpha: 0.5)));
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.legend = const {}, this.height = 220});
  final String title;
  final Widget child;
  final Map<String, Color> legend;
  final double height;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (legend.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 14, children: [
                for (final e in legend.entries)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: e.value, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 5),
                    Text(e.key, style: Theme.of(context).textTheme.bodySmall),
                  ]),
              ]),
            ],
            const SizedBox(height: 12),
            SizedBox(height: height, child: child),
          ]),
        ),
      );
}

/// Séries par jour : barres (empilées si plusieurs) et courbes, avec infobulles.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.series, this.lines = const {}, this.bars = const {}});
  final List<Map<String, dynamic>> series;
  final Map<String, Color> lines;
  final Map<String, Color> bars;

  double _v(Map<String, dynamic> r, String k) => ((r[k] as num?) ?? 0).toDouble();

  @override
  Widget build(BuildContext context) {
    final n = series.length;
    double maxY = 0;
    for (final r in series) {
      maxY = math.max(maxY, bars.keys.fold<double>(0, (s, k) => s + _v(r, k)));
      for (final k in lines.keys) {
        maxY = math.max(maxY, _v(r, k));
      }
    }
    maxY = maxY <= 0 ? 1 : maxY * 1.15;
    final interval = (n / 5).ceilToDouble().clamp(1, 1000).toDouble();
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final titles = FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 40,
          getTitlesWidget: (v, m) => v == m.max ? const SizedBox.shrink() : Text(v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(v < 10 && v != v.roundToDouble() ? 1 : 0), style: TextStyle(fontSize: 10, color: muted)),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 22,
          interval: interval,
          getTitlesWidget: (v, m) {
            final i = v.round();
            if (i < 0 || i >= n || v != i.toDouble()) return const SizedBox.shrink();
            return Text(_shortDay(series[i]['day'] as String), style: TextStyle(fontSize: 10, color: muted));
          },
        ),
      ),
    );
    final grid = FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: muted.withValues(alpha: 0.15), strokeWidth: 1));
    final barW = math.max(2.0, math.min(14.0, 260 / math.max(n, 1)));
    final barChart = bars.isEmpty
        ? null
        : BarChart(BarChartData(
            maxY: maxY,
            minY: 0,
            alignment: BarChartAlignment.spaceAround,
            gridData: grid,
            borderData: FlBorderData(show: false),
            titlesData: titles,
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                  '${_shortDay(series[g.x]['day'] as String)}\n${bars.keys.map((k) => '${_label(k)} : ${_fmt(_v(series[g.x], k))}').join('\n')}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < n; i++)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: bars.keys.fold<double>(0, (s, k) => s + _v(series[i], k)),
                    width: barW,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(barW / 3)),
                    color: bars.length == 1 ? bars.values.first : null,
                    rodStackItems: bars.length == 1
                        ? const []
                        : () {
                            var from = 0.0;
                            return [
                              for (final e in bars.entries)
                                () {
                                  final to = from + _v(series[i], e.key);
                                  final item = BarChartRodStackItem(from, to, e.value);
                                  from = to;
                                  return item;
                                }(),
                            ];
                          }(),
                  ),
                ]),
            ],
          ));
    final lineChart = lines.isEmpty
        ? null
        : LineChart(LineChartData(
            minX: -0.5,
            maxX: n - 0.5,
            minY: 0,
            maxY: maxY,
            gridData: grid,
            borderData: FlBorderData(show: false),
            titlesData: titles,
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem('${_label(lines.keys.elementAt(s.barIndex))} ${_shortDay(series[s.x.round()]['day'] as String)} : ${_fmt(s.y)}', TextStyle(color: lines.values.elementAt(s.barIndex), fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            lineBarsData: [
              for (final e in lines.entries)
                LineChartBarData(
                  spots: [for (var i = 0; i < n; i++) FlSpot(i.toDouble(), _v(series[i], e.key))],
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: e.value,
                  barWidth: 2.5,
                  dotData: FlDotData(show: n <= 14),
                  belowBarData: BarAreaData(show: lines.length == 1, color: e.value.withValues(alpha: 0.12)),
                ),
            ],
          ));
    // Courbes et barres ne se superposent pas : les courbes l'emportent si les deux sont demandées.
    return lineChart ?? barChart!;
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(v < 1 ? 3 : 2).replaceAll('.', ',');
  static String _label(String k) =>
      const {'signups': 'Inscriptions', 'active': 'Actifs', 'revenueDh': 'DH', 'aiChatDh': 'Chat', 'aiPhotoDh': 'Photos', 'aiCoachDh': 'Bilan', 'costDh': 'DH'}[k] ?? k;
}

class _StatusPie extends StatelessWidget {
  const _StatusPie({required this.split});
  final Map<String, dynamic> split;
  @override
  Widget build(BuildContext context) {
    final entries = split.entries.where((e) => (e.value as num) > 0).toList();
    final total = entries.fold<num>(0, (s, e) => s + (e.value as num));
    if (total == 0) return const Center(child: Text('Aucun client pour le moment'));
    return Row(children: [
      Expanded(
        child: PieChart(PieChartData(
          sectionsSpace: 2,
          centerSpaceRadius: 42,
          sections: [
            for (final e in entries)
              PieChartSectionData(
                value: (e.value as num).toDouble(),
                color: statusColors[e.key] ?? Colors.grey,
                radius: 46,
                title: '${((e.value as num) / total * 100).round()} %',
                titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
              ),
          ],
        )),
      ),
      const SizedBox(width: 12),
      Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: statusColors[e.key], shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('${statusLabels[e.key] ?? e.key} · ${e.value}'),
            ]),
          ),
      ]),
    ]);
  }
}

class _Funnel extends StatelessWidget {
  const _Funnel({required this.steps});
  final List<Map<String, dynamic>> steps;
  static const labels = {'signup': 'Inscrits', 'onboarded': 'Profil rempli', 'active30': 'Actifs 30 j', 'paid': 'Ont payé'};
  @override
  Widget build(BuildContext context) {
    final top = math.max(1, (steps.first['n'] as num).toInt());
    final cs = Theme.of(context).colorScheme;
    return Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      for (final (i, st) in steps.indexed)
        Row(children: [
          SizedBox(width: 96, child: Text(labels[st['step']] ?? '${st['step']}', style: Theme.of(context).textTheme.bodySmall)),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final f = ((st['n'] as num) / top).clamp(0.0, 1.0).toDouble();
              return Stack(children: [
                Container(height: 28, decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(8))),
                Container(
                  height: 28,
                  width: math.max(4, c.maxWidth * f),
                  decoration: BoxDecoration(color: Color.lerp(_cActive, _cSignup, i / math.max(1, steps.length - 1)), borderRadius: BorderRadius.circular(8)),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Align(alignment: Alignment.centerLeft, child: Text('${st['n']} · ${(f * 100).round()} %', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                  ),
                ),
              ]);
            }),
          ),
        ]),
    ]);
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.values});
  final Map<String, double> values;
  static const color = _cActive;
  @override
  Widget build(BuildContext context) {
    final entries = values.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) return const Center(child: Text('Pas encore de données'));
    final top = entries.first.value <= 0 ? 1.0 : entries.first.value;
    return ListView(physics: const NeverScrollableScrollPhysics(), children: [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            SizedBox(width: 90, child: Text(e.key, overflow: TextOverflow.ellipsis)),
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: e.value / top, minHeight: 14, color: color, backgroundColor: color.withValues(alpha: 0.12)))),
            SizedBox(width: 44, child: Text(e.value.toStringAsFixed(0), textAlign: TextAlign.end)),
          ]),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- IA et coûts

class _AiTab extends StatefulWidget {
  const _AiTab({required this.s, required this.onSaved});
  final Map<String, dynamic> s;
  final VoidCallback onSaved;
  @override
  State<_AiTab> createState() => _AiTabState();
}

class _AiTabState extends State<_AiTab> {
  late final cap = TextEditingController(text: '${(widget.s['budget'] as Map)['capDh']}');
  late final fx = TextEditingController(text: '${(widget.s['budget'] as Map)['usdMad']}');

  @override
  void dispose() {
    cap.dispose();
    fx.dispose();
    super.dispose();
  }

  Future<void> save() => guard(context, () async {
        final c = num.tryParse(cap.text.replaceAll(',', '.'));
        final f = num.tryParse(fx.text.replaceAll(',', '.'));
        if (c == null || f == null) throw ApiException('Entre des nombres valides');
        await AppScope.of(context).api.ownerSetAiBudget(capDh: c, usdMad: f);
        widget.onSaved();
      }, success: 'Plafond enregistré');

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final k = s['kpis'] as Map<String, dynamic>;
    final b = s['budget'] as Map<String, dynamic>;
    final byKind = (s['aiByKind'] as Map).cast<String, dynamic>();
    final series = (s['series'] as List).cast<Map<String, dynamic>>();
    final top = (s['topAiUsers'] as List).cast<Map<String, dynamic>>();
    final t = Theme.of(context).textTheme;
    final price = ((s['prices'] as Map)['month'] as num);
    return ListView(key: const Key('owner-ai-list'), padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      _KpiGrid(tiles: [
        _Kpi('Coût IA ce mois', dh(k['aiCostMonthDh'] as num), sub: 'tous les clients', icon: Icons.memory, color: _cChat),
        _Kpi('Coût sur la période', dh(k['aiCostPeriodDh'] as num), sub: '${s['days']} derniers jours', icon: Icons.calendar_month),
        _Kpi('Par abonné payant', dh(k['aiCostPerPaidDh'] as num), sub: 'sur un abonnement de ${dh(price)}', icon: Icons.person_outline),
        _Kpi('Plafond par client', dh(b['capDh'] as num), sub: '${((b['capDh'] as num) / price * 100).round()} % du prix mensuel', icon: Icons.shield_outlined, color: _cSignup),
      ]),
      _ChartCard(
        title: 'Coût de l\'IA par jour (DH)',
        legend: const {'Chat': _cChat, 'Photos': _cPhoto, 'Bilan hebdo': _cCoach},
        child: _DailyChart(series: series, bars: const {'aiChatDh': _cChat, 'aiPhotoDh': _cPhoto, 'aiCoachDh': _cCoach}),
      ),
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Par fonction (${s['days']} j)', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final e in byKind.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(backgroundColor: (_kindColors[e.key] ?? Colors.grey).withValues(alpha: 0.15), child: Icon(const {'chat': Icons.chat_bubble_outline, 'photo': Icons.photo_camera_outlined, 'coach': Icons.event_repeat}[e.key] ?? Icons.memory, color: _kindColors[e.key])),
                title: Text(_kindLabels[e.key] ?? e.key),
                subtitle: Text('${(e.value as Map)['calls']} appels · ${_tokens((e.value as Map)['inputTokens'] as num)} jetons lus · ${_tokens((e.value as Map)['outputTokens'] as num)} écrits'),
                trailing: Text(dh((e.value as Map)['costDh'] as num), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
        ),
      ),
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Plus gros consommateurs ce mois', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            if (top.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text("Aucun appel à l'IA ce mois-ci.")),
            for (final u in top)
              InkWell(
                onTap: () => openOwnerUser(context, u['id'] as String),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${u['name']}', style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                      Text('${dh(u['costDh'] as num)} · ${u['calls']} appels'),
                    ]),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: ((u['capPct'] as num) / 100).clamp(0, 1).toDouble(),
                        minHeight: 8,
                        color: (u['capPct'] as num) >= 100 ? const Color(0xFFE5484D) : (u['capPct'] as num) >= 80 ? _cPhoto : _cSignup,
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    Text('${u['capPct']} % du plafond', style: t.bodySmall),
                  ]),
                ),
              ),
          ]),
        ),
      ),
      _ModelsCard(models: (s['models'] as Map).cast<String, dynamic>(), onSaved: widget.onSaved),
      Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Plafond IA par client et par mois', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'Au-delà, le chat et l\'analyse de photo sont mis en pause jusqu\'au 1er du mois (le plan, les séances et le bilan hebdo continuent). '
              'Le coût est estimé d\'après les jetons et le prix public du modèle, converti au taux ci-dessous.',
              style: t.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(key: const Key('owner-cap'), controller: cap, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Plafond (DH)', border: OutlineInputBorder()))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: fx, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '1 USD = ? DH', border: OutlineInputBorder()))),
            ]),
            const SizedBox(height: 10),
            FilledButton(key: const Key('owner-cap-save'), onPressed: save, child: const Text('Enregistrer')),
          ]),
        ),
      ),
    ]);
  }

  static String _tokens(num n) => n >= 1e6 ? '${(n / 1e6).toStringAsFixed(1)} M' : n >= 1e3 ? '${(n / 1e3).toStringAsFixed(0)} k' : '$n';
}

// ---------------------------------------------------------------- Utilisateurs

class _UsersTab extends StatefulWidget {
  const _UsersTab();
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> with AutomaticKeepAliveClientMixin {
  String q = '';
  String? status;
  int page = 0;
  Future<Map<String, dynamic>>? future;

  @override
  bool get wantKeepAlive => true;

  void load() {
    final next = AppScope.of(context).api.ownerUsers(q: q, status: status, page: page);
    setState(() {
      future = next;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (future == null) load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: TextField(
          key: const Key('owner-search'),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Nom ou email', border: OutlineInputBorder(), isDense: true),
          onSubmitted: (v) {
            q = v;
            page = 0;
            load();
          },
        ),
      ),
      SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
          for (final s in const [null, 'trial', 'paid', 'expired', 'blocked'])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(s == null ? 'Tous' : statusLabels[s]!),
                selected: status == s,
                onSelected: (_) {
                  status = s;
                  page = 0;
                  load();
                },
              ),
            ),
        ]),
      ),
      Expanded(
        child: FutureBuilder<Map<String, dynamic>>(
          future: future,
          builder: (context, snap) {
            if (snap.hasError) return _ErrorView(error: snap.error, onRetry: load);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final d = snap.data!;
            final users = (d['users'] as List).cast<Map<String, dynamic>>();
            final total = d['total'] as int;
            final cap = d['capDh'] as num;
            return RefreshIndicator(
              onRefresh: () async => load(),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('$total compte(s)', style: Theme.of(context).textTheme.bodySmall)),
                if (users.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Aucun compte trouvé'))),
                for (final u in users)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      key: Key('owner-user-${u['id']}'),
                      onTap: () async {
                        await openOwnerUser(context, u['id'] as String);
                        load();
                      },
                      leading: CircleAvatar(
                        backgroundColor: (statusColors[u['status']] ?? Colors.grey).withValues(alpha: 0.15),
                        child: Text('${u['name']}'.isEmpty ? '?' : '${u['name']}'.substring(0, 1).toUpperCase(), style: TextStyle(color: statusColors[u['status']], fontWeight: FontWeight.w800)),
                      ),
                      title: Text('${u['name']}', overflow: TextOverflow.ellipsis),
                      subtitle: Text('${u['email']}\nActif ${_ago(u['lastActive'] as String?)} · IA ${dh(u['aiCostMonthDh'] as num)} / ${dh(cap)}', maxLines: 2),
                      isThreeLine: true,
                      trailing: _StatusChip(u['status'] as String),
                    ),
                  ),
                if (total > 50)
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(onPressed: page == 0 ? null : () { page--; load(); }, icon: const Icon(Icons.chevron_left)),
                    Text('Page ${page + 1} / ${(total / 50).ceil()}'),
                    IconButton(onPressed: (page + 1) * 50 >= total ? null : () { page++; load(); }, icon: const Icon(Icons.chevron_right)),
                  ]),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = statusColors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(statusLabels[status] ?? status, style: TextStyle(color: status == 'admin' ? null : c, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

Future<void> openOwnerUser(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => OwnerUserScreen(userId: id)));

class OwnerUserScreen extends StatefulWidget {
  const OwnerUserScreen({super.key, required this.userId});
  final String userId;
  @override
  State<OwnerUserScreen> createState() => _OwnerUserScreenState();
}

class _OwnerUserScreenState extends State<OwnerUserScreen> {
  Future<Map<String, dynamic>>? future;
  void load() {
    final next = AppScope.of(context).api.ownerUser(widget.userId);
    setState(() {
      future = next;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (future == null) load();
  }

  Future<void> block(Map<String, dynamic> u) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Bloquer ${u['name']} ?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Le compte ne pourra plus se connecter ni utiliser l\'app. Ses données sont gardées et tu peux le débloquer à tout moment.'),
          const SizedBox(height: 12),
          TextField(key: const Key('owner-block-reason'), controller: reason, decoration: const InputDecoration(labelText: 'Raison (interne)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(key: const Key('owner-block-confirm'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE5484D)), onPressed: () => Navigator.pop(ctx, true), child: const Text('Bloquer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await guard(context, () => AppScope.of(context).api.ownerBlock(widget.userId, reason.text), success: 'Compte bloqué');
    load();
  }

  Future<void> unblock() async {
    await guard(context, () => AppScope.of(context).api.ownerUnblock(widget.userId), success: 'Compte débloqué');
    load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fiche utilisateur')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return _ErrorView(error: snap.error, onRetry: load);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final u = snap.data!;
          final t = Theme.of(context).textTheme;
          final ai = u['ai'] as Map<String, dynamic>;
          final plan = u['plan'] as Map<String, dynamic>?;
          final orders = (u['orders'] as List).cast<Map<String, dynamic>>();
          final activity = (u['activity'] as Map).cast<String, dynamic>();
          final blocked = u['blockedAt'] != null;
          return ListView(key: const Key('owner-user-detail'), padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${u['name']}', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  SelectableText('${u['email']}'),
                  Text('Inscrit le ${'${u['createdAt']}'.substring(0, 10)} · langue ${u['lang']}', style: t.bodySmall),
                ]),
              ),
              _StatusChip(u['status'] as String),
            ]),
            if (blocked)
              Card(
                color: const Color(0xFFE5484D).withValues(alpha: 0.1),
                margin: const EdgeInsets.only(top: 12),
                child: ListTile(
                  leading: const Icon(Icons.block, color: Color(0xFFE5484D)),
                  title: Text('Bloqué depuis le ${'${u['blockedAt']}'.substring(0, 10)}'),
                  subtitle: u['blockedReason'] == null ? null : Text('${u['blockedReason']}'),
                ),
              ),
            if (plan != null)
              Card(
                margin: const EdgeInsets.only(top: 12),
                child: ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(plan['paid'] == true ? 'Abonné jusqu\'au ${plan['paidUntil']}' : plan['active'] == true ? 'Essai jusqu\'au ${plan['trialUntil']}' : 'Accès terminé le ${plan['accessUntil']}'),
                  subtitle: Text('Accès jusqu\'au ${plan['accessUntil']}'),
                ),
              ),
            _KpiGrid(tiles: [
              _Kpi('IA ce mois', dh(ai['monthCostDh'] as num), sub: 'plafond ${dh(ai['capDh'] as num)}', icon: Icons.memory, color: _cChat),
              _Kpi('Appels IA 30 j', '${(ai['byKind'] as Map).values.fold<num>(0, (s, v) => s + (v as num))}',
                  sub: (ai['byKind'] as Map).entries.map((e) => '${_kindLabels[e.key]} ${e.value}').join(' · '), icon: Icons.auto_awesome),
              _Kpi('Saisies 30 j', '${activity.values.fold<num>(0, (s, v) => s + (v as num))}', sub: activity.entries.map((e) => '${e.key} ${e.value}').join(' · '), icon: Icons.edit_note),
            ]),
            _ChartCard(title: 'Coût IA par jour (DH)', height: 160, child: _DailyChart(series: (ai['series'] as List).cast<Map<String, dynamic>>(), bars: const {'costDh': _cChat})),
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Paiements', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  if (orders.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Aucun paiement')),
                  for (final o in orders) _OrderTile(o: o),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (u['isAdmin'] != true)
              blocked
                  ? OutlinedButton.icon(key: const Key('owner-unblock'), onPressed: unblock, icon: const Icon(Icons.lock_open), label: const Text('Débloquer le compte'))
                  : OutlinedButton.icon(
                      key: const Key('owner-block'),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE5484D)),
                      onPressed: () => block(u),
                      icon: const Icon(Icons.block),
                      label: const Text('Bloquer le compte'),
                    ),
          ]);
        },
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.o, this.showUser = false});
  final Map<String, dynamic> o;
  final bool showUser;
  @override
  Widget build(BuildContext context) {
    final color = switch (o['status']) { 'paid' => _cSignup, 'failed' => const Color(0xFFE5484D), 'open' => _cPhoto, _ => Colors.grey };
    final label = switch (o['status']) { 'paid' => 'Payé', 'failed' => 'Échoué', 'open' => 'En cours', 'expired' => 'Abandonné', _ => '${o['status']}' };
    final user = o['user'] as Map<String, dynamic>?;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: showUser && user?['id'] != null ? () => openOwnerUser(context, user!['id'] as String) : null,
      leading: Icon(o['provider'] == 'cmi' ? Icons.credit_card : Icons.payment, color: color),
      title: Text('${dh(o['amountDh'] as num)} · ${o['months'] == 12 ? '1 an' : '${o['months']} mois'}${o['test'] == true ? ' · TEST' : ''}'),
      subtitle: Text([
        if (showUser && user != null) '${user['name']}',
        '${o['provider']}'.toUpperCase(),
        '${o['createdAt']}'.substring(0, 16),
        if (o['error'] != null) '${o['error']}',
      ].join(' · ')),
      trailing: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
    );
  }
}

// ---------------------------------------------------------------- Paiements

class _PaymentsTab extends StatefulWidget {
  const _PaymentsTab();
  @override
  State<_PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends State<_PaymentsTab> with AutomaticKeepAliveClientMixin {
  int page = 0;
  Future<Map<String, dynamic>>? future;

  @override
  bool get wantKeepAlive => true;

  void load() {
    final next = AppScope.of(context).api.ownerPayments(page: page);
    setState(() {
      future = next;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (future == null) load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return _ErrorView(error: snap.error, onRetry: load);
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = (snap.data!['payments'] as List).cast<Map<String, dynamic>>();
        final paid = list.where((o) => o['status'] == 'paid' && o['test'] != true);
        final failed = list.where((o) => o['status'] == 'failed').length;
        return RefreshIndicator(
          onRefresh: () async => load(),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            _KpiGrid(tiles: [
              _Kpi('Payés (page)', '${paid.length}', sub: dh(paid.fold<num>(0, (s, o) => s + (o['amountDh'] as num))), icon: Icons.check_circle_outline, color: _cSignup),
              _Kpi('Échoués (page)', '$failed', sub: 'carte refusée ou annulée', icon: Icons.error_outline, color: const Color(0xFFE5484D)),
            ]),
            const SizedBox(height: 8),
            if (list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Aucun paiement pour le moment'))),
            for (final o in list) Card(margin: const EdgeInsets.only(bottom: 6), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _OrderTile(o: o, showUser: true))),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: page == 0 ? null : () { page--; load(); }, icon: const Icon(Icons.chevron_left)),
              Text('Page ${page + 1}'),
              IconButton(onPressed: snap.data!['more'] == true ? () { page++; load(); } : null, icon: const Icon(Icons.chevron_right)),
            ]),
          ]),
        );
      },
    );
  }
}

const _modelLabels = {
  'claude-opus-5-5': 'Le plus puissant (Opus)',
  'claude-sonnet-5-5': 'Intermédiaire (Sonnet) · ~2× moins cher',
  'claude-haiku-5-5': 'Léger (Haiku) · ~40× moins cher',
};

/// Modèle IA de chaque fonction, changeable sans nouvelle version de l'app.
class _ModelsCard extends StatefulWidget {
  const _ModelsCard({required this.models, required this.onSaved});
  final Map<String, dynamic> models;
  final VoidCallback onSaved;
  @override
  State<_ModelsCard> createState() => _ModelsCardState();
}

class _ModelsCardState extends State<_ModelsCard> {
  late final values = {for (final k in const ['chat', 'photo', 'coach']) k: '${widget.models[k]}'};

  Future<void> save() => guard(context, () async {
        await AppScope.of(context).api.ownerSetAiModels(values);
        widget.onSaved();
      }, success: 'Modèles enregistrés');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final choices = (widget.models['choices'] as List).cast<String>();
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Modèle IA par fonction', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Change sans nouvelle version de l\'app. Compare ensuite la qualité et le coût dans cet onglet.', style: t.bodySmall),
          for (final k in const ['photo', 'chat', 'coach']) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: Key('owner-model-$k'),
              initialValue: choices.contains(values[k]) ? values[k] : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: _kindLabels[k], border: const OutlineInputBorder()),
              items: [for (final m in choices) DropdownMenuItem(value: m, child: Text(_modelLabels[m] ?? m, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => values[k] = v ?? values[k]!),
            ),
          ],
          const SizedBox(height: 10),
          FilledButton(key: const Key('owner-models-save'), onPressed: save, child: const Text('Enregistrer les modèles')),
        ]),
      ),
    );
  }
}
