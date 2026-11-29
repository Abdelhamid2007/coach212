// Bouton « Voir la vidéo » d'un exercice : ouvre YouTube (appli ou navigateur).
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/training.dart';

Future<void> openExerciseVideo(BuildContext context, ProgramExercise e) async {
  final ok = await launchUrl(e.videoUri, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir la vidéo')));
  }
}

class ExerciseVideoButton extends StatelessWidget {
  const ExerciseVideoButton({super.key, required this.exercise});
  final ProgramExercise exercise;

  @override
  Widget build(BuildContext context) => IconButton(
        icon: const Icon(Icons.smart_display_outlined, color: Colors.red),
        tooltip: exercise.videoUrl.isEmpty ? 'Voir des vidéos de l\'exercice' : 'Voir la vidéo du coach',
        onPressed: () => openExerciseVideo(context, exercise),
      );
}

/// Fenêtre du coach pour choisir la vidéo d'un exercice. Renvoie le lien (vide = recherche auto), ou null si annulé.
Future<String?> pickExerciseVideo(BuildContext context, ProgramExercise e) {
  final ctrl = TextEditingController(text: e.videoUrl);
  String? error;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text('Vidéo : ${e.exercise.name}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Colle le lien d\'une vidéo YouTube. Laisse vide pour que le client voie une recherche YouTube de l\'exercice.'),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: 'Lien YouTube', hintText: 'https://youtu.be/…', errorText: error),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            icon: const Icon(Icons.search),
            label: const Text('Chercher sur YouTube'),
            onPressed: () => launchUrl(youtubeSearchUri(e.exercise), mode: LaunchMode.externalApplication),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              final raw = ctrl.text.trim();
              if (raw.isNotEmpty && parseVideoUrl(raw) == null) {
                setLocal(() => error = 'Lien invalide');
                return;
              }
              Navigator.pop(ctx, raw.isEmpty ? '' : parseVideoUrl(raw).toString());
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    ),
  );
}
