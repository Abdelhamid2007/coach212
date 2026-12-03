// Bilan hebdomadaire assisté (vue coach) : résumé automatique, photos avant/après et brouillon de réponse.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/weekly_review.dart';
import '../../services/session.dart';
import '../common.dart';
import '../guides.dart';

/// Les 7 jours qui finissent le jour `end` (inclus), comparés aux objectifs de chaque jour.
List<ReviewDay> reviewDays(ClientData client, DateTime end) => [
      for (var i = 6; i >= 0; i--)
        () {
          final d = end.subtract(Duration(days: i));
          final key = isoDate(d);
          final log = client.dayLog(key);
          final t = client.targets(d);
          final eaten = client.eatenOn(key);
          return ReviewDay(
            date: d,
            foodLogged: client.foodsOn(key).isNotEmpty,
            kcal: eaten.kcal,
            kcalTarget: t.kcal,
            protein: eaten.protein,
            proteinTarget: t.proteinG,
            sessionPlanned: client.dayContext(d).training,
            sessionDone: log['workoutDone'] == true,
            steps: (log['steps'] as num?)?.toInt(),
            stepsTarget: t.steps,
            waterMl: (log['waterMl'] as num?)?.toInt(),
            waterTarget: t.waterMl,
          );
        }(),
    ];

/// Calcule le résumé du bilan à partir des données déjà chargées du client.
WeeklyReview reviewForCheckin(ClientData client, Map<String, dynamic> checkin, {String clientName = ''}) {
  final end = DateTime.parse(checkin['date'] as String);
  final days = reviewDays(client, end);
  return buildWeeklyReview(
    end: end,
    goal: client.profile!.goal,
    weights: client.weightPoints,
    measurements: client.measurements,
    days: days,
    checkin: checkin['data'] as Map<String, dynamic>,
    firstName: clientName,
  );
}

/// Photos « avant » (première photo de chaque vue) et « après » (photo de la semaine du bilan).
Map<BodyView, (Map<String, dynamic>?, Map<String, dynamic>?)> beforeAfterPhotos(ClientData client, DateTime end) {
  final endIso = isoDate(end);
  final startIso = isoDate(end.subtract(const Duration(days: 6)));
  final sorted = [...client.photos]..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
  final out = <BodyView, (Map<String, dynamic>?, Map<String, dynamic>?)>{};
  for (final v in BodyView.values) {
    final ofView = [for (final p in sorted) if (BodyView.fromPose((p['data'] as Map)['pose'] as String?) == v && (p['date'] as String).compareTo(endIso) <= 0) p];
    final after = ofView.where((p) => (p['date'] as String).compareTo(startIso) >= 0).lastOrNull;
    final before = ofView.firstOrNull;
    out[v] = (before != null && before != after ? before : null, after);
  }
  return out;
}

class WeeklyReviewCard extends StatefulWidget {
  const WeeklyReviewCard({super.key, required this.client, required this.checkin, this.clientName = ''});
  final ClientData client;
  final Map<String, dynamic> checkin;
  final String clientName;
  @override
  State<WeeklyReviewCard> createState() => _WeeklyReviewCardState();
}

class _WeeklyReviewCardState extends State<WeeklyReviewCard> {
  BodyView view = BodyView.face;

