// Onglet « Progrès » : poids, mensurations, % de masse grasse, photos, bilans hebdomadaires.
import 'package:coach212/l10n/l10n.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/month_report.dart' show reportMonths;
import '../../core/recap.dart';
import '../voice_dictation.dart';
import 'cycle_card.dart';
import 'month_report_screen.dart';
import '../../core/ai_coach.dart';
import '../../core/daily.dart';
import '../../core/nutrition.dart';
import '../../services/api.dart';
import '../../services/session.dart';
import '../ai_coach_card.dart';
import '../coach/weekly_review_card.dart';
import '../common.dart';
import '../guides.dart';
import '../../core/health_import.dart';
import 'health_docs.dart';
import 'burn_chart.dart';

class ProgressTab extends StatelessWidget {
  const ProgressTab({super.key, required this.client, this.coachView = false, this.clientName = ''});
  final ClientData client;
  final bool coachView;
  /// Nom du client (vue coach), pour le brouillon de réponse aux bilans.
  final String clientName;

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
    // Masse grasse mesurée (DEXA, plis cutanés, InBody), à part de l'estimation US Navy.
    final bfMeasured = [
      for (final m in client.measurements)
        for (final k in const ['bodyFat_dexa', 'bodyFat_plis', 'bodyFat_inbody'])
          if ((m['data'] as Map)[k] is num) (DateTime.parse(m['date'] as String), ((m['data'] as Map)[k] as num).toDouble()),
    ];
    final rate = weeklyRate(points.where((p) => DateTime.now().difference(p.date).inDays <= 28).toList());
    final last = client.measurements.isEmpty ? null : client.measurements.last['data'] as Map<String, dynamic>;
    final first = client.measurements.isEmpty ? null : client.measurements.first['data'] as Map<String, dynamic>;

