// Réglages > Mon planning de la semaine : ville et fuseau horaire, prières, plages libres par jour,
// jours d'entraînement et créneaux de séance placés automatiquement dans ces plages.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../common.dart';

/// Ouvre le planning de la semaine du client.
void openWeekPlan(BuildContext context, ClientData client) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => WeekPlanScreen(client: client)));

class WeekPlanScreen extends StatefulWidget {
  const WeekPlanScreen({super.key, required this.client, this.now});
  final ClientData client;
  /// Date de référence (tests). Par défaut : maintenant.
  final DateTime? now;

  @override
  State<WeekPlanScreen> createState() => _WeekPlanScreenState();
}

class _WeekPlanScreenState extends State<WeekPlanScreen> {
  late final Profile p = Profile.fromJson(widget.client.profile!.toJson());
  late WeekPlan plan = p.weekPlan?.copy() ?? _starter();
  bool saving = false;

  DateTime get now => widget.now ?? DateTime.now();
  bool get fasting => p.ramadanActive && p.fastsRamadan;

  /// Premier planning : jours actuels (répartis automatiquement) et une plage autour de l'heure préférée.
  WeekPlan _starter() {
    final days = {for (var d = 1; d <= 7; d++) if (defaultDayContext(p, nextWeekday(d, from: now)).training) d};
    final pref = parseMinutes(p.preferredTrainingTime);
    final range = TimeRange((pref - 60).clamp(0, 1380), (pref + 120).clamp(60, 1440));
    return WeekPlan(free: {for (final d in days) d: [range]}, trainingDays: days, sessionMinutes: 60);
  }

  TrainingSplit get split => effectiveSplit(widget.client.split, p);

  Future<void> addRange(int weekday) async {
    final start = await showTimePicker(
        context: context, helpText: tr('Libre à partir de'), initialTime: const TimeOfDay(hour: 18, minute: 0));
    if (start == null || !mounted) return;
    final end = await showTimePicker(
        context: context, helpText: tr('Libre jusqu\'à'), initialTime: TimeOfDay(hour: (start.hour + 2) % 24, minute: start.minute));
    if (end == null || !mounted) return;
    final s = start.hour * 60 + start.minute;
    var e = end.hour * 60 + end.minute;
    if (e == 0) e = 1440; // « jusqu'à minuit »
    if (e <= s) {
      toast(context, tr('La fin doit être après le début (une plage s\'arrête à minuit).'));
      return;
    }
    setState(() => plan.free[weekday] = mergeRanges([...plan.freeOn(weekday), TimeRange(s, e)]));
  }

  void copyRanges(int from, List<int> to) => setState(() {
        for (final d in to) {
          if (d != from) plan.free[d] = [...plan.freeOn(from)];
        }
      });

  void autoDays() => setState(() {
        final possible = daysWithSlot(p..weekPlan = plan, plan, from: now);
        plan.trainingDays = suggestTrainingDays(possible, p.trainingDaysPerWeek);
      });

