// Onglet « Séance » : séance du jour, suivi en direct (charges, dernière perf, records, progression) avec chrono de séance,
// minuteur de repos, minuteur des exercices en temps et fractionné guidé (son, vibration, notification).
import 'package:coach212/l10n/l10n.dart';
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/alternatives.dart';
import '../../core/countdown.dart';
import '../../core/energy.dart';
import '../../core/recovery.dart';
import '../../core/session_summary.dart';
import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/strength.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../../services/timer_alerts.dart';
import '../common.dart';
import '../exercise_swap.dart';
import '../exercise_video.dart';
import '../onboarding.dart';
import '../strength_widgets.dart';
import 'session_summary_screen.dart';
import 'sleep_sheet.dart';
import 'week_plan.dart';
import '../exercise_animation.dart';
import '../../core/exercise_anim.dart';
import '../../core/heart_rate.dart';
import '../../core/posture.dart' show postureNote, repCount;
import '../posture/posture_screen.dart' show PostureCard;
import '../../services/heart_rate_sensor.dart';
import 'heart_rate_screen.dart';
import 'gym_screen.dart';
import '../music_player.dart';

class TrainingTab extends StatelessWidget {
  const TrainingTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  /// « séance 18:30 – 19:30 » (planning) ou « conseillé à 18:30 ».
  String _timeLabel(Profile p, DayContext ctx) {
    final slot = plannedSession(p, date, fasting: ctx.fasting)?.slot;
    return slot != null ? tr('séance ${slot.label}') : tr('conseillé à ${suggestedTrainingTime(p, ctx, date: date)}');
  }

