// Onglet « Jour » : mode du jour, objectifs, eau, pas, sommeil, bilan quotidien, rappels.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/daily.dart';
import '../../core/ai_coach.dart';
import '../../core/models.dart';
import '../../core/now.dart';
import '../../core/recap.dart';
import '../../core/occasions.dart';
import '../../services/session.dart';
import '../challenges.dart';
import '../common.dart';
import '../onboarding.dart';
import '../watch_widgets.dart';
import 'cycle_card.dart';
import 'progress_tab.dart' show bilanDue, photosNeeded, startWeeklyCheckin;
import 'wellbeing_card.dart';
import '../../services/sounds.dart';

class TodayTab extends StatelessWidget {
  const TodayTab({super.key, required this.client, required this.date, this.onMessageCoach, this.onOpenTab});
  final ClientData client;
  final DateTime date;
  final VoidCallback? onMessageCoach;

  /// Ouvre un onglet (1 = Repas, 2 = Séance) depuis la carte « Maintenant ».
  final void Function(int tab)? onOpenTab;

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
    final waists = [for (final m in client.measurements) if ((m['data'] as Map)['waist'] is num) ((m['data'] as Map)['waist'] as num).toDouble()];
    final records = client.sessions.fold<int>(0, (n, x) => n + (((x['data'] as Map?)?['sets'] as List?) ?? const []).where((e) => e is Map && e['pr'] == true).length);
    final badges = earnedBadges(
      streakDays: streakDays,
      totalSessions: client.sessions.length,
      kgChange: weightChange,
      checkins: client.checkins.length,
      challengesWon: client.challengesWon,
      records: records,
      fullWeeks: fullWeeksInARow(client.sessions, p.trainingDaysPerWeek, DateTime.now()),
      waistChange: waists.length < 2 ? 0 : waists.last - waists.first,
    );

    // Bilan énergétique : dépense réelle (Samsung Health) ou estimée.
    final burned = (log['totalKcal'] as num?)?.toDouble() ?? ((log['activeKcal'] as num?) != null ? t.tdee / p.activity.factor * 1.1 + (log['activeKcal'] as num).toDouble() : null);
    final realDeficit = (burned ?? t.tdee.toDouble()) - eaten.kcal;
    final plannedDeficit = t.tdee - t.kcal;

    Future<void> setContext(DayContext c) => guard(context, () => client.updateDayLog(date, {'context': c.toJson()}));

    final cs = Theme.of(context).colorScheme;
    final remaining = t.kcal - eaten.kcal;
    final loggedMeals = client.foodsOn(key).length;
    final first = s.user!.name.split(' ').first;
    final hour = DateTime.now().hour;
    final hello = hour < 5 ? tr('Bonne nuit') : (hour < 18 ? tr('Bonjour') : tr('Bonsoir'));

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

          // ---------- Nouvelle victoire (badge pas encore vu) ----------
          VictoryBanner(uid: client.uid, badges: badges),

