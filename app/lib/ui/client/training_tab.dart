// Onglet « Séance » : séance du jour, suivi en direct (charges, dernière perf, records, progression) avec minuteur de repos.
import 'package:coach212/l10n/l10n.dart';
import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/alternatives.dart';
import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/strength.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../common.dart';
import '../exercise_swap.dart';
import '../exercise_video.dart';
import '../onboarding.dart';
import '../strength_widgets.dart';
import 'week_plan.dart';
import '../exercise_animation.dart';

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
    final program = client.program ?? generateProgram(p, split: client.activeSplit);
    final prs = client.personalRecords();
    final done = client.dayLog(isoDate(date))['workoutDone'] == true;
    final t = Theme.of(context).textTheme;

    return ListView(padding: const EdgeInsets.all(16), children: [
      if (workout == null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.self_improvement),
            title: Text(tr('Pas de séance prévue aujourd\'hui')),
            subtitle: Text(tr('Récupération active : vise tes ${client.targets(date).steps} pas.')),
          ),
        )
      else ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(workout.name, style: t.titleLarge),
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
      SectionTitle(tr(program.name)),
      if (client.program == null)
        Padding(padding: EdgeInsets.only(bottom: 8), child: Text(tr('Programme proposé automatiquement en attendant celui de ton coach.'))),
      Card(
        child: ListTile(
          leading: const Icon(Icons.view_week_outlined),
          title: Text(tr('Système : ${(client.program?.split ?? client.activeSplit).label}')),
          subtitle: Text(client.program == null
              ? tr('Conseillé : ${client.activeSplit.timeLabel}')
              : tr('Programme envoyé par ton coach. Ton choix de système lui reste visible.')),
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
          subtitle: Text(client.program == null ? plannedCardio(p).description : tr('Programme envoyé par ton coach. Ton choix de cardio lui reste visible.')),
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
  const LiveSession({super.key, required this.client, required this.date, required this.workout});
  final ClientData client;
  final DateTime date;
  final Workout workout;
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

  SetLog get log => SetLog(double.tryParse(weight.text.replaceAll(',', '.').trim()) ?? 0, int.tryParse(reps.text.trim()) ?? 0);
}

/// Séance en cours gardée sur le téléphone : reprise telle quelle si l'app se ferme (appel, batterie…).
const kSessionDraft = 'coach212_session_draft';

class _LiveSessionState extends State<LiveSession> {
  DateTime started = DateTime.now();
  /// Exercices de la séance (le client peut en remplacer un si l'appareil manque).
  late final List<ProgramExercise> items = [...widget.workout.exercises];
  late final List<List<_SetEntry>> sets = [for (final e in items) _entries(e)];
  /// Historique de chaque exercice avant cette séance (charges et records suivis par exercice réellement fait).
  late final List<List<ExercisePerf>> history = [for (final e in items) exerciseHistory(widget.client.sessions, e.exerciseId)];
  late final List<Suggestion?> suggestions = [for (var i = 0; i < items.length; i++) _suggest(i)];

  Suggestion? _suggest(int i) => suggestForSession(items[i], history[i].lastOrNull, widget.client.aiLoads[items[i].exerciseId]);
  Timer? timer;
  int restLeft = 0;

  List<_SetEntry> _entries(ProgramExercise e) => [for (var i = 0; i < e.sets; i++) _SetEntry(e.exerciseId)];

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < sets.length; i++) {
      _prefill(i);
    }
    _restoreDraft();
  }

  String get _draftKey => '${widget.client.uid}|${isoDate(widget.date)}|${widget.workout.name}';

  /// Écrit la séance en cours sur le téléphone (à chaque série cochée, charge tapée ou exercice remplacé).
  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kSessionDraft, jsonEncode({
      'key': _draftKey,
      'started': started.toIso8601String(),
      'items': [for (final e in items) {'exerciseId': e.exerciseId, 'replaces': e.replaces}],
      'sets': [
        for (final l in sets) [for (final x in l) {'w': x.weight.text, 'r': x.reps.text, 'done': x.done, 'pr': x.record}],
      ],
    }));
  }

  Future<void> _clearDraft() async => (await SharedPreferences.getInstance()).remove(kSessionDraft);

  /// Reprend la séance laissée en cours (même jour, même séance).
  Future<void> _restoreDraft() async {
    final raw = (await SharedPreferences.getInstance()).getString(kSessionDraft);
    if (raw == null || !mounted) return;
    final d = jsonDecode(raw) as Map<String, dynamic>;
    if (d['key'] != _draftKey) return;
    final savedItems = (d['items'] as List).cast<Map>();
    final savedSets = (d['sets'] as List).cast<List>();
    if (savedItems.length != items.length) return;
    var any = false;
    setState(() {
      started = DateTime.tryParse(d['started'] as String? ?? '') ?? started;
      for (var i = 0; i < items.length; i++) {
        final id = savedItems[i]['exerciseId'] as String?;
        if (id != null && id != items[i].exerciseId) {
          items[i] = swapExercise(items[i], id);
          sets[i] = _entries(items[i]);
          history[i] = exerciseHistory(widget.client.sessions, id);
          suggestions[i] = _suggest(i);
        }
        final l = savedSets[i].cast<Map>();
        for (var j = 0; j < sets[i].length && j < l.length; j++) {
          sets[i][j].weight.text = l[j]['w'] as String? ?? '';
          sets[i][j].reps.text = l[j]['r'] as String? ?? '';
          sets[i][j].done = l[j]['done'] == true;
          sets[i][j].record = l[j]['pr'] as String?;
          any = any || sets[i][j].done;
        }
      }
    });
    if (any && mounted) toast(context, tr('Séance reprise là où tu l\'avais laissée'));
  }

  /// Pré-remplit chaque série avec la proposition (ou la dernière performance) : il suffit de cocher.
  void _prefill(int i) {
    final last = history[i].lastOrNull?.sets;
    for (var j = 0; j < sets[i].length; j++) {
      final sug = suggestions[i];
      final prev = last == null || last.isEmpty ? null : last[j.clamp(0, last.length - 1)];
      final w = sug?.weight ?? prev?.weight ?? 0;
      final r = sug?.reps ?? prev?.reps;
      if (w > 0) sets[i][j].weight.text = formatKg(w);
      if (r != null && r > 0) sets[i][j].reps.text = '$r';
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
      setState(() {
        items[i] = swapExercise(pe, choice.exerciseId);
        sets[i] = _entries(items[i]);
        history[i] = exerciseHistory(client.sessions, items[i].exerciseId);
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
    setState(() {
      entry.done = v;
      entry.record = v ? _recordsBefore(i, j).beatenBy(entry.log) : null;
      // Les séries suivantes se comparent au nouveau record.
      for (var k = j + 1; k < sets[i].length; k++) {
        if (sets[i][k].done) sets[i][k].record = _recordsBefore(i, k).beatenBy(sets[i][k].log);
      }
    });
    if (v && entry.record != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('🏆 Nouveau record sur ${items[i].exercise.name} : ${entry.record}'))));
    }
    if (v) startRest(items[i].restSec);
    _saveDraft();
  }

  void startRest(int seconds) {
    timer?.cancel();
    if (seconds <= 0) return;
    setState(() => restLeft = seconds);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => restLeft--);
      if (restLeft <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> finish() async {
    final data = {
      'workout': widget.workout.name,
      'durationMin': DateTime.now().difference(started).inMinutes,
      'sets': [
        for (var i = 0; i < sets.length; i++)
          for (final s in sets[i])
            if (s.done)
              {
                'exerciseId': s.exerciseId,
                'weight': s.log.weight,
                'reps': s.log.reps,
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
    var online = true;
    var ok = false;
    await guard(context, () async {
      online = await widget.client.saveSession(widget.date, data);
      ok = true;
    });
    if (!ok) return; // Erreur du serveur : la séance reste ouverte et gardée sur le téléphone.
    await _clearDraft();
    if (!mounted) return;
    toast(
        context,
        !online
            ? tr('Pas de réseau : séance gardée sur le téléphone, envoyée dès le retour du réseau.')
            : records > 0
                ? tr('Séance enregistrée 💪 $records record${records > 1 ? 's' : ''} battu${records > 1 ? 's' : ''} !')
                : tr('Séance enregistrée 💪'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.workout;
    return Scaffold(
      appBar: AppBar(title: Text(tr(w.name))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (var i = 0; i < items.length; i++)
          Card(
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
                for (var j = 0; j < sets[i].length; j++)
                  Row(children: [
                    SizedBox(width: 56, child: Text(tr('Série ${j + 1}'))),
                    Expanded(
                      child: TextField(
                        key: ValueKey('kg_${i}_$j'),
                        controller: sets[i][j].weight,
                        onChanged: (_) => _saveDraft(),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'kg'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: ValueKey('reps_${i}_$j'),
                        controller: sets[i][j].reps,
                        onChanged: (_) => _saveDraft(),
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'reps'),
                      ),
                    ),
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
          ),
        const SizedBox(height: 80),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            // Le minuteur se réduit sur petit écran pour laisser la place au bouton « Terminer ».
            Expanded(
              child: restLeft <= 0
                  ? const SizedBox.shrink()
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.timer),
                        const SizedBox(width: 6),
                        Text(tr('Repos : ${restLeft ~/ 60}:${(restLeft % 60).toString().padLeft(2, '0')}'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        TextButton(onPressed: () => startRest(0 + restLeft + 15), child: Text(tr('+15 s'))),
                        TextButton(onPressed: () { timer?.cancel(); setState(() => restLeft = 0); }, child: Text(tr('Passer'))),
                      ]),
                    ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: finish, child: Text(tr('Terminer'))),
          ]),
        ),
      ),
    );
  }
}