    final weekPhotos = photosThisWeek(client);
    return ListView(padding: const EdgeInsets.all(16), children: [
      // ---------- Récap du mois ----------
      Builder(builder: (context) {
        final r = monthRecap(now: DateTime.now(), measurements: client.measurements, sessions: client.sessions, foods: client.foodEntries);
        // Bilan à partager : pour le client, dès qu'un mois a des données.
        final canShare = !coachView && reportMonths(now: DateTime.now(), measurements: client.measurements, sessions: client.sessions, foods: client.foodEntries, photos: client.photos).isNotEmpty;
        if (r.isEmpty && !canShare) return const SizedBox.shrink();
        String signed(double v, String unit) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1).replaceAll('.', ',')} $unit';
        return Card(
          key: const Key('month-recap'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Mon mois (30 derniers jours)'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (!r.isEmpty) Wrap(spacing: 8, runSpacing: 8, children: [
                if (r.kgChange != null) InfoChip(Icons.monitor_weight, signed(r.kgChange!, 'kg')),
                if (r.waistChange != null) InfoChip(Icons.straighten, tr('Taille ${signed(r.waistChange!, 'cm')}')),
                InfoChip(Icons.fitness_center, tr('${r.sessions} séances')),
                if (r.records > 0) InfoChip(Icons.emoji_events, tr('${r.records} records')),
                InfoChip(Icons.edit_calendar, tr('${r.loggedDays} jours notés')),
              ]),
              const SizedBox(height: 8),
              Text(tr('Compare tes photos avant / après plus bas.'), style: Theme.of(context).textTheme.bodySmall),
              if (canShare) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('open-month-report'),
                  icon: const Icon(Icons.ios_share),
                  label: Text(tr('Créer mon bilan du mois à partager')),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MonthReportScreen(client: client))),
                ),
              ],
            ]),
          ),
        );
      }),
      if (!coachView)
        Card(
          child: ListTile(
            leading: const IconBadge(Icons.menu_book, color: stepsColor),
            title: Text(tr('Guides illustrés')),
            subtitle: Text(tr('Se peser, mensurations, photos, matériel')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GuidesScreen(profile: client.profile))),
          ),
        ),
      // « Mes analyses » : analyses de sang, DEXA, InBody, plis cutanés (le coach les voit aussi).
      Builder(builder: (context) {
        final n = client.healthDocs.length;
        return Card(
          child: ListTile(
            key: const Key('my-health'),
            leading: const IconBadge(Icons.bloodtype, color: Colors.red),
            title: Text(tr('Mes analyses')),
            subtitle: Text(n == 0
                ? tr('Analyses de sang, DEXA, InBody, plis cutanés')
                : tr('$n document${n > 1 ? 's' : ''} · dernier le ${frShortDate(client.healthDocs.last['date'] as String)}')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HealthScreen(client: client, coachView: coachView))),
          ),
        );
      }),
      // Coach IA (client sans coach humain, ou coach qui l'a activé) : dernier ajustement et sa raison.
      if (!coachView) AiCoachCard(client: client),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (client.currentWeight != null) InfoChip(Icons.monitor_weight, '${client.currentWeight!.toStringAsFixed(1)} kg'),
        if (rate != null) InfoChip(Icons.trending_flat, '${rate >= 0 ? '+' : ''}${rate.toStringAsFixed(2)} kg/sem.'),
        if (bf.isNotEmpty) InfoChip(Icons.percent, tr('${bf.last.$2} % MG (US Navy)')),
        if (last != null && last['waist'] is num)
          InfoChip(Icons.straighten, tr('Taille / hauteur ${waistToHeight((last['waist'] as num).toDouble(), prof.heightCm).toStringAsFixed(2).replaceAll('.', ',')}'),
              color: levelColor(waistToHeightLabel(waistToHeight((last['waist'] as num).toDouble(), prof.heightCm)).$1)),
        if (first != null && last != null && first['waist'] is num && last['waist'] is num)
          InfoChip(Icons.straighten, tr('Taille ${((last['waist'] as num) - (first['waist'] as num)).toStringAsFixed(1)} cm')),
      ]),
      // Calories brûlées par la marche et l'entraînement, par jour, semaine ou mois.
      Padding(padding: const EdgeInsets.only(top: 12), child: BurnChartCard(client: client)),
      SectionTitle(tr('Poids'), trailing: FilledButton.tonalIcon(icon: const Icon(Icons.add), label: Text(tr('Mesures')), onPressed: () => _addMeasurement(context))),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
          child: SizedBox(
            height: 220,
            child: points.length < 2
                ? Center(child: Text(tr('Ajoute au moins deux pesées pour voir la courbe.')))
                : _Chart(series: [
                    [for (final p in points) (p.date, p.kg)],
                    [for (final p in ma) (p.date, p.kg)],
                  ], labels: const ['Pesées', 'Moyenne 7 jours']),
          ),
        ),
      ),
      if (bf.length >= 2 || bfMeasured.length >= 2 || (bf.isNotEmpty && bfMeasured.isNotEmpty)) ...[
        SectionTitle(tr('% de masse grasse')),
        Card(child: Padding(padding: const EdgeInsets.fromLTRB(8, 16, 16, 8), child: SizedBox(height: 180, child: _Chart(
          series: [bf, if (bfMeasured.isNotEmpty) bfMeasured],
          labels: [tr('US Navy'), if (bfMeasured.isNotEmpty) tr('Mesurée (DEXA, plis, InBody)')],
        )))),
      ],
      if (client.measurements.isNotEmpty)
        Card(
          child: ExpansionTile(
            title: Text(tr('Historique des mesures')),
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
      if (!coachView) Padding(padding: const EdgeInsets.only(top: 12), child: CycleSettingsCard(client: client)),
      SectionTitle(tr('Photos'), trailing: coachView ? null : FilledButton.tonalIcon(icon: const Icon(Icons.add_a_photo), label: Text(tr('Semaine ${weekPhotos.length}/4')), onPressed: () => _addPhoto(context))),
      _PhotoCompare(client: client, canDelete: !coachView),
      if (!coachView && client.photos.isNotEmpty)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(tr('Gérer mes photos (${client.photos.length})')),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyPhotosScreen(client: client))),
          ),
        ),
      SectionTitle(tr('Bilans hebdomadaires'), trailing: coachView ? null : FilledButton.tonalIcon(icon: const Icon(Icons.edit_note), label: Text(tr('Faire mon bilan')), onPressed: () => _checkin(context))),
      if (!coachView && client.profile != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(child: Text(tr('Jour de mon bilan'))),
            DropdownButton<int>(
              key: const Key('checkin-day'),
              value: client.profile!.checkinDay,
              items: [for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(weekdayName(d)))],
              onChanged: (d) {
                if (d == null) return;
                final p = Profile.fromJson(client.profile!.toJson())..checkinDay = d;
                guard(context, () => client.saveProfile(p), success: tr('Bilan le ${weekdayName(d)}'));
              },
            ),
          ]),
        ),
      if (client.checkins.isEmpty) Text(tr('Aucun bilan pour le moment.')),
      for (final c in client.checkins.reversed)
        CheckinCard(client: client, checkin: c, coachView: coachView, clientName: clientName),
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
        if (d['bodyFatNavy'] != null) tr('${d['bodyFatNavy']} % MG'),
        for (final k in const ['dexa', 'plis', 'inbody'])
          if (d['bodyFat_$k'] != null) '${d['bodyFat_$k']} % MG (${docKindLabel(k)})',
        if (d['muscleKg'] != null) tr('${d['muscleKg']} kg de muscle'),
      ].join(' · ');

  Future<void> _addMeasurement(BuildContext context) async {
    final fields = {'weight': tr('Poids (kg)'), 'waist': tr('Tour de taille (cm, au nombril)'), 'neck': tr('Tour de cou (cm)'), 'hips': tr('Hanches (cm)'), 'chest': tr('Poitrine (cm)'), 'arm': tr('Bras (cm)'), 'thigh': tr('Cuisse (cm)')};
    final ctrls = {for (final k in fields.keys) k: TextEditingController()};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Nouvelles mesures')),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in fields.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: TextField(controller: ctrls[e.key], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: e.value)),
                ),
              Text(tr('Taille + cou (+ hanches pour les femmes) donnent le % de masse grasse.'), style: TextStyle(fontSize: 12)),
              TextButton.icon(
                icon: const Icon(Icons.help_outline, size: 18),
                label: Text(tr('Comment bien mesurer ?')),
                onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const GuidesScreen(initialTab: 1))),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Enregistrer'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final data = <String, dynamic>{
      for (final e in ctrls.entries)
        if (double.tryParse(e.value.text.replaceAll(',', '.')) != null) e.key: double.parse(e.value.text.replaceAll(',', '.')),
    };
    if (data.isEmpty) return;
    await guard(context, () => client.saveMeasurement(DateTime.now(), data), success: tr('Mesures enregistrées'));
  }

  Future<bool?> _addPhoto(BuildContext context) async {
    final r = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => WeeklyPhotosScreen(client: client)));
    await client.load();
    return r;
  }

  Future<void> _checkin(BuildContext context) => startWeeklyCheckin(context, client);
}