          // ---------- Questionnaire express : compléter le profil plus tard ----------
          if (!p.detailsDone)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  key: const Key('complete-profile'),
                  leading: const IconBadge(Icons.tune, color: Color(0xFF7B61FF)),
                  title: Text(tr('Complète ton profil (2 min)')),
                  subtitle: Text(tr('Blessures, horaires, matériel et repas : ton plan devient encore plus précis.')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client, editing: true, initialStep: 2))),
                ),
              ),
            ),

          // ---------- Bilan du vendredi (dès 10 h, jusqu'à ce qu'il soit envoyé) ----------
          if (isoDate(date) == isoDate(DateTime.now()) && bilanDue(client, DateTime.now()))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  leading: const IconBadge(Icons.photo_camera, color: Color(0xFF7B61FF)),
                  title: Text(tr('C\'est l\'heure du bilan 📸')),
                  subtitle: Text(photosNeeded(client)
                      ? tr('4 photos (toutes les 2 semaines), poids et tour de taille : ton Coach IA compare et ajuste ton plan.')
                      : tr('Poids, tour de taille et ressenti en 1 minute : ton Coach IA ajuste ton plan.')),
                  trailing: FilledButton(onPressed: () => startWeeklyCheckin(context, client), child: Text(tr('Faire'))),
                ),
              ),
            ),

          // ---------- Résultat du dernier bilan du Coach IA (7 jours) ----------
          if (isoDate(date) == isoDate(DateTime.now())) AiWeekResultCard(client: client),

          // ---------- Maintenant : la prochaine chose à faire ----------
          if (isoDate(date) == isoDate(DateTime.now()))
            Builder(
              builder: (context) {
                final plan = client.dayPlan(date);
                final a = nextAction(
                  now: DateTime.now(),
                  meals: [for (final m in plan.meals) NowMeal(m.slot, m.dish.name, m.macros.kcal.round())],
                  eaten: ((log['mealsEaten'] as List?) ?? const []).cast<int>(),
                  workoutName: workout == null ? null : tr(workout.name),
                  workoutTime: workout == null ? null : suggestedTrainingTime(p, ctx, date: date),
                  workoutDone: log['workoutDone'] == true,
                  waterMl: water,
                  waterTargetMl: t.waterMl,
                );
                final (icon, color, tab) = switch (a.kind) {
                  NowKind.workout => (Icons.fitness_center, accent, 2),
                  NowKind.meal => (Icons.restaurant, stepsColor, 1),
                  NowKind.water => (Icons.water_drop, waterColor, null),
                  NowKind.done => (Icons.emoji_events, const Color(0xFFFFB400), null),
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      key: const Key('now-card'),
                      leading: IconBadge(icon, color: color),
                      title: Text(tr('Maintenant'), style: Theme.of(context).textTheme.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                          Text(a.subtitle),
                        ],
                      ),
                      trailing: tab != null && onOpenTab != null ? const Icon(Icons.chevron_right) : null,
                      onTap: tab != null && onOpenTab != null ? () => onOpenTab!(tab) : null,
                    ),
                  ),
                );
              },
            ),

          CycleTodayCard(client: client, date: date),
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
                          Text(remaining >= 0 ? tr('kcal restantes') : tr('kcal en trop'), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('Objectif ${t.kcal} kcal'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          _MacroBar(tr('Protéines'), eaten.protein, t.proteinG.toDouble(), color: proteinColor),
                          _MacroBar(tr('Glucides'), eaten.carbs, t.carbsG.toDouble(), color: carbsColor),
                          _MacroBar(tr('Lipides'), eaten.fat, t.fatG.toDouble(), color: fatColor),
                          _MacroBar(tr('Sel (max.)'), eaten.saltG, t.saltG, isMax: true),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Le bilan de la journée n'a de sens qu'une fois des repas notés : avant, un « déficit »
                // de 1900 kcal laisserait croire que sauter des repas est une réussite.
                if (loggedMeals >= 2) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        _HeroStat(tr('Mangé'), '${eaten.kcal.round()}'),
                        _HeroStat(tr('Dépensé'), burned == null ? '~${t.tdee}' : '${burned.round()}'),
                        _HeroStat(realDeficit >= 0 ? tr('Déficit réel') : tr('Surplus réel'), '${realDeficit.abs().round()}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      '${realDeficit >= 0 ? 'Déficit réel : ${realDeficit.round()}' : 'Surplus réel : ${(-realDeficit).round()}'} kcal · '
                      '${plannedDeficit >= 0 ? 'déficit prévu : $plannedDeficit' : 'surplus prévu : ${-plannedDeficit}'} kcal',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ] else
                  Text(tr('Note au moins 2 repas pour voir le bilan de ta journée (mangé, dépensé, déficit).'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
                  label: tr('Eau'),
                  value: (water / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), ''),
                  unit: '/ ${(t.waterMl / 1000).toStringAsFixed(1)} L',
                  ratio: t.waterMl == 0 ? 0 : water / t.waterMl,
                  actions: [
                    _MiniButton(icon: Icons.remove, tooltip: tr('-1 verre'), onTap: water <= 0 ? null : () {
                      Sounds.play(Sfx.tap);
                      client.updateDayLog(date, {'waterMl': (water - 250).clamp(0, 10000)});
                    }),
                    _MiniButton(icon: Icons.add, tooltip: tr('+1 verre (250 ml)'), filled: true, onTap: () {
                      Sounds.play(water < t.waterMl && water + 250 >= t.waterMl ? Sfx.celebrate : Sfx.water);
                      client.updateDayLog(date, {'waterMl': water + 250});
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  color: stepsColor,
                  icon: Icons.directions_walk,
                  label: tr('Pas'),
                  value: steps >= 1000 ? '${(steps / 1000).toStringAsFixed(1)}k' : steps.round().toString(),
                  unit: '/ ${(t.steps / 1000).toStringAsFixed(1)}k',
                  ratio: t.steps == 0 ? 0 : steps / t.steps,
                  actions: [_MiniButton(icon: Icons.flag, tooltip: tr('Ma cible de pas'), onTap: () => _editStepsGoal(context, t.steps))],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  color: sleepColor,
                  icon: Icons.bedtime,
                  label: tr('Sommeil'),
                  value: sleep == null ? '–' : sleep.toStringAsFixed(1),
                  unit: '/ ${p.sleepHours} h',
                  ratio: sleep == null ? 0 : sleep / p.sleepHours,
                  actions: [
                    _MiniButton(
                      icon: Icons.edit,
                      tooltip: tr('Heures de sommeil'),
                      onTap: () => _editNumber(context, tr('Heures de sommeil'), sleep ?? p.sleepHours, (v) => client.updateDayLog(date, {'sleepHours': v})),
                    ),
                  ],
                ),
              ),
            ],
          ),
          WellbeingCard(client: client, date: date, onMessageCoach: onMessageCoach),
          // ---------- Occasion spéciale : mariage, Aïd, invités… ----------
          Builder(builder: (context) {
            final occ = client.occasionOn(date);
            if (occ != null) {
              return Card(
                color: const Color(0xFFFFB400).withValues(alpha: 0.14),
                child: ListTile(
                  key: const Key('occasion-on'),
                  leading: const IconBadge(Icons.celebration, color: Color(0xFFFFB400)),
                  title: Text(tr('${occ.label} : profite !')),
                  subtitle: Text(tr('Tes repas du jour sont allégés pour garder ${occ.reserveKcal} kcal au repas de fête. Demain, $occasionNextDayCut kcal de moins, sans sauter de repas.')),
                  trailing: IconButton(
                    tooltip: tr('Retirer l\'occasion'),
                    icon: const Icon(Icons.close),
                    onPressed: () => guard(context, () => client.updateDayLog(date, {'occasion': null})),
                  ),
                ),
              );
            }
            return Card(
              child: ListTile(
                key: const Key('occasion-add'),
                leading: const IconBadge(Icons.celebration, color: Color(0xFFFFB400)),
                title: Text(tr('Une occasion aujourd\'hui ?')),
                subtitle: Text(tr('Mariage, Aïd, invités, restaurant : ton plan s\'adapte pour que tu en profites.')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final o = await showModalBottomSheet<Occasion>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr('Quelle occasion ?'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, runSpacing: 6, children: [
                            for (final x in Occasion.values) ActionChip(key: ValueKey('occasion_${x.name}'), label: Text(x.label), onPressed: () => Navigator.pop(ctx, x)),
                          ]),
                        ]),
                      ),
                    ),
                  );
                  if (o != null && context.mounted) await guard(context, () => client.updateDayLog(date, {'occasion': o.name}));
                },
              ),
            );
          }),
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
                      Text(tr('Mode du jour'), style: Theme.of(context).textTheme.titleMedium),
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
                      Text(tr('Séance :')),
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
                      title: Text(tr('Je jeûne aujourd\'hui')),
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
                title: Text(tr('Shour avant ${hhmm(fasting.fajr)} · Ftour à ${hhmm(fasting.maghrib)}')),
                subtitle: Text(tr('Horaires estimés pour ${p.city}. Vérifie avec le calendrier officiel.')),
              ),
            ),

          // ---------- Défis lancés par le coach ----------
          ClientChallenges(client: client),
          if (log['workoutMinutes'] != null) Text(tr('Activité enregistrée : ${log['workoutMinutes']} min')),

          // ---------- Le reste de la journée, replié pour garder l'écran lisible ----------
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: const Key('day-details'),
              leading: const Icon(Icons.expand_circle_down_outlined),
              title: Text(tr('Ma journée en détail')),
              subtitle: Text(tr('Pas, sommeil, séance, série, tendance et rappels')),
              childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              children: [
                _StepsProgress(
                  steps: steps.round(),
                  goal: t.steps,
                  source: client.overrides.steps != null ? tr('fixée pour toi') : (p.stepsGoal != null ? tr('ta cible') : tr('calculée selon ton objectif et ta journée')),
                  onEdit: () => _editStepsGoal(context, t.steps),
                  synced: s.health.supported,
                ),
                Card(
                  child: ListTile(
                    leading: const IconBadge(Icons.nights_stay, color: sleepColor),
                    title: Text(tr('Coucher conseillé : ${bedtime(p.wakeTime, p.sleepHours)}')),
                    subtitle: Text(sleep == null ? tr('Sommeil de la nuit : non renseigné') : tr('Sommeil de la nuit : ${sleep.toStringAsFixed(1)} h (objectif ${p.sleepHours} h)')),
                    trailing: s.health.supported
                        ? IconButton(
                            tooltip: tr('Synchroniser Samsung Health'),
                            icon: Icon(s.autoHealthSync ? Icons.sync : Icons.sync_disabled, color: s.autoHealthSync ? stepsColor : null),
                            onPressed: () => guard(context, () async {
                              final ok = await s.health.connect();
                              if (!ok) throw Exception(tr('Autorise Coach212 dans Health Connect (Samsung Health > Paramètres > Health Connect).'));
                              final d = await s.health.readDay(date);
                              if (d == null) throw Exception(tr('Aucune donnée trouvée pour ce jour.'));
                              await client.updateDayLog(date, d.toJson());
                              if (d.weightKg != null) await client.saveMeasurement(date, {'weight': d.weightKg});
                              if (!s.autoHealthSync) {
                                await s.setAutoHealthSync(true);
                                s.startHealthAutoSync();
                              }
                            }, success: tr('Samsung Health synchronisé · synchro auto activée')),
                          )
                        : null,
                  ),
                ),

                if (WatchActivityCard.hasData(log)) WatchActivityCard(log: log),

                // ---------- Série et badges ----------
                if (streakDays > 0 || badges.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        Pill(tr('$streakDays j d\'affilée'), icon: Icons.local_fire_department, color: accent),
                        for (final b in badges)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Pill('${b.emoji} ${b.label}', color: cs.primary),
                          ),
                      ],
                    ),
                  ),
                ],
                // ---------- Séance ----------
                if (workout != null)
                  Card(
                    child: ListTile(
                      leading: IconBadge(log['workoutDone'] == true ? Icons.check_circle : Icons.fitness_center, color: log['workoutDone'] == true ? stepsColor : accent),
                      title: Text(tr(workout.name)),
                      subtitle: Text(tr('${ctx.place.label} · conseillé à ${suggestedTrainingTime(p, ctx, date: date)} · ${workout.exercises.length} exercices')),
                    ),
                  ),

                // ---------- Tendances ----------
                if (adj != null || predicted != null) ...[
                  SectionTitle(tr('Tendance')),
                  if (adj != null)
                    Card(
                      child: ListTile(leading: const IconBadge(Icons.tune), title: Text(tr('Ajustement suggéré par ton Coach IA')), subtitle: Text(adj.reason)),
                    ),
                  if (predicted != null)
                    Card(
                      child: ListTile(
                        leading: const IconBadge(Icons.flag, color: accent),
                        title: Text(tr('Objectif ${p.targetWeightKg} kg estimé vers le ${frDate(predicted, weekday: false)} ${predicted.year}')),
                        subtitle: Text(tr('Selon ta tendance des 4 dernières semaines')),
                      ),
                    ),
                ],

                // ---------- Rappels ----------
                SectionTitle(
                  tr('Rappels du jour'),
                  trailing: s.remindersActive
                      ? TextButton.icon(
                          icon: const Icon(Icons.notifications_active),
                          label: Text(tr('Tester')),
                          onPressed: () => guard(context, () async {
                            final ok = await s.notifications.requestPermission(force: true);
                            await s.notifications.showNow(tr('Bois un verre d\'eau 💧'), tr('Test : tes rappels Coach212 fonctionnent.'), kind: 'eau');
                            final n = await s.scheduleReminders(force: true);
                            if (context.mounted) {
                              toast(context, ok ? tr('Notification de test envoyée · $n rappels programmés sur 7 jours') : tr('Notifications bloquées : autorise-les dans les réglages du téléphone'));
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
                              'eau' => tr('Eau'),
                              'seance' => tr('Entraînement'),
                              'pesee' => tr('Pesée'),
                              'bilan' => tr('Bilan du vendredi'),
                              _ => tr('Coucher'),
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
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            key: const Key('reminders-unsupported'),
                            s.notifications.iosNeedsHomeScreen
                                ? tr('Sur iPhone : touche Partager puis « Sur l\'écran d\'accueil », ouvre Coach212 depuis l\'icône et active les rappels ici.')
                                : kIsWeb
                                    ? tr('Ce navigateur ne gère pas les notifications : utilise Chrome, Edge, Firefox ou Safari, ou l\'app Android.')
                                    : tr('Les notifications de rappel fonctionnent dans l\'app Android.'),
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                if (t.notes.isNotEmpty) ...[const SizedBox(height: 8), for (final n in t.notes) Text('• $n', style: Theme.of(context).textTheme.bodySmall)],
              ],
            ),
          ),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Ma cible de pas par jour'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 12),
                Text(
                  '${goal.round()} pas',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
                ),
                Slider(value: goal.toDouble(), min: 2000, max: 25000, divisions: 46, label: '${goal.round()}', onChanged: (v) => set(() => goal = v)),
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final g in const [6000, 8000, 10000, 12000, 15000])
                      ChoiceChip(label: Text('${g ~/ 1000} 000'), selected: goal.round() == g, onSelected: (_) => set(() => goal = g.toDouble())),
                  ],
                ),
                if (client.overrides.steps != null) ...[
                  const SizedBox(height: 8),
                  Text(tr('Une cible de ${client.overrides.steps} pas a été fixée pour toi : elle reste prioritaire.'), style: Theme.of(ctx).textTheme.bodySmall, textAlign: TextAlign.center),
                ],
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.pop(ctx, goal.round()), child: Text(tr('Enregistrer ma cible'))),
                if (p.stepsGoal != null) TextButton(onPressed: () => Navigator.pop(ctx, 0), child: Text(tr('Revenir à la cible automatique'))),
              ],
            ),
          ),
        ),
      ),
    );
    if (res == null || !context.mounted) return;
    await guard(context, () {
      final updated = Profile.fromJson({...p.toJson(), 'stepsGoal': res == 0 ? null : res});
      return client.saveProfile(updated);
    }, success: res == 0 ? tr('Cible automatique') : tr('Cible : $res pas par jour'));
  }

  Future<void> _editNumber(BuildContext context, String title, double initial, Future<void> Function(double) onSave) async {
    final ctrl = TextEditingController(text: initial == initial.roundToDouble() ? initial.toInt().toString() : initial.toString());
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))), child: const Text('OK')),
        ],
      ),
    );
    if (v != null && context.mounted) await guard(context, () => onSave(v));
  }
}

