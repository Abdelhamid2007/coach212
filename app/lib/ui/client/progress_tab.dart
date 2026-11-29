// Onglet « Progrès » : poids, mensurations, % de masse grasse, photos, bilans hebdomadaires.
import 'package:fl_chart/fl_chart.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/nutrition.dart';
import '../../services/session.dart';
import '../common.dart';

class ProgressTab extends StatelessWidget {
  const ProgressTab({super.key, required this.client, this.coachView = false});
  final ClientData client;
  final bool coachView;

  @override
  Widget build(BuildContext context) {
    final points = client.weightPoints;
    final ma = movingAverage(points);
    final prof = client.profile!;
    double? bodyFat(Map d) {
      if (d['bodyFatNavy'] is num) return (d['bodyFatNavy'] as num).toDouble();
      if (d['waist'] is! num || d['neck'] is! num) return null;
      return navyBodyFat(sex: prof.sex, heightCm: prof.heightCm, waistCm: (d['waist'] as num).toDouble(), neckCm: (d['neck'] as num).toDouble(), hipCm: (d['hips'] as num?)?.toDouble());
    }
    final bf = [
      for (final m in client.measurements)
        if (bodyFat(m['data'] as Map) != null) (DateTime.parse(m['date'] as String), bodyFat(m['data'] as Map)!),
    ];
    final rate = weeklyRate(points.where((p) => DateTime.now().difference(p.date).inDays <= 28).toList());
    final last = client.measurements.isEmpty ? null : client.measurements.last['data'] as Map<String, dynamic>;
    final first = client.measurements.isEmpty ? null : client.measurements.first['data'] as Map<String, dynamic>;

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (client.currentWeight != null) InfoChip(Icons.monitor_weight, '${client.currentWeight!.toStringAsFixed(1)} kg'),
        if (rate != null) InfoChip(Icons.trending_flat, '${rate >= 0 ? '+' : ''}${rate.toStringAsFixed(2)} kg/sem.'),
        if (bf.isNotEmpty) InfoChip(Icons.percent, '${bf.last.$2} % MG (US Navy)'),
        if (first != null && last != null && first['waist'] is num && last['waist'] is num)
          InfoChip(Icons.straighten, 'Taille ${((last['waist'] as num) - (first['waist'] as num)).toStringAsFixed(1)} cm'),
      ]),
      SectionTitle('Poids', trailing: FilledButton.tonalIcon(icon: const Icon(Icons.add), label: const Text('Mesures'), onPressed: () => _addMeasurement(context))),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
          child: SizedBox(
            height: 220,
            child: points.length < 2
                ? const Center(child: Text('Ajoute au moins deux pesées pour voir la courbe.'))
                : _Chart(series: [
                    [for (final p in points) (p.date, p.kg)],
                    [for (final p in ma) (p.date, p.kg)],
                  ], labels: const ['Pesées', 'Moyenne 7 jours']),
          ),
        ),
      ),
      if (bf.length >= 2) ...[
        const SectionTitle('% de masse grasse'),
        Card(child: Padding(padding: const EdgeInsets.fromLTRB(8, 16, 16, 8), child: SizedBox(height: 180, child: _Chart(series: [bf], labels: const ['US Navy'])))),
      ],
      if (client.measurements.isNotEmpty)
        Card(
          child: ExpansionTile(
            title: const Text('Historique des mesures'),
            children: [
              for (final m in client.measurements.reversed.take(30))
                ListTile(
                  dense: true,
                  title: Text(frDate(DateTime.parse(m['date'] as String))),
                  subtitle: Text(_measureText(m['data'] as Map<String, dynamic>)),
                ),
            ],
          ),
        ),
      SectionTitle('Photos', trailing: FilledButton.tonalIcon(icon: const Icon(Icons.add_a_photo), label: const Text('Ajouter'), onPressed: () => _addPhoto(context))),
      _PhotoCompare(client: client),
      SectionTitle('Bilans hebdomadaires', trailing: coachView ? null : FilledButton.tonalIcon(icon: const Icon(Icons.edit_note), label: const Text('Faire mon bilan'), onPressed: () => _checkin(context))),
      if (client.checkins.isEmpty) const Text('Aucun bilan pour le moment.'),
      for (final c in client.checkins.reversed)
        CheckinCard(client: client, checkin: c, coachView: coachView),
      const SizedBox(height: 24),
    ]);
  }

  String _measureText(Map<String, dynamic> d) => [
        if (d['weight'] != null) '${d['weight']} kg',
        if (d['waist'] != null) 'taille ${d['waist']}',
        if (d['neck'] != null) 'cou ${d['neck']}',
        if (d['hips'] != null) 'hanches ${d['hips']}',
        if (d['chest'] != null) 'poitrine ${d['chest']}',
        if (d['arm'] != null) 'bras ${d['arm']}',
        if (d['thigh'] != null) 'cuisse ${d['thigh']}',
        if (d['bodyFatNavy'] != null) '${d['bodyFatNavy']} % MG',
      ].join(' · ');

  Future<void> _addMeasurement(BuildContext context) async {
    final fields = {'weight': 'Poids (kg)', 'waist': 'Tour de taille (cm, au nombril)', 'neck': 'Tour de cou (cm)', 'hips': 'Hanches (cm)', 'chest': 'Poitrine (cm)', 'arm': 'Bras (cm)', 'thigh': 'Cuisse (cm)'};
    final ctrls = {for (final k in fields.keys) k: TextEditingController()};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelles mesures'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in fields.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: TextField(controller: ctrls[e.key], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: e.value)),
                ),
              const Text('Taille + cou (+ hanches pour les femmes) donnent le % de masse grasse.', style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final data = <String, dynamic>{
      for (final e in ctrls.entries)
        if (double.tryParse(e.value.text.replaceAll(',', '.')) != null) e.key: double.parse(e.value.text.replaceAll(',', '.')),
    };
    if (data.isEmpty) return;
    await guard(context, () => client.saveMeasurement(DateTime.now(), data), success: 'Mesures enregistrées');
  }

  Future<void> _addPhoto(BuildContext context) async {
    final pose = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Quelle vue ?'), children: [
        for (final p in const ['face', 'profil', 'dos'])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, p), child: Text(p[0].toUpperCase() + p.substring(1))),
      ]),
    );
    if (pose == null) return;
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1080, maxHeight: 1440, imageQuality: 75);
    if (file == null || !context.mounted) return;
    await guard(context, () async {
      final r = await client.api.uploadPhoto(client.uid, await file.readAsBytes(), file.name, isoDate(DateTime.now()), pose);
      client.photos.add(r);
      await client.load();
    }, success: 'Photo envoyée');
  }

  Future<void> _checkin(BuildContext context) async {
    final scores = {'energy': 3, 'sleep': 3, 'hunger': 3, 'stress': 3, 'adherence': 3};
    const labels = {'energy': 'Énergie', 'sleep': 'Qualité du sommeil', 'hunger': 'Faim', 'stress': 'Stress', 'adherence': 'Respect du plan'};
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Bilan de la semaine'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final k in scores.keys)
                  Row(children: [
                    SizedBox(width: 130, child: Text(labels[k]!)),
                    Expanded(child: Slider(value: scores[k]!.toDouble(), min: 1, max: 5, divisions: 4, label: '${scores[k]}', onChanged: (v) => set(() => scores[k] = v.round()))),
                    Text('${scores[k]}/5'),
                  ]),
                TextField(controller: notes, maxLines: 4, decoration: const InputDecoration(labelText: 'Comment s\'est passée ta semaine ?')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer au coach')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await guard(context, () => client.saveCheckin(DateTime.now(), {...scores, 'weight': client.currentWeight, 'notes': notes.text}), success: 'Bilan envoyé');
  }
}

