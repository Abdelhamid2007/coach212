// Onglet « Jour » : mode du jour, objectifs, eau, pas, sommeil, bilan quotidien, rappels.
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/models.dart';
import '../../services/session.dart';
import '../common.dart';

class TodayTab extends StatelessWidget {
  const TodayTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = client.profile!;
    final key = isoDate(date);
    final log = client.dayLog(key);
    final ctx = client.dayContext(date);
    final t = client.targets(date);
    final eaten = client.eatenOn(key);
    final water = (log['waterMl'] as num?)?.toDouble() ?? 0;
    final steps = (log['steps'] as num?)?.toDouble() ?? 0;
    final sleep = (log['sleepHours'] as num?)?.toDouble();
    final workout = client.workoutFor(date);
    final fasting = ctx.fasting ? fastingTimes(date, p.city) : null;
    final reminders = remindersForDay(p, ctx, t.waterMl, date: date);
    final adj = adaptiveAdjustment(p.goal, client.weightPoints, t.kcal);
    final predicted = p.targetWeightKg == null ? null : predictGoalDate(client.weightPoints, p.targetWeightKg!);
    final streakDays = client.currentStreak;
    final weightChange = client.weightPoints.length < 2 ? 0.0 : client.weightPoints.last.kg - client.weightPoints.first.kg;
    final badges = earnedBadges(streakDays: streakDays, totalSessions: client.sessions.length, kgChange: weightChange, checkins: client.checkins.length);

    // Bilan énergétique : dépense réelle (Samsung Health) ou estimée.
    final burned = (log['totalKcal'] as num?)?.toDouble() ??
        ((log['activeKcal'] as num?) != null ? t.tdee / p.activity.factor * 1.1 + (log['activeKcal'] as num).toDouble() : null);
    final realDeficit = (burned ?? t.tdee.toDouble()) - eaten.kcal;
    final plannedDeficit = t.tdee - t.kcal;

    Future<void> setContext(DayContext c) => guard(context, () => client.updateDayLog(date, {'context': c.toJson()}));