  @override
  Widget build(BuildContext context) {
    final r = reviewForCheckin(widget.client, widget.checkin, clientName: widget.clientName);
    final photos = beforeAfterPhotos(widget.client, r.end);
    final (before, after) = photos[view]!;
    final hasPhotos = photos.values.any((e) => e.$1 != null || e.$2 != null);
    final trendColor = switch (r.trend) {
      ReviewTrend.good => stepsColor,
      ReviewTrend.slow => waterColor,
      ReviewTrend.stalled || ReviewTrend.unknown => accent,
      ReviewTrend.wrongWay => Colors.redAccent,
    };
    TextStyle small = const TextStyle(fontSize: 13);

    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        key: PageStorageKey('review-${widget.checkin['date']}'),
        initiallyExpanded: (widget.checkin['data'] as Map)['coachComment'] == null,
        shape: const Border(),
        leading: const IconBadge(Icons.auto_awesome, color: accent, size: 32),
        title: Text(tr('Résumé automatique'), style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(tr('${r.trend.label} · régularité ${r.score}/100'), style: TextStyle(color: trendColor, fontWeight: FontWeight.w600, fontSize: 13)),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (r.weekAvg != null) InfoChip(Icons.monitor_weight, tr('Moy. ${weightText(r.weekAvg!)} (${r.weighIns} pesée${r.weighIns > 1 ? 's' : ''})')),
            if (r.weekDelta != null) InfoChip(Icons.trending_flat, '${weightText(r.weekDelta!, sign: true)} / sem.', color: trendColor),
            if (r.totalDelta != null) InfoChip(Icons.flag, tr('${weightText(r.totalDelta!, sign: true)} depuis le début')),
            InfoChip(Icons.restaurant, tr('Journal ${r.foodDays}/7 j')),
            if (r.foodDays > 0) InfoChip(Icons.local_fire_department, tr('Calories OK ${r.kcalOkDays}/${r.foodDays}')),
            if (r.foodDays > 0) InfoChip(Icons.egg, tr('Protéines OK ${r.proteinOkDays}/${r.foodDays}')),
            if (r.sessionsPlanned > 0) InfoChip(Icons.fitness_center, tr('Séances ${r.sessionsDone}/${r.sessionsPlanned}')),
            if (r.stepsAvg != null) InfoChip(Icons.directions_walk, '${r.stepsAvg} pas/j', color: stepsColor),
            InfoChip(Icons.water_drop, tr('Eau OK ${r.waterOkDays}/7'), color: waterColor),
          ]),
          if (r.measures.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final m in r.measures) Text('📏 ${measureChangeText(m)}', style: small),
          ],
          if (r.positives.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(tr('Ce qui va bien'), style: TextStyle(fontWeight: FontWeight.w700, color: stepsColor)),
            for (final p in r.positives) Text('✅ $p', style: small),
          ],
          if (r.toWork.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(tr('À travailler'), style: TextStyle(fontWeight: FontWeight.w700, color: accent)),
            for (final t in r.toWork) Text('🎯 $t', style: small),
          ],
          if (hasPhotos) ...[
            const SizedBox(height: 12),
            Text(tr('Avant / après'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final v in BodyView.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(v.label), selected: view == v, onSelected: (_) => setState(() => view = v)),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: _Photo(photo: before, label: tr('Avant'), view: view)),
              Expanded(child: _Photo(photo: after, label: tr('Cette semaine'), view: view)),
            ]),
          ],
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.photo, required this.label, required this.view});
  final Map<String, dynamic>? photo;
  final String label;
  final BodyView view;

  @override
  Widget build(BuildContext context) {
    final url = (photo?['data'] as Map?)?['url'] as String?;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Column(children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: url == null
                ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: Center(child: BodyFigure(view: view, height: 70)))
                : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image))),
          ),
        ),
        const SizedBox(height: 3),
        Text(photo == null ? tr('$label : aucune') : '$label · ${frDate(DateTime.parse(photo!['date'] as String), weekday: false)}', style: const TextStyle(fontSize: 12)),
      ]),
    );
  }
}

/// Ouvre le brouillon de réponse : le coach le modifie, l'enregistre sur le bilan et peut l'envoyer dans la messagerie.
Future<void> replyToCheckin(BuildContext context, ClientData client, Map<String, dynamic> checkin, {String clientName = ''}) async {
  final d = checkin['data'] as Map<String, dynamic>;
  final existing = d['coachComment'] as String?;
  final draft = reviewForCheckin(client, checkin, clientName: clientName).draft;
  final ctrl = TextEditingController(text: (existing == null || existing.isEmpty) ? draft : existing);
  var sendMessage = existing == null || existing.isEmpty;
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(tr('Réponse au bilan')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Brouillon préparé à partir de la semaine du client. Modifie-le avant d\'envoyer.'), style: TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              TextField(key: const Key('review-reply'), controller: ctrl, maxLines: 14, minLines: 6, autofocus: true, decoration: const InputDecoration(border: OutlineInputBorder())),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(tr('Repartir du brouillon automatique')),
                  onPressed: () => set(() => ctrl.text = draft),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: sendMessage,
                onChanged: (v) => set(() => sendMessage = v ?? false),
                title: Text(tr('Envoyer aussi dans la messagerie')),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
          FilledButton.icon(icon: const Icon(Icons.send), onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), label: Text(tr('Envoyer'))),
        ],
      ),
    ),
  );
  if (text == null || text.isEmpty || !context.mounted) return;
  await guard(context, () async {
    await client.saveCheckin(DateTime.parse(checkin['date'] as String), {...d, 'coachComment': text, 'coachRepliedAt': DateTime.now().toIso8601String()});
    if (sendMessage) await client.api.sendMessage(client.uid, text);
  }, success: sendMessage ? tr('Réponse envoyée au client') : tr('Commentaire enregistré'));
}