  @override
  Widget build(BuildContext context) {
    final p = client.profile!;
    final ctx = client.dayContext(date);
    final workout = client.workoutFor(date);
    final program = client.activeProgram;
    final prs = client.personalRecords();
    final done = client.dayLog(isoDate(date))['workoutDone'] == true;
    final t = Theme.of(context).textTheme;

    // Séance à la salle prévue aujourd'hui : créneau du planning, sinon heure conseillée + durée.
    final slot = plannedSession(p, date, fasting: ctx.fasting)?.slot;
    final gymSession = workout != null && !done && ctx.place == TrainingPlace.salle;
    final sessionStart = slot?.start ?? parseMinutes(suggestedTrainingTime(p, ctx, date: date));
    final sessionEnd = slot?.end ?? sessionStart + (p.weekPlan?.sessionMinutes ?? 60);

    return ListView(padding: const EdgeInsets.all(16), children: [
      const MusicCard(),
      if (p.place == TrainingPlace.salle || p.gym != null)
        GymCard(
          client: client,
          date: date,
          sessionStart: gymSession ? sessionStart : null,
          sessionEnd: gymSession ? sessionEnd : null,
        ),
      if (workout == null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.self_improvement),
            title: Text(tr('Pas de séance prévue aujourd\'hui')),
            subtitle: Text(tr('Récupération active : vise tes ${client.targets(date).steps} pas.')),
          ),
        )
      else ...[
        if (!done) RecoveryCard(client: client, date: date),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(tr(workout.name), style: t.titleLarge)),
                if (!done && program.workouts.length > 1)
                  TextButton.icon(
                    key: const ValueKey('change_workout'),
                    onPressed: () => _chooseWorkout(context, program),
                    icon: const Icon(Icons.swap_vert, size: 18),
                    label: Text(tr('Changer de séance')),
                  ),
              ]),
              if (client.chosenWorkoutIndex(date) != null)
                Row(children: [
                  Expanded(
                    child: Text(tr('Séance changée pour aujourd\'hui. Prévue : ${tr(program.workouts[client.plannedWorkoutIndex(date)].name)}'),
                        style: t.bodySmall),
                  ),
                  if (!done)
                    TextButton(
                      key: const ValueKey('back_to_planned_workout'),
                      onPressed: () => guard(context, () => client.chooseWorkout(date, null), success: tr('Séance prévue rétablie')),
                      child: Text(tr('Revenir')),
                    ),
                ]),
              Row(children: [
                Expanded(child: Text('${ctx.place.label} · ${_timeLabel(p, ctx)}')),
                TextButton.icon(
                  key: const ValueKey('training_week_plan'),
                  onPressed: () => openWeekPlan(context, client),
                  icon: const Icon(Icons.calendar_month, size: 18),
                  label: Text(tr('Planning')),
                ),
              ]),
              const SizedBox(height: 12),
              for (final e in workout.exercises)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: ExerciseThumb(exerciseId: e.exerciseId),
                  title: Text(e.exercise.name),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!done)
                      IconButton(
                        key: ValueKey('day_swap_${e.replaces ?? e.exerciseId}'),
                        icon: const Icon(Icons.swap_horiz),
                        tooltip: tr('Appareil absent ? Remplacer l\'exercice'),
                        onPressed: () => _swapForDay(context, e, workout.exercises),
                      ),
                    ExerciseVideoButton(exercise: e, onSwap: done ? null : () => _swapForDay(context, e, workout.exercises)),
                  ]),
                  onTap: () => openExerciseVideo(context, e, onSwap: done ? null : () => _swapForDay(context, e, workout.exercises)),
                  subtitle: Text([
                    if (e.replaced != null) 'remplace ${e.replaced!.name}',
                    tr('${e.sets} × ${e.reps}'),
                    if (e.restSec > 0) tr('repos ${e.restSec} s'),
                    if (prs[e.exerciseId] != null) tr('record ~${prs[e.exerciseId]!.round()} kg (1RM)'),
                    if (e.note.isNotEmpty) trLines(e.note),
                  ].join(' · ')),
                ),
              if (!done)
                Text(tr('Un appareil manque ? Touche ⇄ pour choisir un exercice qui travaille les mêmes muscles.'),
                    style: t.bodySmall),
              const SizedBox(height: 8),
              done
                  ? Chip(avatar: Icon(Icons.check_circle, color: Colors.green), label: Text(tr('Séance faite')))
                  : FilledButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: Text(tr('Démarrer la séance')),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: date, workout: workout))),
                    ),
            ]),
          ),
        ),
      ],
      PostureCard(client: client, date: date),
      SectionTitle(tr(program.name)),
      if (client.program == null)
        Padding(padding: EdgeInsets.only(bottom: 8), child: Text(tr('Programme créé pour toi selon ton profil, ton matériel et tes jours.'))),
      Card(
        child: ListTile(
          leading: const Icon(Icons.view_week_outlined),
          title: Text(tr('Système : ${(client.program?.split ?? client.activeSplit).label}')),
          subtitle: Text(client.program == null
              ? tr('Conseillé : ${client.activeSplit.timeLabel}')
              : tr('Programme personnalisé. Tu peux changer de système à tout moment.')),
          trailing: TextButton(
            key: const ValueKey('change_split'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client, editing: true, initialStep: 4))),
            child: Text(tr('Changer')),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.directions_run),
          title: Text(tr('Cardio : ${plannedCardio(p).label}')),
          subtitle: Text(client.program == null ? plannedCardio(p).description : tr('Programme personnalisé. Tu peux changer de cardio à tout moment.')),
          trailing: TextButton(
            key: const ValueKey('change_cardio'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnboardingScreen(client: client, editing: true, initialStep: 4))),
            child: Text(tr('Changer')),
          ),
        ),
      ),
      if (program.notes.isNotEmpty) Text(trLines(program.notes), style: t.bodySmall),
      for (final w in program.workouts.map((w) => applySwaps(w, client.swaps)))
        Card(
          child: ExpansionTile(
            title: Text(tr(w.name)),
            subtitle: Text('${w.exercises.length} exercices'),
            children: [
              for (final e in w.exercises)
                ListTile(
                  dense: true,
                  leading: ExerciseThumb(exerciseId: e.exerciseId),
                  title: Text(e.exercise.name),
                  subtitle: Text(tr('${e.sets} × ${e.reps}${e.replaced != null ? ' · remplace ${e.replaced!.name}' : ''}')),
                  trailing: ExerciseVideoButton(exercise: e),
                  onTap: () => openExerciseVideo(context, e),
                ),
            ],
          ),
        ),
      if (client.swaps.isNotEmpty) ...[
        SectionTitle(tr('Mes exercices remplacés')),
        Card(
          child: Column(children: [
            for (final e in client.swaps.entries)
              ListTile(
                dense: true,
                leading: const Icon(Icons.swap_horiz),
                title: Text(swapLabel(e.key, e.value)),
                subtitle: Text(tr('À chaque séance, tant que tu ne reviens pas à l\'exercice prévu.')),
                trailing: IconButton(
                  key: ValueKey('unswap_${e.key}'),
                  icon: const Icon(Icons.undo),
                  tooltip: tr('Revenir à l\'exercice prévu'),
                  onPressed: () => guard(context, () => client.setSwap(e.key, null), success: tr('Exercice prévu rétabli')),
                ),
              ),
          ]),
        ),
      ],
      if (trackedExercises(client.sessions).isNotEmpty) ...[
        SectionTitle(tr('Mes charges et records')),
        StrengthOverview(sessions: client.sessions),
      ],
      const SizedBox(height: 24),
    ]);
  }

  /// Choix d'une autre séance du programme pour aujourd'hui (par exemple Poussée au lieu de Jambes).
  Future<void> _chooseWorkout(BuildContext context, Program program) async {
    final planned = client.plannedWorkoutIndex(date);
    final current = client.chosenWorkoutIndex(date) ?? planned;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
            child: Text(tr('Quelle séance aujourd\'hui ?'), style: Theme.of(ctx).textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(tr('Les séances suivantes reprennent le cycle après celle que tu fais.'), style: Theme.of(ctx).textTheme.bodySmall),
          ),
          for (var i = 0; i < program.workouts.length; i++)
            ListTile(
              key: ValueKey('workout_option_$i'),
              leading: Icon(i == current ? Icons.radio_button_checked : Icons.radio_button_unchecked),
              title: Text(tr(program.workouts[i].name)),
              subtitle: Text([
                if (i == planned) tr('Prévue aujourd\'hui'),
                tr('${program.workouts[i].exercises.length} exercices'),
                program.workouts[i].exercises.map((e) => muscleLabels[e.exercise.muscle] ?? e.exercise.muscle.name).toSet().take(4).join(', '),
              ].join(' · ')),
              onTap: () => Navigator.of(ctx).pop(i),
            ),
        ]),
      ),
    );
    if (picked == null || picked == current || !context.mounted) return;
    await guard(context, () => client.chooseWorkout(date, program.workouts[picked].name),
        success: picked == planned ? tr('Séance prévue rétablie') : tr('Séance du jour : ${tr(program.workouts[picked].name)}'));
  }

  /// Remplacement choisi avant de démarrer : pour aujourd'hui, ou gardé pour les prochaines séances.
  Future<void> _swapForDay(BuildContext context, ProgramExercise e, List<ProgramExercise> all) async {
    final original = e.replaces ?? e.exerciseId;
    final p = client.profile!;
    final choice = await pickAlternative(context, e, dayEquipment(p, client.dayContext(date).place),
        offerKeep: true, keepByDefault: client.swaps.containsKey(original), inWorkout: {for (final x in all) x.exerciseId});
    if (choice == null || !context.mounted) return;
    await guard(context, () => client.swapForDay(date, original, choice.exerciseId, keep: choice.keep),
        success: choice.exerciseId == original
            ? tr('Exercice prévu rétabli')
            : '${exerciseById[choice.exerciseId]!.name} ${choice.keep ? 'à chaque séance' : 'pour aujourd\'hui'}');
  }
}

