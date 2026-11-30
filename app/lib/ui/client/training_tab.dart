// Onglet « Séance » : séance du jour, suivi en direct (charges, dernière perf, records, progression) avec minuteur de repos.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/strength.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../common.dart';
import '../exercise_video.dart';
import '../strength_widgets.dart';

class TrainingTab extends StatelessWidget {
  const TrainingTab({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final p = client.profile!;
    final ctx = client.dayContext(date);
    final workout = client.workoutFor(date);
    final program = client.program ?? generateProgram(p);
    final prs = client.personalRecords();
    final done = client.dayLog(isoDate(date))['workoutDone'] == true;
    final t = Theme.of(context).textTheme;

    return ListView(padding: const EdgeInsets.all(16), children: [
      if (workout == null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.self_improvement),
            title: const Text('Pas de séance prévue aujourd\'hui'),
            subtitle: Text('Récupération active : vise tes ${client.targets(date).steps} pas.'),
          ),
        )
      else ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(workout.name, style: t.titleLarge),
              Text('${ctx.place.label} · conseillé à ${suggestedTrainingTime(p, ctx, date: date)}'),
              const SizedBox(height: 12),
              for (final e in workout.exercises)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.exercise.name),
                  trailing: ExerciseVideoButton(exercise: e),
                  onTap: () => openExerciseVideo(context, e),
                  subtitle: Text([
                    '${e.sets} × ${e.reps}',
                    if (e.restSec > 0) 'repos ${e.restSec} s',
                    if (prs[e.exerciseId] != null) 'record ~${prs[e.exerciseId]!.round()} kg (1RM)',
                    if (e.note.isNotEmpty) e.note,
                  ].join(' · ')),
                ),
              const SizedBox(height: 8),
              done
                  ? const Chip(avatar: Icon(Icons.check_circle, color: Colors.green), label: Text('Séance faite'))
                  : FilledButton.icon(
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Démarrer la séance'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveSession(client: client, date: date, workout: workout))),
                    ),
            ]),
          ),
        ),
      ],
      SectionTitle(program.name),
      if (client.program == null)
        const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Programme proposé automatiquement en attendant celui de ton coach.')),
      if (program.notes.isNotEmpty) Text(program.notes, style: t.bodySmall),
      for (final w in program.workouts)
        Card(
          child: ExpansionTile(
            title: Text(w.name),
            subtitle: Text('${w.exercises.length} exercices'),
            children: [
              for (final e in w.exercises)
                ListTile(
                  dense: true,
                  title: Text(e.exercise.name),
                  subtitle: Text('${e.sets} × ${e.reps}'),
                  trailing: ExerciseVideoButton(exercise: e),
                  onTap: () => openExerciseVideo(context, e),
                ),
            ],
          ),
        ),
      if (trackedExercises(client.sessions).isNotEmpty) ...[
        const SectionTitle('Mes charges et records'),
        StrengthOverview(sessions: client.sessions),
      ],
      const SizedBox(height: 24),
    ]);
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

class _LiveSessionState extends State<LiveSession> {
  final started = DateTime.now();
  late final List<List<_SetEntry>> sets = [
    for (final e in widget.workout.exercises) [for (var i = 0; i < e.sets; i++) _SetEntry(e.exerciseId)],
  ];
  /// Historique de chaque exercice avant cette séance.
  late final List<List<ExercisePerf>> history = [
    for (final e in widget.workout.exercises) exerciseHistory(widget.client.sessions, e.exerciseId),
  ];
  late final List<Suggestion?> suggestions = [
    for (var i = 0; i < widget.workout.exercises.length; i++) suggestNext(widget.workout.exercises[i], history[i].lastOrNull),
  ];
  Timer? timer;
  int restLeft = 0;

  @override
  void initState() {
    super.initState();
    // Pré-remplit chaque série avec la proposition (ou la dernière performance) : il suffit de cocher.
    for (var i = 0; i < sets.length; i++) {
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('🏆 Nouveau record sur ${widget.workout.exercises[i].exercise.name} : ${entry.record}')));
    }
    if (v) startRest(widget.workout.exercises[i].restSec);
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
        for (final list in sets)
          for (final s in list)
            if (s.done)
              {
                'exerciseId': s.exerciseId,
                'weight': s.log.weight,
                'reps': s.log.reps,
                if (s.record != null) 'pr': true,
              },
      ],
    };
    final records = sets.expand((l) => l).where((s) => s.done && s.record != null).map((s) => s.exerciseId).toSet().length;
    if (records > 0) data['records'] = records;
    await guard(context, () => widget.client.saveSession(widget.date, data),
        success: records > 0 ? 'Séance enregistrée 💪 $records record${records > 1 ? 's' : ''} battu${records > 1 ? 's' : ''} !' : 'Séance enregistrée 💪');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.workout;
    return Scaffold(
      appBar: AppBar(title: Text(w.name)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (var i = 0; i < w.exercises.length; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(w.exercises[i].exercise.name, style: Theme.of(context).textTheme.titleMedium)),
                  ExerciseVideoButton(exercise: w.exercises[i]),
                ]),
                Text('Objectif : ${w.exercises[i].sets} × ${w.exercises[i].reps}${w.exercises[i].exercise.howTo.isNotEmpty ? ' · ${w.exercises[i].exercise.howTo}' : ''}'),
                if (history[i].isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Dernière fois (${frDate(history[i].last.date, weekday: false)}) : ${history[i].last.summary}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                if (suggestions[i] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(children: [
                      const Icon(Icons.trending_up, size: 16, color: Colors.green),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('Proposé : ${suggestions[i]!.label}. ${suggestions[i]!.reason}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.green.shade700)),
                      ),
                    ]),
                  ),
                for (var j = 0; j < sets[i].length; j++)
                  Row(children: [
                    SizedBox(width: 56, child: Text('Série ${j + 1}')),
                    Expanded(
                      child: TextField(
                        key: ValueKey('kg_${i}_$j'),
                        controller: sets[i][j].weight,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'kg'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: ValueKey('reps_${i}_$j'),
                        controller: sets[i][j].reps,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'reps'),
                      ),
                    ),
                    Checkbox(key: ValueKey('done_${i}_$j'), value: sets[i][j].done, onChanged: (v) => _toggle(i, j, v ?? false)),
                    SizedBox(
                      width: 24,
                      child: sets[i][j].record == null
                          ? null
                          : Tooltip(message: 'Record : ${sets[i][j].record}', child: const Icon(Icons.emoji_events, color: Colors.amber, size: 20)),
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
                        Text('Repos : ${restLeft ~/ 60}:${(restLeft % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                        TextButton(onPressed: () => startRest(0 + restLeft + 15), child: const Text('+15 s')),
                        TextButton(onPressed: () { timer?.cancel(); setState(() => restLeft = 0); }, child: const Text('Passer')),
                      ]),
                    ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: finish, child: const Text('Terminer')),
          ]),
        ),
      ),
    );
  }
}
