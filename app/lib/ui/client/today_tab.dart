// Onglet « Jour » en tuiles : conseil du Coach IA, kcal à manger, eau, pas, sommeil, séance ;
// mode du jour dans l'en-tête, bilan calories et rappels dans « Ma journée en détail ».
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/daily.dart';
import '../../core/ai_coach.dart';
import '../../core/models.dart';
import '../../core/now.dart';
import '../../core/plate.dart';
import '../../core/recap.dart';
import '../../core/recovery.dart';
import '../../core/occasions.dart';
import '../../services/session.dart';
import '../challenges.dart';
import '../mind/mind_screen.dart';
import '../common.dart';
import '../onboarding.dart';
import '../watch_widgets.dart';
import 'meals_tab.dart' show FoodPicker;
import 'scan_food.dart';
import 'cycle_card.dart';
import 'calorie_levels.dart';
import '../../core/energy.dart';
import 'food_budget.dart';
import 'ramadan_card.dart';
import 'progress_tab.dart' show bilanDue, photosNeeded, startWeeklyCheckin;
import 'sleep_sheet.dart';
import 'activity_screen.dart' show MoveTodayCard;
import 'wellbeing_card.dart';
import '../../services/sounds.dart';
import 'steps_victory.dart';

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
    final km = (log['distanceKm'] as num?)?.toDouble();
    // Calories de Samsung Health (Health Connect) : affichées telles quelles, le bilan les compte une seule fois (energy.dart).
    final activeKcal = (log['activeKcal'] as num?)?.toDouble();
    final totalKcal = (log['totalKcal'] as num?)?.toDouble();
    final sleep = (log['sleepHours'] as num?)?.toDouble();
    final workout = client.workoutFor(date);
    final reminders = remindersForDay(p, ctx, t.waterMl, date: date, drunkMl: client.waterDrunk(date), fromMinutes: client.waterRemindersFrom(date, DateTime.now()),
        nextDayFasting: client.dayContext(date.add(const Duration(days: 1))).fasting);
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
    // Les séances faites dans l'app et les pas sont ajoutés, sans compter deux fois ce que la montre a mesuré.
    final burn = dayBurn(p, log, client.sessions.where((x) => x['date'] == key));
    final burned = burn?.total;
    final realDeficit = (burned ?? t.tdee.toDouble()) - eaten.kcal;
    final plannedDeficit = t.tdee - t.kcal;

    final cs = Theme.of(context).colorScheme;
    final remaining = t.kcal - eaten.kcal;
    final loggedMeals = client.foodsOn(key).length;
    final first = s.user!.name.split(' ').first;
    final hour = DateTime.now().hour;
    final hello = hour < 5 ? tr('Bonne nuit') : hour < 12 ? tr('Bonjour') : hour < 18 ? tr('Bon après-midi') : tr('Bonsoir');

    return RefreshIndicator(
      // Tirer vers le bas : montre synchronisée et données rechargées (plan, journal, ajustements du Coach IA).
      onRefresh: () async {
        await Future.wait([s.syncHealthNow(), client.load()]);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          // ---------- En-tête : prénom, mode du jour (touche pour changer), séance, série ----------
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
            child: InkWell(
              key: const Key('day-mode'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openDayMode(context, ctx),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(14), border: Border.all(color: lime, width: 2)),
                    child: Text(first.isEmpty ? '?' : first.characters.first.toUpperCase(), style: const TextStyle(fontFamily: 'Anton', color: lime, fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$hello $first', style: Theme.of(context).textTheme.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: [
                                '${ctx.mode.label}${ctx.fasting && ctx.mode != DayMode.jeune ? tr(' · jeûne') : ''}',
                                workout == null ? tr('Pas de séance') : tr('Séance à ${suggestedTrainingTime(p, ctx, date: date)}'),
                                if (streakDays > 1) tr('série $streakDays jours'),
                              ].join(' · '),
                            ),
                            const TextSpan(text: '  '),
                            TextSpan(text: tr('Changer'), style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface, decoration: TextDecoration.underline)),
                          ]),
                          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ---------- Nouvelle victoire (badge pas encore vu) ----------
          VictoryBanner(uid: client.uid, badges: badges),
          // Objectif de pas atteint : fête plein écran avec fanfare, une fois par jour.
          StepsVictoryWatcher(uid: client.uid, date: date, steps: steps.round(), goal: t.steps),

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

          // ---------- Coach IA : la prochaine chose à faire ----------
          if (isoDate(date) == isoDate(DateTime.now()))
            Builder(
              builder: (context) {
                final plan = client.dayPlan(date);
                final a = nextAction(
                  now: DateTime.now(),
                  meals: [for (final m in dayMealsSummary([for (final m in plan.meals) (m.slot, m.targetKcal)], log['plates'])) NowMeal(m.$1, m.$2, m.$3)],
                  eaten: ((log['mealsEaten'] as List?) ?? const []).cast<int>(),
                  workoutName: workout == null ? null : tr(workout.name),
                  workoutTime: workout == null ? null : suggestedTrainingTime(p, ctx, date: date),
                  workoutDone: log['workoutDone'] == true,
                  waterMl: water,
                  waterTargetMl: t.waterMl,
                );
                final tab = switch (a.kind) {
                  NowKind.workout => 2,
                  NowKind.meal => 1,
                  _ => null,
                };
                final dark = Theme.of(context).brightness == Brightness.dark;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: dark ? const Color(0xFF1C1C1C) : ink,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('now-card'),
                      onTap: tab != null && onOpenTab != null ? () => onOpenTab!(tab) : onMessageCoach,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: lime, borderRadius: BorderRadius.circular(10)),
                              child: const Text('IA', style: TextStyle(color: ink, fontWeight: FontWeight.w900, fontSize: 13)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(text: tr('Coach IA : '), style: const TextStyle(color: lime, fontWeight: FontWeight.w800)),
                                  TextSpan(text: a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  if (a.subtitle.isNotEmpty) TextSpan(text: '\n${a.subtitle}'),
                                ]),
                                style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4),
                              ),
                            ),
                            if (tab != null && onOpenTab != null) const Icon(Icons.chevron_right, color: Colors.white54),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

          CycleTodayCard(client: client, date: date),

          // ---------- Tuile citron : ce qu'il reste à manger ----------
          // Pas de « déficit » ici : avant le premier repas il afficherait ~1900 kcal et laisserait croire
          // que sauter des repas est une réussite. Le bilan mangé / dépensé est dans « Ma journée en détail ».
          Material(
            color: lime,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('kcal-tile'),
              onTap: onOpenTab == null ? null : () => onOpenTab!(1),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(remaining >= 0 ? tr('Il te reste à manger') : tr('Tu as dépassé ton objectif de'), style: const TextStyle(color: ink, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(children: [
                              TextSpan(text: _thousands(remaining.abs().round()), style: const TextStyle(fontFamily: 'Anton', fontSize: 40, height: 1.1)),
                              const TextSpan(text: ' kcal', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                            ]),
                            style: const TextStyle(color: ink),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _MacroPill(tr('P'), eaten.protein, t.proteinG.toDouble()),
                              _MacroPill(tr('G'), eaten.carbs, t.carbsG.toDouble()),
                              _MacroPill(tr('L'), eaten.fat, t.fatG.toDouble()),
                              if (eaten.saltG > t.saltG) _MacroPill(tr('Sel'), eaten.saltG, t.saltG, alert: true),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    RingProgress(
                      value: t.kcal == 0 ? 0 : eaten.kcal / t.kcal,
                      size: 76,
                      stroke: 9,
                      color: remaining < 0 ? saffron : ink,
                      track: ink.withValues(alpha: 0.12),
                      child: Text('${t.kcal == 0 ? 0 : (eaten.kcal / t.kcal * 100).round()} %', style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),

          // ---------- Mes calories : maintien, perdre, prendre (suit la dernière pesée) ----------
          CalorieLevelsCard(profile: p, weightKg: client.currentWeight, weightDate: client.weightPoints.isEmpty ? null : client.weightPoints.last.date),
          const SizedBox(height: 9),

          // ---------- Tuiles : eau, pas, sommeil, séance ----------
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Tile(
                  color: const Color(0xFFD6E8FF),
                  icon: Icons.water_drop_outlined,
                  value: (water / 1000).toStringAsFixed(1).replaceFirst('.', ','),
                  unit: '/ ${_liters(t.waterMl.toDouble())} L',
                  label: tr('Eau'),
                  ratio: t.waterMl == 0 ? 0 : water / t.waterMl,
                  actions: [
                    _MiniButton(icon: Icons.remove, tooltip: tr('-1 verre'), onTap: water <= 0 ? null : () {
                      Sounds.play(Sfx.tap);
                      client.updateDayLog(date, {'waterMl': (water - 250).clamp(0, 10000)});
                    }),
                    const SizedBox(width: 6),
                    _MiniButton(icon: Icons.add, tooltip: tr('+1 verre (250 ml)'), filled: true, onTap: () {
                      Sounds.play(water < t.waterMl && water + 250 >= t.waterMl ? Sfx.celebrate : Sfx.water);
                      client.updateDayLog(date, {'waterMl': water + 250, 'waterAt': DateTime.now().toUtc().toIso8601String()});
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _Tile(
                  color: const Color(0xFFFFE2C7),
                  icon: Icons.directions_walk,
                  value: _thousands(steps.round()),
                  unit: '/ ${(t.steps / 1000).toStringAsFixed(t.steps % 1000 == 0 ? 0 : 1)}k',
                  label: [tr('Pas'), if (km != null && km > 0) '${km.toStringAsFixed(1)} km', if (activeKcal != null && activeKcal > 0) '${activeKcal.round()} kcal'].join(' · '),
                  ratio: t.steps == 0 ? 0 : steps / t.steps,
                  actions: [
                    // Synchro Samsung Health coupée ou en échec : le bouton est sur la tuile, pas caché dans « Ma journée en détail ».
                    if (s.health.supported && (!s.autoHealthSync || s.healthFailed))
                      _MiniButton(
                        key: const ValueKey('steps_tile_connect_health'),
                        icon: Icons.sync,
                        tooltip: tr('Relier Samsung Health'),
                        filled: true,
                        onTap: () => _connectHealth(context, date),
                      ),
                    _MiniButton(icon: Icons.flag_outlined, tooltip: tr('Ma cible de pas'), onTap: () => _editStepsGoal(context, t.steps)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Tile(
                  color: const Color(0xFFE6DCFF),
                  icon: Icons.bedtime_outlined,
                  value: sleep == null ? '–' : sleep.toStringAsFixed(1).replaceFirst('.', ','),
                  unit: '/ ${p.sleepHours.toString().replaceFirst('.0', '').replaceFirst('.', ',')} h'
                      '${switch (client.sleepNight(date)?.effectiveQuality) { final q? => ' ${sleepQualityEmoji(q)}', null => '' }}',
                  label: tr('Sommeil · coucher ${bedtime(p.wakeTime, p.sleepHours)}'),
                  onTap: () => openSleepSheet(context, client, date),
                  actions: [
                    _MiniButton(
                      key: const ValueKey('sleep_edit'),
                      icon: Icons.edit_outlined,
                      tooltip: tr('Ma nuit'),
                      onTap: () => openSleepSheet(context, client, date),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _Tile(
                  key: const Key('workout-tile'),
                  color: const Color(0xFFF1F1EC),
                  icon: log['workoutDone'] == true ? Icons.check_circle_outline : Icons.fitness_center,
                  value: workout == null ? tr('Repos') : (log['workoutDone'] == true ? tr('Fait') : suggestedTrainingTime(p, ctx, date: date)),
                  unit: '',
                  label: workout == null ? tr('Pas de séance aujourd\'hui') : '${tr(workout.name)} · ${ctx.place.label}',
                  actions: [if (workout != null && onOpenTab != null) const Icon(Icons.chevron_right, color: ink)],
                  onTap: workout == null || onOpenTab == null ? null : () => onOpenTab!(2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          // ---------- Respiration & concentration (rubrique à part des séances) ----------
          const MindTodayCard(),
          const SizedBox(height: 9),
          // ---------- Activité en cours : marche, course, vélo… ----------
          MoveTodayCard(client: client, date: date),
          const SizedBox(height: 10),

          // ---------- Noter un repas en un geste ----------
          Row(
            children: [
              Expanded(child: _ActionButton(key: const Key('today-photo'), label: tr('Photo repas'), icon: Icons.photo_camera_outlined, primary: true, onTap: () => scanFood(context, client, date, mode: ScanMode.photo))),
              const SizedBox(width: 8),
              Expanded(child: _ActionButton(key: const Key('today-scan'), label: tr('Scanner'), icon: Icons.qr_code_scanner, onTap: () => scanFood(context, client, date, mode: ScanMode.barcode))),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  key: const Key('today-add-food'),
                  label: tr('Aliment'),
                  icon: Icons.add,
                  onTap: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => FoodPicker(client: client, date: date)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WellbeingCard(client: client, date: date, onMessageCoach: onMessageCoach),
          // ---------- Budget repas pas encore donné (clients déjà inscrits) ----------
          if (isoDate(date) == isoDate(DateTime.now()) && p.foodBudgetDh == null) FoodBudgetAskCard(client: client),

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
                  subtitle: Text([
                    tr('Tes repas du jour sont allégés pour garder ${occ.reserveKcal} kcal au repas de fête. Demain, $occasionNextDayCut kcal de moins, sans sauter de repas.'),
                    for (final tip in occasionTips(occ, p)) '• $tip',
                  ].join('\n')),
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
                subtitle: Text(tr('Mariage, Aïd al-Fitr, Aïd al-Adha, invités, restaurant : ton plan s\'adapte pour que tu en profites.')),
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
          // ---------- Ramadan : proposition du mode, nuit, eau, séance ----------
          RamadanCard(client: client, date: date),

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
              subtitle: Text(tr('Bilan calories, sel, pas, sommeil, séance, tendance et rappels')),
              childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              children: [
                // ---------- Bilan de la journée : mangé, dépensé, déficit, sel ----------
                Card(
                  key: const Key('energy-balance'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Objectif ${t.kcal} kcal'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        // Le bilan n'a de sens qu'une fois des repas notés : avant, un « déficit »
                        // de 1900 kcal laisserait croire que sauter des repas est une réussite.
                        if (loggedMeals >= 2) ...[
                          Row(
                            children: [
                              _Stat(tr('Mangé'), '${eaten.kcal.round()}'),
                              _Stat(tr('Dépensé'), burned == null ? '~${t.tdee}' : '${burned.round()}'),
                              _Stat(realDeficit >= 0 ? tr('Déficit réel') : tr('Surplus réel'), '${realDeficit.abs().round()}'),
                            ],
                          ),
                          if (burn != null && (burn.sessionKcal > 0 || burn.stepsKcal > 0 || burn.activityKcal > 0)) ...[
                            const SizedBox(height: 6),
                            Text(
                              key: const Key('burn-detail'),
                              [
                                if (burn.sessionKcal > 0) tr('Séance faite : ~${burn.sessionKcal.round()} kcal'),
                                if (burn.stepsKcal > 0) tr('Pas : ~${burn.stepsKcal.round()} kcal'),
                                if (burn.activityKcal > 0) tr('Activités : ~${burn.activityKcal.round()} kcal'),
                              ].join(' · '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            tr(plannedDeficit >= 0 ? 'Déficit prévu : $plannedDeficit kcal' : 'Surplus prévu : ${-plannedDeficit} kcal'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ] else
                          Text(tr('Note au moins 2 repas pour voir le bilan de ta journée (mangé, dépensé, déficit).'), style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 6),
                        Text(
                          tr('Sel : ${eaten.saltG.toStringAsFixed(1)} / ${t.saltG.toStringAsFixed(1)} g max.'),
                          style: TextStyle(fontSize: 13, color: eaten.saltG > t.saltG ? saffron : null, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
                _StepsProgress(
                  steps: steps.round(),
                  km: km,
                  activeKcal: activeKcal,
                  totalKcal: totalKcal,
                  goal: t.steps,
                  source: client.overrides.steps != null ? tr('Cible fixée pour toi') : (p.stepsGoal != null ? tr('Ta cible') : tr('Cible calculée selon ton objectif et ta journée')),
                  onEdit: () => _editStepsGoal(context, t.steps),
                  supported: s.health.supported,
                  autoSync: s.autoHealthSync,
                  lastSync: s.lastHealthSync,
                  failed: s.healthFailed,
                  onConnect: () => _connectHealth(context, date),
                ),
                Card(
                  child: ListTile(
                    leading: const IconBadge(Icons.nights_stay, color: sleepColor),
                    title: Text(tr('Coucher conseillé : ${bedtime(p.wakeTime, p.sleepHours)}')),
                    subtitle: Text(sleep == null ? tr('Sommeil de la nuit : non renseigné') : tr('Sommeil de la nuit : ${sleep.toStringAsFixed(1)} h (objectif ${p.sleepHours} h)')),
                    trailing: s.health.supported
                        ? IconButton(
                            tooltip: tr('Synchroniser Health Connect'),
                            icon: Icon(s.autoHealthSync ? Icons.sync : Icons.sync_disabled, color: s.autoHealthSync ? stepsColor : null),
                            onPressed: () => _connectHealth(context, date),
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
                      for (final kind in const ['eau', 'ramadan', 'seance', 'pesee', 'bilan', 'coucher'])
                        if (reminders.any((r) => r.kind == kind))
                          SwitchListTile(
                            dense: true,
                            secondary: Icon(switch (kind) {
                              'eau' => Icons.water_drop,
                              'ramadan' => Icons.nightlight_round,
                              'seance' => Icons.fitness_center,
                              'pesee' => Icons.monitor_weight,
                              'bilan' => Icons.photo_camera,
                              _ => Icons.bedtime,
                            }),
                            title: Text(switch (kind) {
                              'eau' => tr('Eau'),
                              'ramadan' => tr('Ftour et shour'),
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

  /// Mode du jour (bureau, télétravail, jeûne…) et lieu de la séance, dans une feuille ouverte depuis l'en-tête.
  Future<void> _openDayMode(BuildContext context, DayContext initial) async {
    var c = initial;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void pick(DayContext n) {
            set(() => c = n);
            guard(context, () => client.updateDayLog(date, {'context': n.toJson()}));
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Mode du jour'), style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(tr('Repas, séance et rappels s\'adaptent à ta journée.'), style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final m in DayMode.values)
                        ChoiceChip(
                          label: Text(m.label),
                          selected: c.mode == m,
                          onSelected: (_) => pick(DayContext(mode: m, place: m == DayMode.repos ? TrainingPlace.aucun : c.place, fasting: m == DayMode.jeune)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(tr('Séance :'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final pl in TrainingPlace.values)
                        ChoiceChip(label: Text(pl.label), selected: c.place == pl, onSelected: (_) => pick(DayContext(mode: c.mode, place: pl, fasting: c.fasting))),
                    ],
                  ),
                  if (c.mode != DayMode.jeune)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('Je jeûne aujourd\'hui')),
                      value: c.fasting,
                      onChanged: (v) => pick(DayContext(mode: c.mode, place: c.place, fasting: v)),
                    ),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('OK'))),
                ],
              ),
            ),
          );
        },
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
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({super.key, required this.icon, required this.tooltip, this.onTap, this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    // Couleurs fixes : les boutons sont posés sur des tuiles pastel, en mode clair comme en sombre.
    final style = IconButton.styleFrom(
      minimumSize: const Size(34, 34),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: filled ? ink : Colors.white.withValues(alpha: 0.75),
      foregroundColor: filled ? Colors.white : ink,
      disabledBackgroundColor: Colors.white.withValues(alpha: 0.4),
      disabledForegroundColor: ink.withValues(alpha: 0.3),
    );
    return IconButton(style: style, iconSize: 18, tooltip: tooltip, icon: Icon(icon), onPressed: onTap);
  }
}

/// Relie Samsung Health (via Health Connect), lit la journée et active la synchro automatique.
Future<void> _connectHealth(BuildContext context, DateTime date) {
  final s = AppScope.of(context);
  return guard(context, () async {
    final client = s.client!;
    final ok = await s.health.connect();
    if (!ok) throw Exception(tr('Autorise Coach212 dans Health Connect (Samsung Health > Paramètres > Health Connect).'));
    final d = await s.health.readDay(date);
    if (d == null || d.isEmpty) throw Exception(tr('Aucune donnée trouvée pour ce jour.'));
    await s.applyHealthDay(client, date, d);
    if (!s.autoHealthSync) {
      await s.setAutoHealthSync(true);
      s.startHealthAutoSync();
    }
  }, success: tr('Health Connect synchronisé · synchro auto activée'));
}

/// Progression des pas vers la cible du jour.
class _StepsProgress extends StatelessWidget {
  const _StepsProgress({
    required this.steps, this.km, this.activeKcal, this.totalKcal, required this.goal, required this.source, required this.onEdit,
    required this.supported, this.autoSync = false, this.lastSync, this.failed = false, this.onConnect,
  });
  final int steps;
  /// Kilomètres parcourus (Health Connect), null tant que la distance n'est pas lue.
  final double? km;
  /// Calories d'activité et totales de la journée (Samsung Health via Health Connect).
  final double? activeKcal;
  final double? totalKcal;
  final int goal;
  final String source;
  final VoidCallback onEdit;
  /// Téléphone Android : Health Connect peut être lu.
  final bool supported;
  final bool autoSync;
  final DateTime? lastSync;
  final bool failed;
  final VoidCallback? onConnect;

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
                      Text(tr('${_fmt(steps)} / ${_fmt(goal)} pas'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text(source, style: Theme.of(context).textTheme.bodySmall),
                      if (km != null && km! > 0)
                        Text(tr('${km!.toStringAsFixed(1)} km parcourus'), style: const TextStyle(fontWeight: FontWeight.w700, color: stepsColor)),
                      if ((activeKcal ?? 0) > 0 || (totalKcal ?? 0) > 0)
                        Text(
                          [
                            if ((activeKcal ?? 0) > 0) tr('${activeKcal!.round()} kcal d\'activité'),
                            if ((totalKcal ?? 0) > 0) tr('${totalKcal!.round()} kcal brûlées au total'),
                          ].join(' · '),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: accent),
                        ),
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
            if (!supported)
              Text(tr('Les pas sont mis à jour automatiquement depuis l\'app Android (Samsung Health).'), style: Theme.of(context).textTheme.bodySmall)
            else if (!autoSync || failed)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      autoSync
                          ? tr('Samsung Health ne répond pas : vérifie dans Health Connect que Coach212 peut lire les pas.')
                          : tr('Relie Samsung Health pour que tes pas se remplissent tout seuls.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('steps_connect_health'),
                    onPressed: onConnect,
                    icon: const Icon(Icons.sync, size: 18),
                    label: Text(autoSync ? tr('Réessayer') : tr('Relier')),
                  ),
                ],
              )
            else ...[
              if (km == null)
                // La distance demande une autorisation de plus : ceux qui avaient déjà relié Samsung Health la donnent ici.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('steps_allow_distance'),
                    onPressed: onConnect,
                    icon: const Icon(Icons.route, size: 18),
                    label: Text(tr('Afficher les km parcourus')),
                  ),
                ),
              Text(
                lastSync == null
                    ? tr('Lecture des pas de Samsung Health…')
                    : tr('Pas de Samsung Health, mis à jour à ${formatMinutes(lastSync!.hour * 60 + lastSync!.minute)}.'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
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

/// 1159 → « 1 159 ».
String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

/// 1500 ml → « 1,5 », 2000 → « 2 ».
String _liters(double ml) => (ml / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');

/// Pastille de macro sur la tuile citron : « P 32/144 ».
class _MacroPill extends StatelessWidget {
  const _MacroPill(this.label, this.value, this.goal, {this.alert = false});
  final String label;
  final double value;
  final double goal;
  final bool alert;
  @override
  Widget build(BuildContext context) {
    String fmt(double v) => alert ? v.toStringAsFixed(1) : v.round().toString();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: alert ? saffron.withValues(alpha: 0.35) : ink.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
      child: Text('$label ${fmt(value)}/${fmt(goal)}${alert ? ' g' : ''}', style: const TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// Tuile pastel (eau, pas, sommeil, séance). Texte toujours foncé : les pastels restent lisibles en mode sombre.
class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.color, required this.icon, required this.value, required this.unit, required this.label, this.ratio, this.actions = const [], this.onTap});
  final Color color;
  final IconData icon;
  final String value;
  final String unit;
  final String label;
  final double? ratio;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(9)),
                      child: Icon(icon, size: 17, color: ink),
                    ),
                    const Spacer(),
                    ...actions,
                  ],
                ),
                const Spacer(),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: value, style: const TextStyle(fontFamily: 'Anton', fontSize: 26, height: 1.1)),
                    if (unit.isNotEmpty) TextSpan(text: ' $unit', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                  style: const TextStyle(color: ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(label, style: const TextStyle(color: Color(0xFF3B3B36), fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (ratio != null) ...[
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: ratio!.clamp(0.0, 1.0), minHeight: 5, color: ink, backgroundColor: ink.withValues(alpha: 0.1)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton de la rangée « Photo repas · Scanner · Aliment ».
class _ActionButton extends StatelessWidget {
  const _ActionButton({super.key, required this.label, required this.icon, required this.onTap, this.primary = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = primary ? lime : (dark ? const Color(0xFF2A2A2A) : ink);
    final fg = primary ? ink : Colors.white;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 5),
              Flexible(child: Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}