/// Le bilan de la semaine a-t-il été envoyé depuis vendredi ? (sinon, rappel dans l'onglet Jour du vendredi au dimanche)
bool bilanDue(ClientData client, DateTime now) {
  final day = client.profile?.checkinDay ?? DateTime.friday;
  final today = DateTime(now.year, now.month, now.day);
  final last = today.subtract(Duration(days: (now.weekday - day) % 7));
  // Rappel du jour du bilan (dès 10 h) jusqu'à 2 jours après, tant que le bilan n'est pas envoyé.
  if (today.difference(last).inDays > 2) return false;
  if (last == today && now.hour * 60 + now.minute < bilanMinutes) return false;
  final from = isoDate(last);
  return !client.checkins.any((c) => (c['date'] as String).compareTo(from) >= 0);
}

/// Photos demandées toutes les 2 semaines : pas besoin si 4 vues ont été prises ces 13 derniers jours.
bool photosNeeded(ClientData client, [DateTime? now]) {
  final from = isoDate((now ?? DateTime.now()).subtract(const Duration(days: 13)));
  final views = {
    for (final p in client.photos)
      if ((p['date'] as String).compareTo(from) >= 0) (p['data'] as Map)['pose'],
  }..remove(null);
  return views.length < 4;
}

/// Bilan de la semaine : 4 photos, poids et mensurations du jour, ressenti ; puis le coach IA
/// (s'il suit le client) compare avec la semaine d'avant et ajuste nutrition et charges.
Future<void> startWeeklyCheckin(BuildContext context, ClientData client) async {
  // Les 4 photos (face, dos, côté gauche, côté droit) sont demandées toutes les 2 semaines.
  if (photosNeeded(client) && photosThisWeek(client).length < 4) {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => WeeklyPhotosScreen(client: client)));
    await client.load();
    if (!context.mounted) return;
    if (photosThisWeek(client).length < 4) {
      toast(context, tr('Ajoute les 4 photos (face, dos, côté gauche, côté droit) pour envoyer ton bilan.'));
      return;
    }
  }
  final scores = {'energy': 3, 'sleep': 3, 'hunger': 3, 'stress': 3, 'adherence': 3};
  final labels = {'energy': tr('Énergie'), 'sleep': tr('Qualité du sommeil'), 'hunger': tr('Faim'), 'stress': tr('Stress'), 'adherence': tr('Respect du plan')};
  // Mesures du jour : poids et tour de taille obligatoires, le reste conseillé.
  final fields = {'weight': tr('Poids ce matin à jeun (kg) *'), 'waist': tr('Tour de taille (cm, au nombril) *'), 'neck': tr('Tour de cou (cm)'), 'hips': tr('Hanches (cm)'), 'chest': tr('Poitrine (cm)'), 'arm': tr('Bras (cm)'), 'thigh': tr('Cuisse (cm)')};
  final today = isoDate(DateTime.now());
  final todayMeasure = client.measurements.where((m) => m['date'] == today).firstOrNull?['data'] as Map?;
  final ctrls = {
    for (final k in fields.keys) k: TextEditingController(text: todayMeasure?[k] is num ? '${todayMeasure![k]}' : ''),
  };
  double? val(String k) => double.tryParse(ctrls[k]!.text.replaceAll(',', '.').trim());
  final notes = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(tr('Bilan de la semaine')),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Mesures du jour'), style: Theme.of(ctx).textTheme.titleSmall),
                for (final e in fields.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: TextFormField(
                      controller: ctrls[e.key],
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: e.value, isDense: true),
                      validator: (_) {
                        final v = val(e.key);
                        if (e.key == 'weight' && (v == null || v < 30 || v > 300)) return tr('Indique ton poids');
                        if (e.key == 'waist' && (v == null || v < 40 || v > 200)) return tr('Indique ton tour de taille');
                        return null;
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                Text(tr('Ta semaine'), style: Theme.of(ctx).textTheme.titleSmall),
                for (final k in scores.keys)
                  Row(children: [
                    SizedBox(width: 130, child: Text(labels[k]!)),
                    Expanded(child: Slider(value: scores[k]!.toDouble(), min: 1, max: 5, divisions: 4, label: '${scores[k]}', onChanged: (v) => set(() => scores[k] = v.round()))),
                    Text('${scores[k]}/5'),
                  ]),
                TextField(controller: notes, maxLines: 4, decoration: InputDecoration(labelText: tr('Comment s\'est passée ta semaine ?'))),
                const SizedBox(height: 6),
                // Bilan vocal : le client raconte sa semaine (français, darija, arabe ou anglais) ;
                // le texte arrive dans le champ, et le Coach IA le lit avec le reste du bilan.
                VoiceDictation(controller: notes),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => formKey.currentState!.validate() ? Navigator.pop(ctx, true) : null, child: Text(tr('Envoyer le bilan'))),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final measures = <String, dynamic>{for (final k in fields.keys) if (val(k) != null) k: val(k)};
  var sent = false;
  await guard(context, () async {
    await client.saveMeasurement(DateTime.now(), measures);
    await client.saveCheckin(DateTime.now(), {...scores, 'weight': measures['weight'], 'notes': notes.text});
    sent = true;
  }, success: tr('Bilan envoyé'));
  if (!sent || !context.mounted) return;
  await _runAiAfterCheckin(context, client);
}