class CheckinCard extends StatelessWidget {
  const CheckinCard({super.key, required this.client, required this.checkin, this.coachView = false});
  final ClientData client;
  final Map<String, dynamic> checkin;
  final bool coachView;

  @override
  Widget build(BuildContext context) {
    final d = checkin['data'] as Map<String, dynamic>;
    final comment = d['coachComment'] as String?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Semaine du ${frDate(DateTime.parse(checkin['date'] as String))}', style: Theme.of(context).textTheme.titleSmall),
          Text('Énergie ${d['energy']}/5 · Sommeil ${d['sleep']}/5 · Faim ${d['hunger']}/5 · Stress ${d['stress']}/5 · Plan ${d['adherence']}/5${d['weight'] != null ? ' · ${(d['weight'] as num).toStringAsFixed(1)} kg' : ''}'),
          if ((d['notes'] as String?)?.isNotEmpty ?? false) Padding(padding: const EdgeInsets.only(top: 6), child: Text('« ${d['notes']} »')),
          if (comment != null && comment.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: brand.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
              child: Text('Coach : $comment'),
            ),
          if (coachView)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.reply),
                label: Text(comment == null ? 'Commenter' : 'Modifier le commentaire'),
                onPressed: () async {
                  final ctrl = TextEditingController(text: comment);
                  final text = await showDialog<String>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Commentaire du coach'),
                      content: TextField(controller: ctrl, maxLines: 4, autofocus: true),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Enregistrer')),
                      ],
                    ),
                  );
                  if (text == null || !context.mounted) return;
                  await guard(context, () => client.saveCheckin(DateTime.parse(checkin['date'] as String), {...d, 'coachComment': text}));
                },
              ),
            ),
        ]),
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({required this.series, required this.labels});
  final List<List<(DateTime, double)>> series;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final all = series.expand((s) => s).toList();
    final t0 = all.map((e) => e.$1).reduce((a, b) => a.isBefore(b) ? a : b);
    double x(DateTime d) => d.difference(t0).inHours / 24;
    final ys = all.map((e) => e.$2);
    final minY = ys.reduce((a, b) => a < b ? a : b);
    final maxY = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((maxY - minY) * 0.15).clamp(0.5, 10.0);
    final colors = [Theme.of(context).colorScheme.primary.withValues(alpha: 0.4), accent];
    return LineChart(LineChartData(
      minY: (minY - pad).floorToDouble(),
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
            interval: ((x(all.map((e) => e.$1).reduce((a, b) => a.isAfter(b) ? a : b)) / 4).clamp(1, 1000)).toDouble(),
            getTitlesWidget: (v, m) {
              final d = t0.add(Duration(hours: (v * 24).round()));
              return Text('${d.day}/${d.month}', style: const TextStyle(fontSize: 11));
            },
          ),
        ),
      ),
      lineBarsData: [
        for (var i = 0; i < series.length; i++)
          LineChartBarData(
            spots: [for (final p in series[i]) FlSpot(x(p.$1), p.$2)],
            isCurved: i > 0,
            color: colors[i % colors.length],
            barWidth: i == 0 ? 2 : 3,
            dotData: FlDotData(show: i == 0 && series[i].length < 40),
          ),
      ],
    ));
  }
}