  Future<void> save() async {
    setState(() => saving = true);
    final empty = plan.trainingDays.isEmpty && plan.free.values.every((r) => r.isEmpty);
    p.weekPlan = empty ? null : plan;
    if (plan.trainingDays.isNotEmpty) p.trainingDaysPerWeek = plan.trainingDays.length;
    await guard(context, () async {
      await widget.client.saveProfile(p);
      if (mounted) Navigator.of(context).pop();
    }, success: tr('Planning enregistré : tes séances et tes rappels suivent ces créneaux'));
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    p.weekPlan = plan;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final today = cityWallClock(now, p.city);
    final prayers = prayerTimes(today, p.city);
    final count = plan.trainingDays.length;
    final sp = split;

    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon planning de la semaine')), actions: [
        PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'reset') setState(() => plan = WeekPlan());
          },
          itemBuilder: (_) => [PopupMenuItem(value: 'reset', child: Text(tr('Tout effacer (jours choisis par l\'app)')))],
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const ValueKey('week_save'),
            onPressed: saving ? null : save,
            icon: const Icon(Icons.check),
            label: Text(tr('Enregistrer mon planning')),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Text(tr('Indique quand tu es libre chaque jour. L\'app place tes séances dans ces plages, en dehors des prières, '
            'et tes rappels suivent.'), style: t.bodyMedium),

        // ---------- Ville et heure ----------
        SectionTitle(tr('Ville et heure locale')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('week_city'),
                isExpanded: true,
                initialValue: cities.containsKey(p.city) ? p.city : 'Casablanca',
                decoration: InputDecoration(labelText: tr('Ville'), prefixIcon: Icon(Icons.place_outlined)),
                items: [
                  for (final e in cities.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value.country == 'Maroc' ? e.key : '${e.key} (${tr(e.value.country)})')),
                ],
                onChanged: (v) => setState(() => p.city = v!),
              ),
              const SizedBox(height: 8),
              Text(tr('Heure de ${p.city} (${cityOffsetLabel(p.city, today)}) : il est ${hhmm(today)}. '
                  'Tes séances et tes rappels sont à cette heure-là.'), style: t.bodySmall),
            ]),
          ),
        ),

        // ---------- Prières ----------
        SectionTitle(tr('Prières')),
        Card(
          child: Column(children: [
            SwitchListTile(
              key: const ValueKey('week_prayers'),
              secondary: const IconBadge(Icons.mosque_outlined, color: mint),
              title: Text(tr('Pas de séance pendant les prières')),
              subtitle: Text(tr('5 min avant à 25 min après l\'adhan. Le vendredi, la prière du vendredi et le sermon.')),
              value: plan.avoidPrayers,
              onChanged: (v) => setState(() => plan.avoidPrayers = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final pr in Prayer.values) Pill('${pr.label} ${hhmm(prayers[pr])}', color: mint),
                ]),
                const SizedBox(height: 6),
                Text(tr('Aujourd\'hui à ${p.city}, méthode du ministère des Habous. Horaires estimés : vérifie avec ta mosquée.'),
                    style: t.bodySmall),
              ]),
            ),
          ]),
        ),

        // ---------- Séances ----------
        SectionTitle(tr('Mes séances')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Durée d\'une séance'), style: t.titleSmall),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 45, label: Text(tr('45 min'))),
                  ButtonSegment(value: 60, label: Text(tr('1 h'))),
                  ButtonSegment(value: 75, label: Text(tr('1 h 15'))),
                  ButtonSegment(value: 90, label: Text(tr('1 h 30'))),
                ],
                selected: {plan.sessionMinutes},
                onSelectionChanged: (v) => setState(() => plan.sessionMinutes = v.first),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Text(count == 0 ? tr('Aucun jour choisi : l\'app répartit tes ${p.trainingDaysPerWeek} séances.') : tr('$count séance${count > 1 ? 's' : ''} par semaine'),
                      key: const ValueKey('week_count'), style: t.titleSmall),
                ),
                TextButton.icon(
                  key: const ValueKey('week_auto_days'),
                  onPressed: autoDays,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(tr('Choisir ${p.trainingDaysPerWeek} jours')),
                ),
              ]),
              Text(tr('Système ${sp.short} : ${sp.timeLabel}.'), style: t.bodySmall),
              if (count > 0 && sp.cycle > count)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(tr('Avec $count séance${count > 1 ? 's' : ''}, le cycle de ${sp.cycle} séances s\'étale sur plus d\'une semaine. Conseillé : ${sp.days}'),
                      style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
                ),
              if (widget.client.program != null)
                Text(tr('Ton coach a préparé ton programme : ses séances s\'enchaînent dans l\'ordre sur ces jours.'), style: t.bodySmall),
            ]),
          ),
        ),

        // ---------- Jours ----------
        SectionTitle(tr('Ma semaine')),
        for (var d = 1; d <= 7; d++) _dayCard(d, scheme, t),
      ]),
    );
  }

  Widget _dayCard(int d, ColorScheme scheme, TextTheme t) {
    final training = plan.trainingDays.contains(d);
    final date = nextWeekday(d, from: cityWallClock(now, p.city));
    final res = sessionSlot(p, plan, date, fasting: fasting);
    final ranges = plan.freeOn(d);
    return Card(
      key: ValueKey('week_day_$d'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(weekdayNames[d - 1], style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
            FilterChip(
              key: ValueKey('week_train_$d'),
              avatar: Icon(Icons.fitness_center, size: 16, color: training ? scheme.onPrimary : null),
              showCheckmark: false,
              selectedColor: scheme.primary,
              label: Text(tr('Séance'), style: TextStyle(color: training ? scheme.onPrimary : null)),
              selected: training,
              onSelected: (on) => setState(() => on ? plan.trainingDays.add(d) : plan.trainingDays.remove(d)),
            ),
            PopupMenuButton<List<int>>(
              tooltip: tr('Copier ces plages'),
              icon: const Icon(Icons.copy_all_outlined),
              enabled: ranges.isNotEmpty,
              onSelected: (to) => copyRanges(d, to),
              itemBuilder: (_) => [
                PopupMenuItem(value: [1, 2, 3, 4, 5], child: Text(tr('Copier sur les jours de semaine'))),
                PopupMenuItem(value: [1, 2, 3, 4, 5, 6, 7], child: Text(tr('Copier sur tous les jours'))),
              ],
            ),
          ]),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final r in ranges)
              InputChip(
                label: Text(r.label),
                onDeleted: () => setState(() => plan.free[d] = [...ranges]..remove(r)),
              ),
            ActionChip(
              key: ValueKey('week_add_$d'),
              avatar: const Icon(Icons.add, size: 18),
              label: Text(ranges.isEmpty ? tr('Je suis libre de… à…') : tr('Autre plage')),
              onPressed: () => addRange(d),
            ),
          ]),
          const SizedBox(height: 6),
          if (training)
            res.slot != null
                ? Row(children: [
                    const Icon(Icons.event_available, size: 18, color: mint),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(tr('Séance ${res.slot!.label}'), key: ValueKey('week_slot_$d'),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: mint)),
                    ),
                  ])
                : Row(children: [
                    Icon(Icons.warning_amber, size: 18, color: Colors.orange.shade800),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(tr('${res.reason} : la séance reste conseillée à ${suggestedTrainingTime(p, defaultDayContext(p, date), date: date)}.'),
                          key: ValueKey('week_slot_$d'), style: TextStyle(color: Colors.orange.shade800)),
                    ),
                  ])
          else
            Text(res.slot == null ? tr('Repos') : tr('Repos · créneau possible ${res.slot!.label}'), style: t.bodySmall),
          if (plan.avoidPrayers && res.blockedBy.isNotEmpty)
            Text(tr('Évité : ${res.blockedBy.map((b) => b.label).join(', ')}'), style: t.bodySmall),
        ]),
      ),
    );
  }
}
