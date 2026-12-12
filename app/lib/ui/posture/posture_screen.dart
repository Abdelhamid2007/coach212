// Rubrique « Posture » de l'onglet Séance : programmes guidés (dos voûté, épaules en avant, tête en avant,
// bassin basculé, pause bureau), suivis dans le mode séance habituel (minuteurs, un exercice à la fois).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/posture.dart';
import '../../services/session.dart';
import '../client/training_tab.dart' show LiveSession;
import '../common.dart';
import '../exercise_animation.dart';
import '../exercise_video.dart';

/// Ouvre la rubrique depuis l'onglet Séance.
Future<void> openPosture(BuildContext context, ClientData client, DateTime date) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostureScreen(client: client, date: date)));

IconData postureIcon(String id) => switch (id) {
      'dos_voute' => Icons.airline_seat_recline_normal,
      'epaules_avant' => Icons.accessibility_new,
      'tete_avant' => Icons.face_retouching_natural,
      'bassin' => Icons.airline_seat_legroom_normal,
      _ => Icons.chair_alt,
    };

/// Entrée de la rubrique dans l'onglet Séance.
class PostureCard extends StatelessWidget {
  const PostureCard({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final week = postureWeek(client.dayLogs, date);
    return Card(
      child: ListTile(
        key: const ValueKey('posture_open'),
        leading: const Icon(Icons.accessibility_new),
        title: Text(tr('Posture')),
        subtitle: Text(week.sessions > 0
            ? tr('Cette semaine : ${week.sessions} séance${week.sessions > 1 ? 's' : ''} · ${week.minutes} min')
            : tr('Dos voûté, épaules ou tête en avant, bassin : séances guidées de 5 à 10 min')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPosture(context, client, date),
      ),
    );
  }
}

class PostureScreen extends StatelessWidget {
  const PostureScreen({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Posture'))),
      body: ListenableBuilder(
        listenable: client,
        builder: (context, _) {
          final week = postureWeek(client.dayLogs, date);
          final suggested = suggestedPosture(client.profile);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('7 derniers jours'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${week.sessions}', style: const TextStyle(fontFamily: 'Anton', fontSize: 34, color: lime)),
                    TextSpan(
                        text: ' ${week.sessions > 1 ? tr('séances de posture') : tr('séance de posture')} · ${week.minutes} min',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                  ]),
                  key: const ValueKey('posture_week'),
                ),
                const SizedBox(height: 4),
                Text(tr('Vise 3 à 5 séances par semaine : les effets se voient en 4 à 6 semaines.'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ]),
            ),
            const SizedBox(height: 14),
            for (final p in posturePrograms) _ProgramCard(client: client, date: date, program: p, suggested: p.id == suggested),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    tr('Bouge lentement et sans douleur. Douleur vive, fourmillements ou engourdissement : arrête et parles-en à ton médecin ou à un kinésithérapeute.'),
                    style: t.bodySmall),
              ),
            ]),
          ]);
        },
      ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({required this.client, required this.date, required this.program, required this.suggested});
  final ClientData client;
  final DateTime date;
  final PostureProgram program;
  final bool suggested;

  @override
  Widget build(BuildContext context) {
    final last = lastPostureDate(client.dayLogs, program.id);
    return Card(
      child: ListTile(
        key: ValueKey('posture_${program.id}'),
        leading: CircleAvatar(child: Icon(postureIcon(program.id))),
        title: Text(program.title),
        subtitle: Text([
          program.problem,
          [
            tr('${program.exercises.length} exercices · ~${program.minutes} min'),
            if (suggested) tr('conseillé pour toi'),
            if (last != null) tr('fait le ${frDate(DateTime.parse(last), weekday: false)}'),
          ].join(' · '),
        ].join('\n')),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostureProgramScreen(client: client, date: date, program: program))),
      ),
    );
  }
}

/// Détail d'un programme : à quoi il sert, les exercices, et le bouton pour démarrer.
class PostureProgramScreen extends StatelessWidget {
  const PostureProgramScreen({super.key, required this.client, required this.date, required this.program});
  final ClientData client;
  final DateTime date;
  final PostureProgram program;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final workout = program.workout;
    return Scaffold(
      appBar: AppBar(title: Text(program.title)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        Text(program.problem, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(program.goal),
        const SizedBox(height: 4),
        Text(tr('${workout.exercises.length} exercices · ~${program.minutes} min · sans matériel'), style: t.bodySmall),
        const SizedBox(height: 12),
        for (final e in workout.exercises)
          Card(
            child: ListTile(
              leading: ExerciseThumb(exerciseId: e.exerciseId),
              title: Text(e.exercise.name),
              subtitle: Text([
                [tr('${e.sets} × ${e.reps}'), if (e.restSec > 0) tr('repos ${e.restSec} s'), if (e.note.isNotEmpty) tr(e.note)].join(' · '),
                if (e.exercise.howTo.isNotEmpty) e.exercise.howTo,
              ].join('\n')),
              trailing: ExerciseVideoButton(exercise: e),
              onTap: () => openExerciseVideo(context, e),
            ),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const ValueKey('posture_start'),
            icon: const Icon(Icons.play_arrow),
            label: Text(tr('Démarrer la séance')),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => LiveSession(client: client, date: date, workout: program.workout, postureProgram: program.id))),
          ),
        ),
      ),
    );
  }
}
