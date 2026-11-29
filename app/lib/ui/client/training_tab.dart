// Onglet « Séance » : séance du jour, suivi en direct avec minuteur de repos, records.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/training.dart';
import '../../services/session.dart';
import '../common.dart';
import '../exercise_video.dart';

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
      if (prs.isNotEmpty) ...[
        const SectionTitle('Mes records (1RM estimé)'),
        Card(
          child: Column(children: [
            for (final e in prs.entries)
              ListTile(dense: true, leading: const Icon(Icons.emoji_events, color: Colors.amber), title: Text(exerciseById[e.key]?.name ?? e.key), trailing: Text('${e.value.round()} kg')),
          ]),
        ),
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
}

class _LiveSessionState extends State<LiveSession> {
  final started = DateTime.now();
  late final List<List<_SetEntry>> sets = [
    for (final e in widget.workout.exercises) [for (var i = 0; i < e.sets; i++) _SetEntry(e.exerciseId)],
  ];
  Timer? timer;
  int restLeft = 0;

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
                'weight': double.tryParse(s.weight.text.replaceAll(',', '.')) ?? 0,
                'reps': int.tryParse(s.reps.text) ?? 0,
              },
      ],
    };
    await guard(context, () => widget.client.saveSession(widget.date, data), success: 'Séance enregistrée 💪');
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
                for (var j = 0; j < sets[i].length; j++)
                  Row(children: [
                    SizedBox(width: 56, child: Text('Série ${j + 1}')),
                    Expanded(child: TextField(controller: sets[i][j].weight, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'kg'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: sets[i][j].reps, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'reps'))),
                    Checkbox(
                      value: sets[i][j].done,
                      onChanged: (v) {
                        setState(() => sets[i][j].done = v ?? false);
                        if (v == true) startRest(w.exercises[i].restSec);
                      },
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
            if (restLeft > 0) ...[
              const Icon(Icons.timer),
              const SizedBox(width: 6),
              Text('Repos : ${restLeft ~/ 60}:${(restLeft % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              TextButton(onPressed: () => startRest(0 + restLeft + 15), child: const Text('+15 s')),
              TextButton(onPressed: () { timer?.cancel(); setState(() => restLeft = 0); }, child: const Text('Passer')),
            ],
            const Spacer(),
            FilledButton(onPressed: finish, child: const Text('Terminer')),
          ]),
        ),
      ),
    );
  }
}