/// Après le bilan : demande une fois l'accord pour l'analyse des photos, puis lance l'analyse du coach IA.
Future<void> _runAiAfterCheckin(BuildContext context, ClientData client) async {
  AiCoachState state;
  try {
    state = await client.api.aiCoach(client.uid);
  } catch (_) {
    return; // Coach IA indisponible : le bilan est quand même envoyé.
  }
  if (!state.active || !state.configured || !context.mounted) return;
  if (state.photoConsent == null) {
    final yes = await askAiPhotoConsent(context);
    if (yes == null || !context.mounted) return;
    try {
      await client.api.setAiPhotoConsent(client.uid, yes);
    } catch (_) {}
  }
  try {
    await client.api.runAiCoach(client.uid);
    if (context.mounted) toast(context, tr('Ton coach IA analyse ton bilan : résultat dans l\'onglet Progrès dans une minute.'));
  } on ApiException catch (e) {
    if (context.mounted && e.status != 429) toast(context, e.message);
  } catch (_) {}
  client.aiRuns.value++;
}

/// Demande au client s'il accepte que l'IA analyse ses photos de bilan (avec les conseils pour des photos comparables).
Future<bool?> askAiPhotoConsent(BuildContext context) => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Analyse de tes photos par l\'IA')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Ton coach IA peut regarder tes 4 photos de la semaine et celles de la semaine d\'avant pour voir ce qui change '
                'et estimer ton % de masse grasse.')),
            SizedBox(height: 8),
            Text(tr('C\'est une estimation visuelle approximative (à ±3 à 5 points près), utile surtout pour suivre la tendance d\'une semaine à l\'autre.')),
            SizedBox(height: 8),
            Text(tr('Pour des photos comparables :'), style: TextStyle(fontWeight: FontWeight.w700)),
            Text(tr('• même lumière (face à une fenêtre, ou toujours le même éclairage)\n'
                '• même moment (le matin à jeun, avant de manger)\n'
                '• même pose, même distance, téléphone à hauteur de poitrine\n'
                '• même tenue près du corps')),
            SizedBox(height: 8),
            Text(tr('Les photos sont envoyées à l\'IA (Anthropic) seulement pour cette analyse, sans ton nom. '
                'Tu peux changer d\'avis à tout moment dans la carte « Mon coach IA ».'), style: TextStyle(fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Non, sans photos'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('J\'accepte'))),
        ],
      ),
    );