class _MacroBar extends StatelessWidget {
  const _MacroBar(this.label, this.value, this.goal, {this.isMax = false, this.color});
  final Color? color;
  final String label;
  final double value;
  final double goal;
  final bool isMax;
  @override
  Widget build(BuildContext context) {
    final ratio = goal <= 0 ? 0.0 : value / goal;
    final over = isMax && ratio > 1;
    // Grammes ronds (pas de « 0.0 g ») ; le sel garde une décimale s'il en a une.
    String fmt(double v) => !isMax || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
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
            child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 5, color: over ? accent : (color ?? electric), backgroundColor: Colors.white.withValues(alpha: 0.14)),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconBadge(Icons.directions_walk, color: stepsColor, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_fmt(steps)} / ${_fmt(goal)} pas', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text(tr('Cible $source'), style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Pill('$pct %', color: ratio >= 1 ? stepsColor : (ratio >= 0.6 ? waterColor : accent)),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 12, color: stepsColor, backgroundColor: stepsColor.withValues(alpha: 0.15)),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    left <= 0 ? tr('Cible atteinte, bravo ! 🎉') : tr('Encore ${_fmt(left)} pas (environ ${(left / 100).ceil()} min de marche)'),
                    style: TextStyle(color: left <= 0 ? stepsColor : null, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.flag, size: 18), label: Text(tr('Ma cible'))),
              ],
            ),
            Text(
              synced ? tr('Pas mis à jour automatiquement par Samsung Health.') : tr('Les pas sont mis à jour automatiquement depuis l\'app Android (Samsung Health).'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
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
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Text(tr('Rappels programmés automatiquement pour les 7 prochains jours.'), style: TextStyle(fontSize: 12)),
      );
    }
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(Icons.notifications_off, color: cs.error),
      title: Text(tr('Notifications bloquées')),
      subtitle: Text(kIsWeb
          ? tr('Touche « Autoriser » puis accepte les notifications. Si rien ne se passe : cadenas à côté de l\'adresse du site > Notifications > Autoriser.')
          : tr('Sans elles, aucun rappel ne s\'affiche. Si rien ne se passe : Réglages du téléphone > Applications > Coach212 > Notifications.')),
      trailing: FilledButton(
        onPressed: () async {
          final s = AppScope.of(context);
          await s.notifications.requestPermission(force: true);
          await s.scheduleReminders(force: true);
          await _check();
        },
        child: Text(tr('Autoriser')),
      ),
    );
  }
}


