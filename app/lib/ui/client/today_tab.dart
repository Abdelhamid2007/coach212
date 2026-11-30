// Onglet « Jour » : mode du jour, objectifs, eau, pas, sommeil, bilan quotidien, rappels.
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/models.dart';
import '../../services/session.dart';
import '../challenges.dart';
import '../common.dart';
import '../watch_widgets.dart';
import 'progress_tab.dart' show bilanDue, startWeeklyCheckin;
import 'wellbeing_card.dart';

class TodayTab extends StatelessWidget {
  const TodayTab({super.key, required this.client, required this.date, this.onMessageCoach});
  final ClientData client;
  final DateTime date;
  final VoidCallback? onMessageCoach;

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
    final badges = earnedBadges(streakDays: streakDays, totalSessions: client.sessions.length, kgChange: weightChange, checkins: client.checkins.length, challengesWon: client.challengesWon);

    // Bilan énergétique : dépense réelle (Samsung Health) ou estimée.
    final burned = (log['totalKcal'] as num?)?.toDouble() ?? ((log['activeKcal'] as num?) != null ? t.tdee / p.activity.factor * 1.1 + (log['activeKcal'] as num).toDouble() : null);
    final realDeficit = (burned ?? t.tdee.toDouble()) - eaten.kcal;
    final plannedDeficit = t.tdee - t.kcal;

    Future<void> setContext(DayContext c) => guard(context, () => client.updateDayLog(date, {'context': c.toJson()}));

    final cs = Theme.of(context).colorScheme;
    final remaining = t.kcal - eaten.kcal;
    final first = s.user!.name.split(' ').first;
    final hour = DateTime.now().hour;
    final hello = hour < 5 ? 'Bonne nuit' : (hour < 18 ? 'Bonjour' : 'Bonsoir');