class _PhotoCompare extends StatefulWidget {
  const _PhotoCompare({required this.client});
  final ClientData client;
  @override
  State<_PhotoCompare> createState() => _PhotoCompareState();
}

class _PhotoCompareState extends State<_PhotoCompare> {
  String pose = 'face';

  @override
  Widget build(BuildContext context) {
    final photos = widget.client.photos.where((p) => (p['data'] as Map)['pose'] == pose).toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SegmentedButton<String>(
        segments: const [ButtonSegment(value: 'face', label: Text('Face')), ButtonSegment(value: 'profil', label: Text('Profil')), ButtonSegment(value: 'dos', label: Text('Dos'))],
        selected: {pose},
        onSelectionChanged: (v) => setState(() => pose = v.first),
      ),
      const SizedBox(height: 8),
      if (photos.isEmpty)
        const Text('Aucune photo. Ajoute des photos de face, de profil et de dos, avec la même lumière chaque fois.')
      else
        Row(children: [
          for (final p in {photos.first, photos.last})
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(children: [
                  AspectRatio(
                    aspectRatio: 3 / 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network((p['data'] as Map)['url'] as String, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image))),
                    ),
                  ),
                  Text(p == photos.first && photos.length > 1 ? 'Avant · ${p['date']}' : '${p['date']}'),
                ]),
              ),
            ),
        ]),
    ]);
  }
}