    return ListView(padding: const EdgeInsets.all(16), children: [
      // ---------- Mode du jour ----------
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mode du jour', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final m in DayMode.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: ctx.mode == m,
                  onSelected: (_) => setContext(DayContext(mode: m, place: m == DayMode.repos ? TrainingPlace.aucun : ctx.place, fasting: m == DayMode.jeune)),
                ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Text('Séance :'),
              for (final pl in TrainingPlace.values)
                ChoiceChip(label: Text(pl.label), selected: ctx.place == pl, onSelected: (_) => setContext(DayContext(mode: ctx.mode, place: pl, fasting: ctx.fasting))),
            ]),
            if (ctx.mode != DayMode.jeune)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Je jeûne aujourd\'hui'),
                value: ctx.fasting,
                onChanged: (v) => setContext(DayContext(mode: ctx.mode, place: ctx.place, fasting: v)),
              ),
          ]),
        ),
      ),
      if (fasting != null)
        Card(
          color: Colors.amber.withValues(alpha: 0.15),
          child: ListTile(
            leading: const Icon(Icons.nightlight_round),
            title: Text('Shour avant ${hhmm(fasting.fajr)} · Ftour à ${hhmm(fasting.maghrib)}'),
            subtitle: Text('Horaires estimés pour ${p.city}. Vérifie avec le calendrier officiel.'),
          ),
        ),

      // ---------- Objectifs ----------
      SectionTitle('Objectifs du jour', trailing: Text('${t.kcal} kcal')),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            GoalBar(label: 'Calories', value: eaten.kcal, goal: t.kcal.toDouble(), unit: 'kcal', icon: Icons.local_fire_department, color: accent),
            GoalBar(label: 'Protéines', value: eaten.protein, goal: t.proteinG.toDouble(), unit: 'g', icon: Icons.egg_alt),
            GoalBar(label: 'Glucides', value: eaten.carbs, goal: t.carbsG.toDouble(), unit: 'g', icon: Icons.rice_bowl),
            GoalBar(label: 'Lipides', value: eaten.fat, goal: t.fatG.toDouble(), unit: 'g', icon: Icons.opacity),
            GoalBar(label: 'Sel (max.)', value: eaten.saltG, goal: t.saltG, unit: 'g', icon: Icons.grain, isMax: true),
          ]),
        ),
      ),

      // ---------- Eau / pas / sommeil ----------
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              Expanded(child: GoalBar(label: 'Eau', value: water / 1000, goal: t.waterMl / 1000, unit: 'L', icon: Icons.water_drop, color: Colors.blue)),
              IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: water <= 0 ? null : () => client.updateDayLog(date, {'waterMl': (water - 250).clamp(0, 10000)})),
              IconButton.filled(icon: const Icon(Icons.add), tooltip: '+1 verre (250 ml)', onPressed: () => client.updateDayLog(date, {'waterMl': water + 250})),
            ]),
            Row(children: [
              Expanded(child: GoalBar(label: 'Pas', value: steps, goal: t.steps.toDouble(), icon: Icons.directions_walk, color: Colors.green)),
              IconButton(icon: const Icon(Icons.edit), tooltip: 'Saisir les pas', onPressed: () => _editNumber(context, 'Pas du jour', steps, (v) => client.updateDayLog(date, {'steps': v.round()}))),
            ]),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bedtime),
              title: Text('Coucher conseillé : ${bedtime(p.wakeTime, p.sleepHours)}'),
              subtitle: Text(sleep == null ? 'Sommeil de la nuit : non renseigné' : 'Sommeil de la nuit : ${sleep.toStringAsFixed(1)} h (objectif ${p.sleepHours} h)'),
              trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _editNumber(context, 'Heures de sommeil', sleep ?? p.sleepHours, (v) => client.updateDayLog(date, {'sleepHours': v}))),
            ),
            if (s.health.supported)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.sync),
                  label: const Text('Synchroniser Samsung Health'),
                  onPressed: () => guard(context, () async {
                    final ok = await s.health.connect();
                    if (!ok) throw Exception('Autorise Coach212 dans Health Connect (Samsung Health > Paramètres > Health Connect).');
                    final d = await s.health.readDay(date);
                    if (d == null) throw Exception('Aucune donnée trouvée pour ce jour.');
                    await client.updateDayLog(date, d.toJson());
                    if (d.weightKg != null) await client.saveMeasurement(date, {'weight': d.weightKg});
                  }, success: 'Données synchronisées'),
                ),
              ),
          ]),
        ),
      ),

      // ---------- Bilan quotidien ----------
      SectionTitle('Bilan du jour'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mangé : ${eaten.kcal.round()} kcal · Dépensé : ${burned == null ? '~${t.tdee} (estimé)' : burned.round()} kcal'),
            const SizedBox(height: 4),
            Text(
              realDeficit >= 0 ? 'Déficit réel : ${realDeficit.round()} kcal (prévu : $plannedDeficit kcal)' : 'Surplus réel : ${(-realDeficit).round()} kcal (prévu : ${-plannedDeficit} kcal)',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (log['workoutMinutes'] != null) Text('Activité enregistrée : ${log['workoutMinutes']} min'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              InfoChip(Icons.local_fire_department, '$streakDays j d\'affilée', color: accent),
              for (final b in badges) Chip(label: Text('${b.emoji} ${b.label}'), visualDensity: VisualDensity.compact),
            ]),
          ]),
        ),
      ),

      // ---------- Séance ----------
      if (workout != null)
        Card(
          child: ListTile(
            leading: Icon(log['workoutDone'] == true ? Icons.check_circle : Icons.fitness_center, color: log['workoutDone'] == true ? Colors.green : null),
            title: Text(workout.name),
            subtitle: Text('${ctx.place.label} · conseillé à ${suggestedTrainingTime(p, ctx, date: date)} · ${workout.exercises.length} exercices'),
          ),
        ),

      // ---------- Tendances ----------
      if (adj != null || predicted != null) ...[
        SectionTitle('Tendance'),
        if (adj != null) Card(child: ListTile(leading: const Icon(Icons.tune), title: const Text('Ajustement proposé à ton coach'), subtitle: Text(adj.reason))),
        if (predicted != null)
          Card(child: ListTile(leading: const Icon(Icons.flag), title: Text('Objectif ${p.targetWeightKg} kg estimé vers le ${frDate(predicted, weekday: false)} ${predicted.year}'), subtitle: const Text('Selon ta tendance des 4 dernières semaines'))),
      ],

      // ---------- Rappels ----------
      SectionTitle('Rappels du jour', trailing: s.notifications.supported
          ? TextButton.icon(
              icon: const Icon(Icons.notifications_active),
              label: const Text('Programmer'),
              onPressed: () => guard(context, () async {
                final n = await s.notifications.scheduleDay(reminders, disabledKinds: ((log['remindersOff'] as List?) ?? []).cast<String>().toSet());
                if (context.mounted) toast(context, '$n rappels programmés');
              }),
            )
          : null),
      Card(
        child: Column(children: [
          for (final kind in const ['eau', 'seance', 'pesee', 'coucher'])
            if (reminders.any((r) => r.kind == kind))
              SwitchListTile(
                dense: true,
                secondary: Icon(switch (kind) { 'eau' => Icons.water_drop, 'seance' => Icons.fitness_center, 'pesee' => Icons.monitor_weight, _ => Icons.bedtime }),
                title: Text(switch (kind) { 'eau' => 'Eau', 'seance' => 'Entraînement', 'pesee' => 'Pesée', _ => 'Coucher' }),
                subtitle: Text(reminders.where((r) => r.kind == kind).map((r) => r.time).join(' · ')),
                value: !((log['remindersOff'] as List?) ?? []).contains(kind),
                onChanged: (on) {
                  final off = ((log['remindersOff'] as List?) ?? []).cast<String>().toSet();
                  on ? off.remove(kind) : off.add(kind);
                  client.updateDayLog(date, {'remindersOff': off.toList()});
                },
              ),
          if (!s.notifications.supported)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Les notifications de rappel fonctionnent dans l\'app Android.', style: TextStyle(fontSize: 12)),
            ),
        ]),
      ),
      if (t.notes.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final n in t.notes) Text('• $n', style: Theme.of(context).textTheme.bodySmall),
      ],
      const SizedBox(height: 24),
    ]);
  }

  Future<void> _editNumber(BuildContext context, String title, double initial, Future<void> Function(double) onSave) async {
    final ctrl = TextEditingController(text: initial == initial.roundToDouble() ? initial.toInt().toString() : initial.toString());
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))), child: const Text('OK')),
        ],
      ),
    );
    if (v != null && context.mounted) await guard(context, () => onSave(v));
  }
}