class LiveSession extends StatefulWidget {
  const LiveSession({super.key, required this.client, required this.date, required this.workout, this.heartRate, this.postureProgram});
  final ClientData client;
  final DateTime date;
  final Workout workout;
  /// Séance de la rubrique Posture (id du programme) : sans charges ni records, notée à part dans le journal du jour.
  final String? postureProgram;
  /// Capteur cardio (fourni par les tests ; sinon créé par la séance).
  final HeartRateMonitor? heartRate;
  @override
  State<LiveSession> createState() => _LiveSessionState();
}

class _SetEntry {
  _SetEntry(this.exerciseId);
  final String exerciseId;
  final weight = TextEditingController();
  final reps = TextEditingController();
  bool done = false;
  /// Record battu par cette série (texte), null sinon.
  String? record;
  /// Exercice en temps : durée réellement faite, en secondes.
  int? seconds;
  /// Dernières valeurs connues (pour reporter un changement sur les séries suivantes).
  String lastWeight = '', lastReps = '';

  SetLog get log => SetLog(double.tryParse(weight.text.replaceAll(',', '.').trim()) ?? 0, int.tryParse(reps.text.trim()) ?? 0);
}

/// Séance en cours gardée sur le téléphone : reprise telle quelle si l'app se ferme (appel, batterie…).
const kSessionDraft = ClientData.kSessionDraftPref;

/// Minuteur en cours : repos entre deux séries, ou effort d'un exercice en temps.
enum _Phase { rest, work }

class _LiveSessionState extends State<LiveSession> {
  /// Chrono de la séance (les pauses ne comptent pas).
  PausableClock chrono = PausableClock();
  /// Exercices de la séance (le client peut en remplacer un si l'appareil manque).
  late final List<ProgramExercise> items = [...widget.workout.exercises];
  late final List<List<_SetEntry>> sets = [for (final e in items) _entries(e)];
  /// Historique de chaque exercice avant cette séance (charges et records suivis par exercice réellement fait).
  late final List<List<ExercisePerf>> history = [for (final e in items) _history(e.exerciseId)];
  late final List<Suggestion?> suggestions = [for (var i = 0; i < items.length; i++) _suggest(i)];

  bool get posture => widget.postureProgram != null;

  /// Exercice sans charge ni record : séance de posture, ou exercice de posture placé dans une séance de muscu.
  bool _bodyOnly(int i) => posture || items[i].exercise.muscle == Muscle.posture;

  /// Posture : ni dernière perf ni records (mouvements de mobilité, pas de charge).
  List<ExercisePerf> _history(String exerciseId) => posture ? <ExercisePerf>[] : exerciseHistory(widget.client.sessions, exerciseId);

  Suggestion? _suggest(int i) {
    if (_bodyOnly(i)) return null;
    final s = suggestForSession(items[i], history[i].lastOrNull, widget.client.aiLoads[items[i].exerciseId]);
    // Mauvaise nuit : charge proposée allégée (-10 % ou -20 %).
    final factor = widget.client.appliedRecovery(widget.date)?.loadFactor ?? 1;
    if (s == null || factor >= 1 || s.weight <= 0) return s;
    return Suggestion(lightenLoad(s.weight, factor), s.reps,
        '${s.reason} ${tr('Allégée de ${((1 - factor) * 100).round()} % après ta nuit.')}');
  }

  /// Minuteur affiché (null : aucun).
  Countdown? countdown;
  _Phase phase = _Phase.rest;
  /// Effort : la série chronométrée. Repos : la prochaine série à faire.
  int timerItem = 0, timerSet = 0;
  /// Fractionné lancé : effort et récupération s'enchaînent tout seuls.
  int? intervalsItem;
  Timer? _ticker;
  int _lastLeft = -1;
  /// Mode « un exercice à la fois » (choix gardé sur le téléphone) et exercice affiché.
  bool focus = false;
  int focusIndex = 0;
  static const kFocusPref = 'coach212_session_focus';

  /// Capteur cardio Bluetooth branché sur la séance (facultatif).
  late final HeartRateMonitor hr = widget.heartRate ?? HeartRateMonitor();

  /// Bat 4 fois par seconde : redessine le chrono et le minuteur sans reconstruire tout l'écran.
  final _beat = ValueNotifier<int>(0);