    return RefreshIndicator(
      onRefresh: () async {
        await s.syncHealthNow();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$hello $first 👋', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 2),
                Text('${ctx.mode.label}${ctx.fasting ? ' · jeûne' : ''} · ${ctx.place.label}', style: TextStyle(color: cs.onSurfaceVariant)),
              ],
            ),
          ),

          // ---------- Bilan du vendredi (dès 10 h, jusqu'à ce qu'il soit envoyé) ----------
          if (isoDate(date) == isoDate(DateTime.now()) && bilanDue(client, DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  leading: const IconBadge(Icons.photo_camera, color: Color(0xFF7B61FF)),
                  title: const Text('C\'est l\'heure du bilan 📸'),
                  subtitle: const Text('4 photos (face, dos, profils), poids et mensurations : ton coach compare avec la semaine dernière et ajuste ton plan.'),
                  trailing: FilledButton(onPressed: () => startWeeklyCheckin(context, client), child: const Text('Faire')),
                ),
              ),
            ),

          // ---------- Carte héros : calories et macros ----------
          Container(
            decoration: BoxDecoration(
              gradient: brandGradient,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [BoxShadow(color: navy.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  children: [
                    RingProgress(
                      value: t.kcal == 0 ? 0 : eaten.kcal / t.kcal,
                      size: 128,
                      stroke: 12,
                      color: remaining < 0 ? accent : electric,
                      track: Colors.white.withValues(alpha: 0.12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${remaining.abs().round()}',
                            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1),
                          ),
                          Text(remaining >= 0 ? 'kcal restantes' : 'kcal en trop', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Objectif ${t.kcal} kcal',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          _MacroBar('Protéines', eaten.protein, t.proteinG.toDouble()),
                          _MacroBar('Glucides', eaten.carbs, t.carbsG.toDouble()),
                          _MacroBar('Lipides', eaten.fat, t.fatG.toDouble()),
                          _MacroBar('Sel (max.)', eaten.saltG, t.saltG, isMax: true),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      _HeroStat('Mangé', '${eaten.kcal.round()}'),
                      _HeroStat('Dépensé', burned == null ? '~${t.tdee}' : '${burned.round()}'),
                      _HeroStat(realDeficit >= 0 ? 'Déficit réel' : 'Surplus réel', '${realDeficit.abs().round()}'),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${realDeficit >= 0 ? 'Déficit réel : ${realDeficit.round()}' : 'Surplus réel : ${(-realDeficit).round()}'} kcal · '
                  '${plannedDeficit >= 0 ? 'déficit prévu : $plannedDeficit' : 'surplus prévu : ${-plannedDeficit}'} kcal',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ---------- Eau / pas / sommeil ----------
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MetricCard(
                  color: waterColor,
                  icon: Icons.water_drop,
                  label: 'Eau',
                  value: (water / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), ''),
                  unit: '/ ${(t.waterMl / 1000).toStringAsFixed(1)} L',
                  ratio: t.waterMl == 0 ? 0 : water / t.waterMl,
                  actions: [
                    _MiniButton(icon: Icons.remove, tooltip: '-1 verre', onTap: water <= 0 ? null : () => client.updateDayLog(date, {'waterMl': (water - 250).clamp(0, 10000)})),
                    _MiniButton(icon: Icons.add, tooltip: '+1 verre (250 ml)', filled: true, onTap: () => client.updateDayLog(date, {'waterMl': water + 250})),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  color: stepsColor,
                  icon: Icons.directions_walk,
                  label: 'Pas',
                  value: steps >= 1000 ? '${(steps / 1000).toStringAsFixed(1)}k' : steps.round().toString(),
                  unit: '/ ${(t.steps / 1000).toStringAsFixed(1)}k',
                  ratio: t.steps == 0 ? 0 : steps / t.steps,
                  actions: [
                    _MiniButton(icon: Icons.flag, tooltip: 'Ma cible de pas', onTap: () => _editStepsGoal(context, t.steps)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  color: sleepColor,
                  icon: Icons.bedtime,
                  label: 'Sommeil',
                  value: sleep == null ? '–' : sleep.toStringAsFixed(1),
                  unit: '/ ${p.sleepHours} h',
                  ratio: sleep == null ? 0 : sleep / p.sleepHours,
                  actions: [
                    _MiniButton(
                      icon: Icons.edit,
                      tooltip: 'Heures de sommeil',
                      onTap: () => _editNumber(context, 'Heures de sommeil', sleep ?? p.sleepHours, (v) => client.updateDayLog(date, {'sleepHours': v})),
                    ),
                  ],
                ),
              ),
            ],
          ),
          WellbeingCard(client: client, date: date, onMessageCoach: onMessageCoach),
          _StepsProgress(
            steps: steps.round(),
            goal: t.steps,
            source: client.overrides.steps != null ? 'fixée par ton coach' : (p.stepsGoal != null ? 'ta cible' : 'calculée selon ton objectif et ta journée'),
            onEdit: () => _editStepsGoal(context, t.steps),
            synced: s.health.supported,
          ),
          Card(
            child: ListTile(
              leading: const IconBadge(Icons.nights_stay, color: sleepColor),
              title: Text('Coucher conseillé : ${bedtime(p.wakeTime, p.sleepHours)}'),
              subtitle: Text(sleep == null ? 'Sommeil de la nuit : non renseigné' : 'Sommeil de la nuit : ${sleep.toStringAsFixed(1)} h (objectif ${p.sleepHours} h)'),
              trailing: s.health.supported
                  ? IconButton(
                      tooltip: 'Synchroniser Samsung Health',
                      icon: Icon(s.autoHealthSync ? Icons.sync : Icons.sync_disabled, color: s.autoHealthSync ? stepsColor : null),
                      onPressed: () => guard(context, () async {
                        final ok = await s.health.connect();
                        if (!ok) throw Exception('Autorise Coach212 dans Health Connect (Samsung Health > Paramètres > Health Connect).');
                        final d = await s.health.readDay(date);
                        if (d == null) throw Exception('Aucune donnée trouvée pour ce jour.');
                        await client.updateDayLog(date, d.toJson());
                        if (d.weightKg != null) await client.saveMeasurement(date, {'weight': d.weightKg});
                        if (!s.autoHealthSync) {
                          await s.setAutoHealthSync(true);
                          s.startHealthAutoSync();
                        }
                      }, success: 'Samsung Health synchronisé · synchro auto activée'),
                    )
                  : null,
            ),
          ),

          if (WatchActivityCard.hasData(log)) WatchActivityCard(log: log),

          // ---------- Mode du jour ----------
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconBadge(Icons.tune, color: accent, size: 34),
                      const SizedBox(width: 10),
                      Text('Mode du jour', style: Theme.of(context).textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final m in DayMode.values)
                        ChoiceChip(
                          label: Text(m.label),
                          selected: ctx.mode == m,
                          onSelected: (_) => setContext(DayContext(mode: m, place: m == DayMode.repos ? TrainingPlace.aucun : ctx.place, fasting: m == DayMode.jeune)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Séance :'),
                      for (final pl in TrainingPlace.values)
                        ChoiceChip(
                          label: Text(pl.label),
                          selected: ctx.place == pl,
                          onSelected: (_) => setContext(DayContext(mode: ctx.mode, place: pl, fasting: ctx.fasting)),
                        ),
                    ],
                  ),
                  if (ctx.mode != DayMode.jeune)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Je jeûne aujourd\'hui'),
                      value: ctx.fasting,
                      onChanged: (v) => setContext(DayContext(mode: ctx.mode, place: ctx.place, fasting: v)),
                    ),
                ],
              ),
            ),
          ),
          if (fasting != null)
            Card(
              color: Colors.amber.withValues(alpha: 0.15),
              child: ListTile(
                leading: const IconBadge(Icons.nightlight_round, color: Colors.amber),
                title: Text('Shour avant ${hhmm(fasting.fajr)} · Ftour à ${hhmm(fasting.maghrib)}'),
                subtitle: Text('Horaires estimés pour ${p.city}. Vérifie avec le calendrier officiel.'),
              ),
            ),

          // ---------- Série et badges ----------
          if (streakDays > 0 || badges.isNotEmpty) ...[
            const SizedBox(height: 4),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Pill('$streakDays j d\'affilée', icon: Icons.local_fire_department, color: accent),
                  for (final b in badges)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Pill('${b.emoji} ${b.label}', color: cs.primary),
                    ),
                ],
              ),
            ),
          ],
          // ---------- Défis lancés par le coach ----------
          ClientChallenges(client: client),
          if (log['workoutMinutes'] != null) Text('Activité enregistrée : ${log['workoutMinutes']} min'),

          // ---------- Séance ----------
          if (workout != null)
            Card(
              child: ListTile(
                leading: IconBadge(log['workoutDone'] == true ? Icons.check_circle : Icons.fitness_center, color: log['workoutDone'] == true ? stepsColor : accent),
                title: Text(workout.name),
                subtitle: Text('${ctx.place.label} · conseillé à ${suggestedTrainingTime(p, ctx, date: date)} · ${workout.exercises.length} exercices'),
              ),
            ),

          // ---------- Tendances ----------
          if (adj != null || predicted != null) ...[
            SectionTitle('Tendance'),
            if (adj != null)
              Card(
                child: ListTile(leading: const IconBadge(Icons.tune), title: const Text('Ajustement proposé à ton coach'), subtitle: Text(adj.reason)),
              ),
            if (predicted != null)
              Card(
                child: ListTile(
                  leading: const IconBadge(Icons.flag, color: accent),
                  title: Text('Objectif ${p.targetWeightKg} kg estimé vers le ${frDate(predicted, weekday: false)} ${predicted.year}'),
                  subtitle: const Text('Selon ta tendance des 4 dernières semaines'),
                ),
              ),
          ],

          // ---------- Rappels ----------
          SectionTitle(
            'Rappels du jour',
            trailing: s.remindersActive
                ? TextButton.icon(
                    icon: const Icon(Icons.notifications_active),
                    label: const Text('Tester'),
                    onPressed: () => guard(context, () async {
                      final ok = await s.notifications.requestPermission(force: true);
                      await s.notifications.showNow('Bois un verre d\'eau 💧', 'Test : tes rappels Coach212 fonctionnent.', kind: 'eau');
                      final n = await s.scheduleReminders(force: true);
                      if (context.mounted) {
                        toast(context, ok ? 'Notification de test envoyée · $n rappels programmés sur 7 jours' : 'Notifications bloquées : autorise-les dans les réglages du téléphone');
                      }
                    }),
                  )
                : null,
          ),
          Card(
            child: Column(
              children: [
                for (final kind in const ['eau', 'seance', 'pesee', 'bilan', 'coucher'])
                  if (reminders.any((r) => r.kind == kind))
                    SwitchListTile(
                      dense: true,
                      secondary: Icon(switch (kind) {
                        'eau' => Icons.water_drop,
                        'seance' => Icons.fitness_center,
                        'pesee' => Icons.monitor_weight,
                        'bilan' => Icons.photo_camera,
                        _ => Icons.bedtime,
                      }),
                      title: Text(switch (kind) {
                        'eau' => 'Eau',
                        'seance' => 'Entraînement',
                        'pesee' => 'Pesée',
                        'bilan' => 'Bilan du vendredi',
                        _ => 'Coucher',
                      }),
                      subtitle: Text(reminders.where((r) => r.kind == kind).map((r) => r.time).join(' · ')),
                      value: !client.remindersOff.contains(kind),
                      onChanged: (on) {
                        final off = client.remindersOff;
                        on ? off.remove(kind) : off.add(kind);
                        // Choix gardé pour les jours suivants ; les rappels se reprogramment tout seuls.
                        guard(context, () => client.updateDayLog(DateTime.now(), {'remindersOff': off.toList()}));
                      },
                    ),
                if (s.remindersActive) const _ReminderStatus(),
                if (!s.notifications.supported)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Les notifications de rappel fonctionnent dans l\'app Android.', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          if (t.notes.isNotEmpty) ...[const SizedBox(height: 8), for (final n in t.notes) Text('• $n', style: Theme.of(context).textTheme.bodySmall)],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// Le client choisit sa cible de pas par jour (les pas eux-mêmes viennent de Samsung Health).
  Future<void> _editStepsGoal(BuildContext context, int current) async {
    final p = client.profile!;
    var goal = (p.stepsGoal ?? current).toDouble().clamp(2000, 25000);
    final res = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Ma cible de pas par jour', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 12),
              Text('${goal.round()} pas', textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
              Slider(value: goal.toDouble(), min: 2000, max: 25000, divisions: 46, label: '${goal.round()}', onChanged: (v) => set(() => goal = v)),
              Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
                for (final g in const [6000, 8000, 10000, 12000, 15000])
                  ChoiceChip(label: Text('${g ~/ 1000} 000'), selected: goal.round() == g, onSelected: (_) => set(() => goal = g.toDouble())),
              ]),
              if (client.overrides.steps != null) ...[
                const SizedBox(height: 8),
                Text('Ton coach a fixé ${client.overrides.steps} pas : sa cible reste prioritaire.', style: Theme.of(ctx).textTheme.bodySmall, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(ctx, goal.round()), child: const Text('Enregistrer ma cible')),
              if (p.stepsGoal != null)
                TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Revenir à la cible automatique')),
            ]),
          ),
        ),
      ),
    );
    if (res == null || !context.mounted) return;
    await guard(context, () {
      final updated = Profile.fromJson({...p.toJson(), 'stepsGoal': res == 0 ? null : res});
      return client.saveProfile(updated);
    }, success: res == 0 ? 'Cible automatique' : 'Cible : $res pas par jour');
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