/// Dernier ajustement du Coach IA (moins de 7 jours), affiché en grand sur l'écran Jour
/// au lieu d'être rangé dans Progrès.
class AiWeekResultCard extends StatefulWidget {
  const AiWeekResultCard({super.key, required this.client});
  final ClientData client;
  @override
  State<AiWeekResultCard> createState() => _AiWeekResultCardState();
}

class _AiWeekResultCardState extends State<AiWeekResultCard> {
  AiAdjustment? last;

  @override
  void initState() {
    super.initState();
    widget.client.api.aiCoach(widget.client.uid).then((s) {
      if (mounted) setState(() => last = s.lastApplied);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final a = last;
    if (a == null || DateTime.now().difference(a.createdAt).inDays >= 7) return const SizedBox.shrink();
    final text = (a.message ?? '').trim().isNotEmpty ? a.message!.trim() : a.reason;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: const Color(0xFF7B61FF).withValues(alpha: 0.10),
        child: ListTile(
          key: const Key('ai-week-result'),
          leading: const IconBadge(Icons.auto_awesome, color: Color(0xFF7B61FF)),
          title: Text(tr('Ton Coach IA a ajusté ton plan')),
          subtitle: Text(text, maxLines: 6, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}


/// Célèbre une victoire (badge) gagnée depuis la dernière ouverture. À la première ouverture,
/// les badges déjà gagnés sont notés sans fête, pour ne célébrer que les nouveaux.
class VictoryBanner extends StatefulWidget {
  const VictoryBanner({super.key, required this.uid, required this.badges});
  final String uid;
  final List<Achievement> badges;
  @override
  State<VictoryBanner> createState() => _VictoryBannerState();
}

class _VictoryBannerState extends State<VictoryBanner> {
  Set<String>? seen;
  String get _key => 'coach212_badges_seen_${widget.uid}';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) async {
      final saved = prefs.getStringList(_key);
      if (saved == null) await prefs.setStringList(_key, [for (final b in widget.badges) b.id]);
      if (mounted) setState(() => seen = (saved ?? [for (final b in widget.badges) b.id]).toSet());
    }).catchError((_) {});
  }

  Future<void> _ok(Achievement b) async {
    setState(() => seen = {...?seen, b.id});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, seen!.toList());
  }

  @override
  Widget build(BuildContext context) {
    final fresh = seen == null ? null : widget.badges.where((b) => !seen!.contains(b.id)).firstOrNull;
    if (fresh == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: const Color(0xFFFFB400).withValues(alpha: 0.18),
        child: ListTile(
          key: const Key('victory'),
          leading: Text(fresh.emoji, style: const TextStyle(fontSize: 30)),
          title: Text(tr('Nouvelle victoire !'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(fresh.label),
          trailing: FilledButton(onPressed: () => _ok(fresh), child: Text(tr('Super !'))),
        ),
      ),
    );
  }
}