  List<_SetEntry> _entries(ProgramExercise e) => [for (var i = 0; i < e.sets; i++) _SetEntry(e.exerciseId)];

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < sets.length; i++) {
      _prefill(i);
    }
    _restoreDraft().then((_) => _loadFocus());
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    TimerAlerts.keepScreenOn(true);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _beat.dispose();
    if (widget.heartRate == null) hr.dispose();
    TimerAlerts.cancelEnd();
    TimerAlerts.keepScreenOn(false);
    super.dispose();
  }

  Future<void> _loadFocus() async {
    final on = (await SharedPreferences.getInstance()).getBool(kFocusPref) ?? false;
    if (!mounted || !on) return;
    setState(() {
      focus = true;
      focusIndex = _nextTarget(0)?.$1 ?? 0;
    });
  }

  void _toggleFocus() {
    setState(() {
      focus = !focus;
      if (focus) focusIndex = _nextTarget(0)?.$1 ?? 0;
    });
    SharedPreferences.getInstance().then((p) => p.setBool(kFocusPref, focus));
  }

  /// Mode un exercice à la fois : l'exercice en grand, navigation, et l'aperçu du suivant.
  List<Widget> _focusView(BuildContext context) {
    final i = focusIndex.clamp(0, items.length - 1);
    final t = Theme.of(context).textTheme;
    final next = i + 1 < items.length ? items[i + 1] : null;
    return [
      Row(children: [
        IconButton(
          key: const ValueKey('focus_prev'),
          tooltip: tr('Exercice précédent'),
          icon: const Icon(Icons.chevron_left),
          onPressed: i > 0 ? () => setState(() => focusIndex = i - 1) : null,
        ),
        Expanded(child: Text(tr('Exercice ${i + 1}/${items.length}'), textAlign: TextAlign.center, style: t.titleMedium)),
        IconButton(
          key: const ValueKey('focus_next'),
          tooltip: tr('Exercice suivant'),
          icon: const Icon(Icons.chevron_right),
          onPressed: i + 1 < items.length ? () => setState(() => focusIndex = i + 1) : null,
        ),
      ]),
      _exerciseCard(context, i, focus: true),
      if (next != null)
        Card(
          key: const ValueKey('focus_upnext'),
          child: ListTile(
            leading: ExerciseThumb(exerciseId: next.exerciseId, width: 44),
            title: Text(tr('Ensuite : ${next.exercise.name}')),
            subtitle: Text(tr('${next.sets} × ${next.reps}${next.restSec > 0 ? ' · repos ${next.restSec} s' : ''}')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => focusIndex = i + 1),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(tr('Dernier exercice : touche « Terminer » quand tu as fini.'), textAlign: TextAlign.center, style: t.bodySmall),
        ),
    ];
  }

  String get _draftKey => '${widget.client.uid}|${isoDate(widget.date)}|${widget.workout.name}';
  String get _draftPref => posture ? ClientData.kPostureDraftPref : kSessionDraft;

  /// Écrit la séance en cours sur le téléphone (à chaque série cochée, charge tapée ou exercice remplacé).
  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_draftPref, jsonEncode({
      'key': _draftKey,
      ...chrono.toJson(),
      if (hr.stats.toJson() != null) 'hr': hr.stats.toJson(),
      'items': [for (final e in items) {'exerciseId': e.exerciseId, 'replaces': e.replaces}],
      'sets': [
        for (final l in sets) [for (final x in l) {'w': x.weight.text, 'r': x.reps.text, 'done': x.done, 'pr': x.record, if (x.seconds != null) 's': x.seconds}],
      ],
    }));
  }

  Future<void> _clearDraft() async => (await SharedPreferences.getInstance()).remove(_draftPref);

  /// Reprend la séance laissée en cours (même jour, même séance).
  Future<void> _restoreDraft() async {
    final raw = (await SharedPreferences.getInstance()).getString(_draftPref);
    if (raw == null || !mounted) return;
    final d = jsonDecode(raw) as Map<String, dynamic>;
    if (d['key'] != _draftKey) return;
    final savedItems = (d['items'] as List).cast<Map>();
    final savedSets = (d['sets'] as List).cast<List>();
    if (savedItems.length != items.length) return;
    var any = false;
    setState(() {
      chrono = PausableClock.fromJson(d) ?? chrono;
      if (hr.stats.count == 0) hr.stats.restore(d['hr'] as Map?);
      for (var i = 0; i < items.length; i++) {
        final id = savedItems[i]['exerciseId'] as String?;
        if (id != null && id != items[i].exerciseId) {
          items[i] = swapExercise(items[i], id);
          sets[i] = _entries(items[i]);
          history[i] = _history(id);
          suggestions[i] = _suggest(i);
        }
        final l = savedSets[i].cast<Map>();
        for (var j = 0; j < sets[i].length && j < l.length; j++) {
          sets[i][j].weight.text = l[j]['w'] as String? ?? '';
          sets[i][j].reps.text = l[j]['r'] as String? ?? '';
          sets[i][j].done = l[j]['done'] == true;
          sets[i][j].record = l[j]['pr'] as String?;
          sets[i][j].seconds = (l[j]['s'] as num?)?.toInt();
          sets[i][j]
            ..lastWeight = sets[i][j].weight.text
            ..lastReps = sets[i][j].reps.text;
          any = any || sets[i][j].done;
        }
      }
    });
    if (any && mounted) toast(context, tr('Séance reprise là où tu l\'avais laissée'));
  }

  /// Pré-remplit chaque série avec la proposition (ou la dernière performance) : il suffit de cocher.
  void _prefill(int i) {
    if (items[i].duration != null) return;
    if (_bodyOnly(i)) {
      for (final s in sets[i]) {
        s.reps.text = s.lastReps = '${repCount(items[i].reps)}';
      }
      return;
    }
    final last = history[i].lastOrNull?.sets;
    for (var j = 0; j < sets[i].length; j++) {
      final sug = suggestions[i];
      final prev = last == null || last.isEmpty ? null : last[j.clamp(0, last.length - 1)];
      final w = sug?.weight ?? prev?.weight ?? 0;
      final r = sug?.reps ?? prev?.reps;
      if (w > 0) sets[i][j].weight.text = formatKg(w);
      if (r != null && r > 0) sets[i][j].reps.text = '$r';
      sets[i][j]
        ..lastWeight = sets[i][j].weight.text
        ..lastReps = sets[i][j].reps.text;
    }
  }

  Set<Equipment> get _equipment {
    final p = widget.client.profile;
    return p == null ? {Equipment.salleComplete} : dayEquipment(p, widget.client.dayContext(widget.date).place);
  }

  /// Remplace l'exercice i (appareil absent ou occupé) : nouvelles séries, historique et proposition de charge du nouvel exercice.
  Future<void> _swap(int i) async {
    final pe = items[i];
    final original = pe.replaces ?? pe.exerciseId;
    final client = widget.client;
    final anyDone = sets[i].any((s) => s.done);
    final choice = await pickAlternative(context, pe, _equipment,
        offerKeep: true,
        keepByDefault: client.swaps.containsKey(original),
        inWorkout: {for (final e in items) e.exerciseId},
        warning: anyDone ? tr('Les séries déjà cochées de cet exercice seront effacées.') : null);
    if (choice == null || !mounted) return;
    if (choice.exerciseId != pe.exerciseId) {
      if (countdown != null && (timerItem == i || intervalsItem == i)) _stopTimer();
      setState(() {
        items[i] = swapExercise(pe, choice.exerciseId);
        sets[i] = _entries(items[i]);
        history[i] = _history(items[i].exerciseId);
        suggestions[i] = _suggest(i);
        _prefill(i);
      });
      _saveDraft();
    }
    final keep = choice.keep && choice.exerciseId != original ? choice.exerciseId : null;
    if (client.swaps[original] != keep) {
      await guard(context, () => client.setSwap(original, keep),
          success: keep != null ? tr('Remplacement gardé pour les prochaines séances') : tr('Exercice prévu rétabli pour les prochaines séances'));
    }
  }

  /// Records de l'exercice i en tenant compte des séries déjà validées avant la série j.
  ExerciseRecords _recordsBefore(int i, int j) {
    var rec = ExerciseRecords.of(history[i]);
    for (var k = 0; k < j; k++) {
      if (sets[i][k].done) rec = rec.including(sets[i][k].log);
    }
    return rec;
  }

  void _toggle(int i, int j, bool v) {
    final entry = sets[i][j];
    final timed = items[i].duration;
    if (v && timed != null) entry.seconds ??= timed.inSeconds;
    if (!v) entry.seconds = null;
    // La série chronométrée est cochée à la main : son minuteur s'arrête.
    if (countdown != null && phase == _Phase.work && timerItem == i && timerSet == j) _stopTimer();
    setState(() {
      entry.done = v;
      entry.record = v && timed == null && !_bodyOnly(i) ? _recordsBefore(i, j).beatenBy(entry.log) : null;
      // Les séries suivantes se comparent au nouveau record.
      for (var k = j + 1; k < sets[i].length; k++) {
        if (sets[i][k].done && timed == null && !_bodyOnly(i)) sets[i][k].record = _recordsBefore(i, k).beatenBy(sets[i][k].log);
      }
    });
    if (v && entry.record != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('🏆 Nouveau record sur ${items[i].exercise.name} : ${entry.record}'))));
    }
    // Mode un exercice à la fois : toutes les séries faites, on passe au suivant.
    if (v && focus && focusIndex == i && sets[i].every((s) => s.done)) {
      final n = _nextTarget(i);
      if (n != null) setState(() => focusIndex = n.$1);
    }
    if (v) _startRest(i);
    _saveDraft();
  }

  /// Prochaine série à faire : d'abord dans l'exercice en cours, puis dans les suivants, puis les oubliées.
  (int, int)? _nextTarget(int from) {
    for (var k = 0; k < items.length; k++) {
      final i = (from + k) % items.length;
      for (var j = 0; j < sets[i].length; j++) {
        if (!sets[i][j].done) return (i, j);
      }
    }
    return null;
  }

  /// Repos après une série de l'exercice i (durée prévue par le programme).
  void _startRest(int i) {
    final next = _nextTarget(i);
    final seconds = items[i].restSec;
    if (next == null || seconds <= 0) {
      // Fractionné sans récupération : l'effort suivant part tout de suite.
      if (next != null && intervalsItem == i && next.$1 == i) return _startWork(next.$1, next.$2);
      if (intervalsItem == i) intervalsItem = null;
      return _stopTimer();
    }
    if (intervalsItem == i && next.$1 != i) intervalsItem = null;
    _startTimer(_Phase.rest, Duration(seconds: seconds), next.$1, next.$2);
  }

  /// Lance le minuteur d'une série en temps (gainage, cardio, effort du fractionné).
  void _startWork(int i, int j) {
    final d = items[i].duration;
    if (d == null) return;
    TimerAlerts.go();
    _startTimer(_Phase.work, d, i, j);
  }

  void _startTimer(_Phase p, Duration d, int i, int j) {
    if (chrono.paused) chrono.resume();
    final c = Countdown(d);
    setState(() {
      countdown = c;
      phase = p;
      timerItem = i;
      timerSet = j;
      _lastLeft = c.secondsLeft();
    });
    _scheduleEnd();
  }

  /// Notification de fin, vue si l'écran est verrouillé ou l'app en arrière-plan.
  void _scheduleEnd() {
    final c = countdown;
    TimerAlerts.cancelEnd();
    if (c == null || c.endsAt == null) return;
    final e = items[timerItem];
    if (phase == _Phase.rest) {
      TimerAlerts.scheduleEnd(c.endsAt!, tr('Repos terminé ⏱️'), tr('À toi : ${e.exercise.name}, série ${timerSet + 1}/${e.sets}'));
    } else {
      TimerAlerts.scheduleEnd(c.endsAt!, tr('Temps écoulé ⏱️'), tr('${e.exercise.name} : série ${timerSet + 1}/${e.sets} terminée'));
    }
  }

  void _stopTimer() {
    TimerAlerts.cancelEnd();
    if (countdown == null && intervalsItem == null) return;
    setState(() {
      countdown = null;
      intervalsItem = null;
    });
  }

  void _onTick() {
    if (!mounted) return;
    _beat.value++;
    final c = countdown;
    if (c == null || c.paused) return;
    final s = c.secondsLeft();
    if (s != _lastLeft) {
      if (s > 0 && s <= 3 && s < _lastLeft) TimerAlerts.tick();
      _lastLeft = s;
    }
    if (c.done()) _timerEnded();
  }

  void _timerEnded() {
    final i = timerItem, j = timerSet;
    final p = phase;
    setState(() => countdown = null);
    if (p == _Phase.work) {
      TimerAlerts.done();
      final d = items[i].duration;
      if (d != null) sets[i][j].seconds ??= d.inSeconds;
      _toggle(i, j, true);
      return;
    }
    // Fin du repos : le fractionné repart tout seul, sinon la clochette annonce la série suivante.
    if (intervalsItem == i && i < sets.length && j < sets[i].length && !sets[i][j].done) {
      _startWork(i, j);
    } else {
      TimerAlerts.done();
    }
  }

  /// Bouton ▶ / ■ d'une série en temps.
  void _toggleWork(int i, int j) {
    if (countdown != null && phase == _Phase.work && timerItem == i && timerSet == j) {
      _stopTimer();
    } else {
      if (intervalsItem != i) intervalsItem = null;
      _startWork(i, j);
    }
  }

  /// Fractionné : lance (ou arrête) l'enchaînement effort / récupération de l'exercice i.
  void _toggleIntervals(int i) {
    if (intervalsItem == i) return _stopTimer();
    final j = sets[i].indexWhere((s) => !s.done);
    if (j < 0) return;
    intervalsItem = i;
    _startWork(i, j);
  }

  /// Pause de toute la séance (chrono et minuteur).
  void _togglePause() {
    setState(() {
      if (chrono.paused) {
        chrono.resume();
        countdown?.resume();
      } else {
        chrono.pause();
        countdown?.pause();
      }
    });
    if (chrono.paused) {
      TimerAlerts.cancelEnd();
    } else {
      _scheduleEnd();
    }
    _saveDraft();
  }

  /// Chiffres de la séance pour l'écran de fin.
  SessionStats _stats({int kcal = 0}) {
    final done = [for (final l in sets) ...l.where((s) => s.done)];
    final records = <String, String>{};
    for (var i = 0; i < items.length; i++) {
      for (final s in sets[i]) {
        if (s.done && s.record != null) records[items[i].exercise.name] = s.record!;
      }
    }
    return SessionStats(
      duration: chrono.elapsed(),
      setsDone: done.length,
      setsPlanned: sets.fold(0, (n, l) => n + l.length),
      exercisesDone: sets.where((l) => l.isNotEmpty && l.every((s) => s.done)).length,
      exercisesPlanned: items.length,
      volumeKg: done.fold(0.0, (v, s) => v + s.log.weight * s.log.reps),
      effortSec: done.fold(0, (v, s) => v + (s.seconds ?? 0)),
      records: [for (final e in records.entries) '${e.key} : ${e.value}'],
      heartRateAvg: hr.stats.average,
      heartRateMax: hr.stats.max,
      kcal: kcal,
    );
  }

  /// Charge ou répétitions changées sur une série : les séries suivantes pas encore faites qui avaient la même valeur suivent.
  void _carryForward(int i, int j, {required bool weight}) {
    final e = sets[i][j];
    final value = weight ? e.weight.text : e.reps.text;
    final old = weight ? e.lastWeight : e.lastReps;
    for (var k = j + 1; k < sets[i].length; k++) {
      final n = sets[i][k];
      if (n.done) continue;
      final c = weight ? n.weight : n.reps;
      if (c.text != old && c.text.isNotEmpty) break;
      c.text = value;
      if (weight) {
        n.lastWeight = value;
      } else {
        n.lastReps = value;
      }
    }
    if (weight) {
      e.lastWeight = value;
    } else {
      e.lastReps = value;
    }
    _saveDraft();
  }

  /// Séance de posture : notée dans le journal du jour, puis écran de fin.
  Future<void> _finishPosture() async {
    final stats = _stats();
    var ok = false;
    await guard(context, () async {
      await widget.client.savePosture(widget.date, widget.postureProgram!, minutes: (stats.duration.inSeconds / 60).round(), sets: stats.setsDone);
      ok = true;
    });
    if (!ok) return;
    _stopTimer();
    await _clearDraft();
    if (!mounted) return;
    Navigator.pushReplacement(
        context,
        MaterialPageRoute(
            builder: (_) => SessionSummaryScreen(
                workout: widget.workout.name,
                stats: stats,
                status: widget.client.offline ? tr('Pas de réseau : séance gardée sur le téléphone, envoyée dès le retour du réseau.') : tr('Séance de posture enregistrée'),
                note: postureNote(stats.setsDone, stats.setsPlanned))));
  }

  Future<void> finish() async {
    if (posture) return _finishPosture();
    final data = {
      'workout': widget.workout.name,
      'durationMin': chrono.elapsed().inMinutes,
      'sets': [
        for (var i = 0; i < sets.length; i++)
          for (final s in sets[i])
            if (s.done)
              {
                'exerciseId': s.exerciseId,
                'weight': s.log.weight,
                'reps': s.log.reps,
                if (s.seconds != null) 'seconds': s.seconds,
                if (s.record != null) 'pr': true,
                if (items[i].replaces != null) 'replaces': items[i].replaces,
              },
      ],
      // Exercices remplacés pendant la séance (vus par le coach dans l'historique).
      if (items.any((e) => e.replaces != null))
        'swaps': [for (final e in items) if (e.replaces != null) {'from': e.replaces, 'to': e.exerciseId}],
    };
    final records = sets.expand((l) => l).where((s) => s.done && s.record != null).map((s) => s.exerciseId).toSet().length;
    if (records > 0) data['records'] = records;
    // Calories estimées (durée, cardio, poids) : affichées en fin de séance et ajoutées au « Dépensé » du jour.
    // Poids inconnu (profil pas encore chargé) : 70 kg par défaut.
    final kcal = sessionKcal(data, widget.client.profile?.weightKg ?? 70).round();
    // Cardio mesuré par le capteur Bluetooth (moyenne, min, max).
    final heart = hr.stats.toJson();
    if (heart != null) data['heartRate'] = heart;
    var online = true;
    var ok = false;
    await guard(context, () async {
      online = await widget.client.saveSession(widget.date, data);
      ok = true;
    });
    if (!ok) return; // Erreur du serveur : la séance reste ouverte et gardée sur le téléphone.
    _stopTimer();
    await _clearDraft();
    if (widget.heartRate == null) hr.disconnect();
    if (!mounted) return;
    final status = !online
        ? tr('Pas de réseau : séance gardée sur le téléphone, envoyée dès le retour du réseau.')
        : records > 0
            ? tr('Séance enregistrée 💪 $records record${records > 1 ? 's' : ''} battu${records > 1 ? 's' : ''} !')
            : tr('Séance enregistrée 💪');
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SessionSummaryScreen(workout: widget.workout.name, stats: _stats(kcal: kcal), status: status)));
  }

  /// Cellule d'une série en temps : durée visée, minuteur en cours ou durée faite.
  Widget _timedCell(int i, int j) {
    final running = countdown != null && phase == _Phase.work && timerItem == i && timerSet == j;
    final s = sets[i][j];
    return Row(children: [
      Expanded(
        child: running
            ? ValueListenableBuilder<int>(
                valueListenable: _beat,
                builder: (context, _, _) {
                  final c = countdown;
                  if (c == null) return const SizedBox.shrink();
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(formatClock(c.left() + const Duration(milliseconds: 999)),
                        key: ValueKey('work_left_${i}_$j'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    LinearProgressIndicator(value: c.progress()),
                  ]);
                },
              )
            : Text(s.done && s.seconds != null ? '✓ ${formatClock(Duration(seconds: s.seconds!))}' : tr(items[i].reps)),
      ),
      IconButton(
        key: ValueKey('timer_${i}_$j'),
        tooltip: running ? tr('Arrêter') : tr('Démarrer le minuteur'),
        icon: Icon(running ? Icons.stop_circle_outlined : Icons.play_circle_outline),
        onPressed: s.done && !running ? null : () => _toggleWork(i, j),
      ),
    ]);
  }

  /// Bandeau du minuteur en bas de l'écran : repos (avec la série suivante) ou effort en cours.
  Widget _timerPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: _beat,
      builder: (context, _, _) {
        final c = countdown;
        if (c == null) return const SizedBox.shrink();
        final e = items[timerItem];
        final rest = phase == _Phase.rest;
        final label = rest
            ? (intervalsItem == timerItem ? tr('Récupération $timerSet/${e.sets}') : tr('Repos'))
            : (e.isInterval ? tr('Effort ${timerSet + 1}/${e.sets}') : e.exercise.name);
        final sub = rest ? tr('Ensuite : ${e.exercise.name} · série ${timerSet + 1}/${e.sets}') : (c.paused ? tr('En pause') : null);
        return Container(
          key: const ValueKey('timer_panel'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
            color: rest ? scheme.secondaryContainer : scheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(value: 1 - c.progress(), strokeWidth: 4),
                Icon(rest ? Icons.timer : Icons.local_fire_department, size: 20),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            Text(formatClock(c.left() + const Duration(milliseconds: 999)),
                key: const ValueKey('timer_left'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()])),
            TextButton(
              key: const ValueKey('timer_plus'),
              onPressed: () {
                c.add(const Duration(seconds: 15));
                _scheduleEnd();
                _beat.value++;
              },
              child: Text(tr('+15 s')),
            ),
            TextButton(
              key: const ValueKey('timer_skip'),
              onPressed: () {
                if (phase == _Phase.rest) return _stopTimer();
                sets[timerItem][timerSet].seconds = (c.total - c.left()).inSeconds;
                _timerEnded();
              },
              child: Text(phase == _Phase.work ? tr('Fini') : tr('Passer')),
            ),
          ]),
        );
      },
    );
  }

  /// Cardio en direct (capteur Bluetooth) ou bouton pour en connecter un.
  Widget _heartRateCard(BuildContext context) {
    return ListenableBuilder(
      listenable: hr,
      builder: (context, _) {
        if (hr.link == HrLink.none) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('hr_connect'),
              icon: const Icon(Icons.monitor_heart_outlined),
              label: Text(tr('Connecter un capteur cardio')),
              onPressed: () => openHeartRateScan(context, hr),
            ),
          );
        }
        final s = hr.stats;
        final zone = hr.bpm == null ? null : heartRateZone(hr.bpm!, widget.client.profile?.age);
        final lost = hr.link == HrLink.lost;
        return Card(
          key: const ValueKey('hr_card'),
          child: ListTile(
            leading: Icon(lost ? Icons.heart_broken_outlined : Icons.favorite, color: lost ? null : Colors.red, size: 32),
            title: Text(
              hr.bpm == null || lost ? (lost ? tr('Capteur déconnecté') : tr('En attente du cardio…')) : tr('${hr.bpm} bpm'),
              key: const ValueKey('hr_bpm'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, fontFeatures: [FontFeature.tabularFigures()]),
            ),
            subtitle: Text([
              hr.deviceName ?? tr('Capteur cardio'),
              if (zone != null && !lost) tr('zone $zone'),
              if (s.average != null) tr('moy. ${s.average}'),
              if (s.max != null) tr('max ${s.max}'),
            ].join(' · ')),
            trailing: lost
                ? TextButton(key: const ValueKey('hr_reconnect'), onPressed: hr.reconnect, child: Text(tr('Reconnecter')))
                : IconButton(
                    key: const ValueKey('hr_disconnect'),
                    tooltip: tr('Déconnecter le capteur'),
                    icon: const Icon(Icons.link_off),
                    onPressed: hr.disconnect,
                  ),
          ),
        );
      },
    );
  }

  /// Barre de progression de la séance : séries et exercices faits.
  Widget _progress(BuildContext context) {
    final total = sets.fold<int>(0, (n, l) => n + l.length);
    final done = sets.fold<int>(0, (n, l) => n + l.where((s) => s.done).length);
    final exDone = sets.where((l) => l.isNotEmpty && l.every((s) => s.done)).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(key: const ValueKey('session_progress'), value: total == 0 ? 0 : done / total, minHeight: 8),
          ),
        ),
        const SizedBox(width: 10),
        Text(tr('$done/$total séries · $exDone/${items.length} exos'), key: const ValueKey('session_progress_text'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  /// Carte d'un exercice : séries à remplir, dernière perf, proposition, minuteurs.
  Widget _exerciseCard(BuildContext context, int i, {bool focus = false}) {
    return Card(
      key: ValueKey('exercise_${i}_${items[i].exerciseId}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: ExerciseThumb(exerciseId: items[i].exerciseId, width: 48)),
            Expanded(child: Text(items[i].exercise.name, style: Theme.of(context).textTheme.titleMedium)),
            TextButton.icon(
              key: ValueKey('swap_$i'),
              icon: const Icon(Icons.swap_horiz),
              label: Text(tr('Remplacer')),
              onPressed: () => _swap(i),
            ),
            ExerciseVideoButton(exercise: items[i], onSwap: () => _swap(i)),
          ]),
          if (focus && hasAnimation(items[i].exerciseId))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: AspectRatio(aspectRatio: 1, child: ExerciseAnimation(key: ValueKey('focus_anim_${items[i].exerciseId}'), exerciseId: items[i].exerciseId)),
                ),
              ),
            ),
          if (items[i].replaced != null)
            Text(tr('Remplace ${items[i].replaced!.name}'), style: TextStyle(fontSize: 12, color: Colors.orange.shade800)),
          Text(tr('Objectif : ${items[i].sets} × ${items[i].reps}${items[i].exercise.howTo.isNotEmpty ? ' · ${items[i].exercise.howTo}' : ''}')),
          if (items[i].note.isNotEmpty) Text(trLines(items[i].note), style: Theme.of(context).textTheme.bodySmall),
          if (history[i].isEmpty && items[i].replaces != null && repRange(items[i].reps) != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Première fois sur cet exercice : prends une charge qui te laisse 2 répétitions en réserve.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          if (history[i].isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Dernière fois (${frDate(history[i].last.date, weekday: false)}) : ${history[i].last.summary}'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          if (suggestions[i] != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(children: [
                const Icon(Icons.trending_up, size: 16, color: Colors.green),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(tr('Proposé : ${suggestions[i]!.label}. ${suggestions[i]!.reason}'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.green.shade700)),
                ),
              ]),
            ),
          if (items[i].isInterval && sets[i].any((s) => !s.done))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                key: ValueKey('intervals_$i'),
                icon: Icon(intervalsItem == i ? Icons.stop : Icons.play_arrow),
                label: Text(intervalsItem == i
                    ? tr('Arrêter le fractionné')
                    : tr('Lancer le fractionné : ${items[i].sets} × ${items[i].reps} / ${items[i].restSec} s')),
                onPressed: () => _toggleIntervals(i),
              ),
            ),
          for (var j = 0; j < sets[i].length; j++)
            Row(children: [
              SizedBox(width: 56, child: Text(tr('Série ${j + 1}'))),
              if (items[i].duration != null)
                Expanded(child: _timedCell(i, j))
              else ...[
                if (!_bodyOnly(i)) ...[
                Expanded(
                  child: TextField(
                    key: ValueKey('kg_${i}_$j'),
                    controller: sets[i][j].weight,
                    onChanged: (_) => _carryForward(i, j, weight: true),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'kg'),
                  ),
                ),
                const SizedBox(width: 8),
                ],
                Expanded(
                  child: TextField(
                    key: ValueKey('reps_${i}_$j'),
                    controller: sets[i][j].reps,
                    onChanged: (_) => _carryForward(i, j, weight: false),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'reps'),
                  ),
                ),
              ],
              Checkbox(key: ValueKey('done_${i}_$j'), value: sets[i][j].done, onChanged: (v) => _toggle(i, j, v ?? false)),
              SizedBox(
                width: 24,
                child: sets[i][j].record == null
                    ? null
                    : Tooltip(message: tr('Record : ${sets[i][j].record}'), child: const Icon(Icons.emoji_events, color: Colors.amber, size: 20)),
              ),
            ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.workout;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(w.name)),
        bottom: PreferredSize(preferredSize: const Size.fromHeight(26), child: _progress(context)),
        actions: [
          IconButton(
            key: const ValueKey('focus_mode'),
            tooltip: focus ? tr('Voir tous les exercices') : tr('Un exercice à la fois'),
            icon: Icon(focus ? Icons.view_agenda_outlined : Icons.fullscreen),
            onPressed: _toggleFocus,
          ),
          ValueListenableBuilder<int>(
            valueListenable: _beat,
            builder: (context, _, _) => Center(
              child: Text(formatClock(chrono.elapsed()),
                  key: const ValueKey('session_clock'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
          IconButton(
            key: const ValueKey('session_pause'),
            tooltip: chrono.paused ? tr('Reprendre la séance') : tr('Mettre la séance en pause'),
            icon: Icon(chrono.paused ? Icons.play_arrow : Icons.pause),
            onPressed: _togglePause,
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (chrono.paused)
          Card(
            color: Theme.of(context).colorScheme.tertiaryContainer,
            child: ListTile(
              leading: const Icon(Icons.pause_circle),
              title: Text(tr('Séance en pause')),
              subtitle: Text(tr('Le chrono et le minuteur sont arrêtés.')),
              trailing: FilledButton(onPressed: _togglePause, child: Text(tr('Reprendre'))),
            ),
          ),
        const MusicCard(),
        if (!posture && (heartRateSupported || widget.heartRate != null)) _heartRateCard(context),
        if (focus) ..._focusView(context) else for (var i = 0; i < items.length; i++) _exerciseCard(context, i),
        const SizedBox(height: 120),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _timerPanel(context),
            FilledButton(onPressed: finish, child: Text(tr('Terminer'))),
          ]),
        ),
      ),
    );
  }
}