class CheckinCard extends StatelessWidget {
  const CheckinCard({super.key, required this.client, required this.checkin, this.coachView = false, this.clientName = ''});
  final ClientData client;
  final Map<String, dynamic> checkin;
  final bool coachView;
  final String clientName;

  @override
  Widget build(BuildContext context) {
    final d = checkin['data'] as Map<String, dynamic>;
    final comment = d['coachComment'] as String?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Semaine du ${frDate(DateTime.parse(checkin['date'] as String))}'), style: Theme.of(context).textTheme.titleSmall),
          Text(tr('Énergie ${d['energy']}/5 · Sommeil ${d['sleep']}/5 · Faim ${d['hunger']}/5 · Stress ${d['stress']}/5 · Plan ${d['adherence']}/5${d['weight'] != null ? ' · ${(d['weight'] as num).toStringAsFixed(1)} kg' : ''}')),
          if ((d['notes'] as String?)?.isNotEmpty ?? false) Padding(padding: const EdgeInsets.only(top: 6), child: Text('« ${d['notes']} »')),
          () {
            // Photos de la semaine du bilan (les 7 jours qui précèdent).
            final end = checkin['date'] as String;
            final start = isoDate(DateTime.parse(end).subtract(const Duration(days: 6)));
            final byView = <BodyView, String>{};
            for (final p in client.photos) {
              final dt = p['date'] as String;
              if (dt.compareTo(start) < 0 || dt.compareTo(end) > 0) continue;
              final v = BodyView.fromPose((p['data'] as Map)['pose'] as String?);
              if (v != null) byView[v] = (p['data'] as Map)['url'] as String;
            }
            if (byView.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                for (final v in BodyView.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: byView[v] == null
                              ? ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: Center(child: BodyFigure(view: v, height: 60)))
                              : Image.network(byView[v]!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.broken_image)),
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          }(),
          if (comment != null && comment.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: brand.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
              child: Text(tr('Coach : $comment')),
            ),
          // Vue coach : résumé automatique de la semaine, avant/après et brouillon de réponse.
          if (coachView) WeeklyReviewCard(client: client, checkin: checkin, clientName: clientName),
          if (coachView)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.reply),
                label: Text(comment == null || comment.isEmpty ? tr('Répondre (brouillon prêt)') : tr('Modifier la réponse')),
                onPressed: () => replyToCheckin(context, client, checkin, clientName: clientName),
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
  const _PhotoCompare({required this.client, this.canDelete = false});
  final ClientData client;
  final bool canDelete;
  @override
  State<_PhotoCompare> createState() => _PhotoCompareState();
}

class _PhotoCompareState extends State<_PhotoCompare> {
  BodyView view = BodyView.face;

  @override
  Widget build(BuildContext context) {
    final photos = widget.client.photos.where((p) => BodyView.fromPose((p['data'] as Map)['pose'] as String?) == view).toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final v in BodyView.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(label: Text(v.label), selected: view == v, onSelected: (_) => setState(() => view = v)),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      if (photos.isEmpty)
        Row(children: [
          BodyFigure(view: view, height: 90),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('Aucune photo pour cette vue. Chaque semaine : face, dos, côté gauche et côté droit, avec la même lumière.'))),
        ])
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
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(fit: StackFit.expand, children: [
                        Image.network((p['data'] as Map)['url'] as String, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image))),
                        if (widget.canDelete)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: PhotoDeleteButton(onPressed: () async {
                              if (await deleteProgressPhoto(context, widget.client, p) && mounted) setState(() {});
                            }),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(p == photos.first && photos.length > 1 ? tr('Avant · ${frDate(DateTime.parse(p['date'] as String), weekday: false)}') : frDate(DateTime.parse(p['date'] as String), weekday: false)),
                ]),
              ),
            ),
        ]),
    ]);
  }
}


/// Nom du jour (1 = lundi … 7 = dimanche).
String weekdayName(int d) => [tr('lundi'), tr('mardi'), tr('mercredi'), tr('jeudi'), tr('vendredi'), tr('samedi'), tr('dimanche')][(d - 1).clamp(0, 6)];