class _MacroBar extends StatelessWidget {
  const _MacroBar(this.label, this.value, this.goal, {this.isMax = false});
  final String label;
  final double value;
  final double goal;
  final bool isMax;
  @override
  Widget build(BuildContext context) {
    final ratio = goal <= 0 ? 0.0 : value / goal;
    final over = isMax && ratio > 1;
    String fmt(double v) => v >= 20 ? v.round().toString() : v.toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ),
              Text(
                '${fmt(value)} / ${fmt(goal)} g',
                style: TextStyle(color: over ? const Color(0xFFFFB4A2) : Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 5, color: over ? accent : electric, backgroundColor: Colors.white.withValues(alpha: 0.14)),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.color, required this.icon, required this.label, required this.value, required this.unit, required this.ratio, this.actions = const []});
  final Color color;
  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final double ratio;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
        child: Column(
          children: [
            RingProgress(
              value: ratio,
              size: 64,
              stroke: 7,
              color: color,
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text(unit, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: actions),
          ],
        ),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({required this.icon, required this.tooltip, this.onTap, this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(minimumSize: const Size(34, 34), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap);
    return filled
        ? IconButton.filled(style: style, iconSize: 18, tooltip: tooltip, icon: Icon(icon), onPressed: onTap)
        : IconButton.filledTonal(style: style, iconSize: 18, tooltip: tooltip, icon: Icon(icon), onPressed: onTap);
  }
}


/// Progression des pas vers la cible du jour.
class _StepsProgress extends StatelessWidget {
  const _StepsProgress({required this.steps, required this.goal, required this.source, required this.onEdit, required this.synced});
  final int steps;
  final int goal;
  final String source;
  final VoidCallback onEdit;
  final bool synced;

  String _fmt(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

  @override
  Widget build(BuildContext context) {
    final ratio = goal <= 0 ? 0.0 : steps / goal;
    final left = goal - steps;
    final pct = (ratio * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.directions_walk, color: stepsColor, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_fmt(steps)} / ${_fmt(goal)} pas', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('Cible $source', style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            Pill('$pct %', color: ratio >= 1 ? stepsColor : (ratio >= 0.6 ? waterColor : accent)),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 12, color: stepsColor, backgroundColor: stepsColor.withValues(alpha: 0.15)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                left <= 0 ? 'Cible atteinte, bravo ! 🎉' : 'Encore ${_fmt(left)} pas (environ ${(left / 100).ceil()} min de marche)',
                style: TextStyle(color: left <= 0 ? stepsColor : null, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.flag, size: 18), label: const Text('Ma cible')),
          ]),
          Text(
            synced ? 'Pas mis à jour automatiquement par Samsung Health.' : 'Les pas sont mis à jour automatiquement depuis l\'app Android (Samsung Health).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ]),
      ),
    );
  }
}

/// Avertit quand Android bloque les notifications de l'app, sinon confirme que les rappels sont programmés.
class _ReminderStatus extends StatefulWidget {
  const _ReminderStatus();

  @override
  State<_ReminderStatus> createState() => _ReminderStatusState();
}

class _ReminderStatusState extends State<_ReminderStatus> with WidgetsBindingObserver {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Le client revient des réglages du téléphone : on revérifie.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (!mounted) return;
    bool ok;
    try {
      ok = await AppScope.of(context).notifications.enabled();
    } catch (_) {
      ok = true;
    }
    if (mounted) setState(() => _enabled = ok);
  }

  @override
  Widget build(BuildContext context) {
    if (_enabled == null) return const SizedBox.shrink();
    if (_enabled!) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Text('Rappels programmés automatiquement pour les 7 prochains jours.', style: TextStyle(fontSize: 12)),
      );
    }
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(Icons.notifications_off, color: cs.error),
      title: const Text('Notifications bloquées'),
      subtitle: const Text('Sans elles, aucun rappel ne s\'affiche. Si rien ne se passe : Réglages du téléphone > Applications > Coach212 > Notifications.'),
      trailing: FilledButton(
        onPressed: () async {
          final s = AppScope.of(context);
          await s.notifications.requestPermission(force: true);
          await s.scheduleReminders(force: true);
          await _check();
        },
        child: const Text('Autoriser'),
      ),
    );
  }
}
