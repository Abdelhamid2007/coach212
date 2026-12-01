// Vidéo d'un exercice : lecteur YouTube intégré (vidéo du coach, sinon Short anatomique, sinon vidéo par défaut).
// Les Shorts sont affichés en vertical (9:16).
// À défaut, recherche YouTube ouverte à l'extérieur (une recherche ne peut pas être intégrée).
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../core/exercise_anim.dart';
import '../core/training.dart';
import 'exercise_animation.dart';

/// Animation de l'exercice dans l'app ; vidéo YouTube si le coach en a choisi une ou s'il n'y a pas d'animation.
Future<void> openExerciseVideo(BuildContext context, ProgramExercise e, {VoidCallback? onSwap}) async {
  if (e.videoUrl.isEmpty && hasAnimation(e.exerciseId)) {
    return openExerciseAnimation(context, e, onYoutube: () => _openYoutube(context, e), onSwap: onSwap);
  }
  return _openYoutube(context, e);
}

Future<void> _openYoutube(BuildContext context, ProgramExercise e) async {
  if (!context.mounted) return;
  final id = e.youtubeId;
  if (id != null) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExerciseVideoScreen(exercise: e, videoId: id),
      ),
    );
    return;
  }
  final ok = await launchUrl(e.videoUri, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Impossible d\'ouvrir la vidéo'))));
  }
}

class ExerciseVideoButton extends StatelessWidget {
  const ExerciseVideoButton({super.key, required this.exercise, this.onSwap});
  final ProgramExercise exercise;
  /// Remplacer l'exercice (bouton dans la fiche d'animation).
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final anim = exercise.videoUrl.isEmpty && hasAnimation(exercise.exerciseId);
    return IconButton(
    icon: anim ? Icon(Icons.play_circle_outline, color: Theme.of(context).colorScheme.primary) : const Icon(Icons.smart_display_outlined, color: Colors.red),
    tooltip: anim ? tr('Voir l\'animation') : exercise.youtubeId != null ? tr('Voir la vidéo') : tr('Chercher des vidéos sur YouTube'),
    onPressed: () => openExerciseVideo(context, exercise, onSwap: onSwap),
  );
  }
}

/// Fenêtre du coach pour choisir la vidéo d'un exercice. Renvoie le lien (vide = recherche auto), ou null si annulé.
Future<String?> pickExerciseVideo(BuildContext context, ProgramExercise e) {
  final ctrl = TextEditingController(text: e.videoUrl);
  String? error;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(tr('Vidéo : ${e.exercise.name}')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Colle le lien d\'une vidéo YouTube. Laisse vide pour garder la vidéo de démonstration par défaut.')),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: tr('Lien YouTube'), hintText: 'https://youtu.be/…', errorText: error),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              icon: const Icon(Icons.search),
              label: Text(tr('Chercher sur YouTube')),
              onPressed: () => launchUrl(youtubeSearchUri(e.exercise), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
          FilledButton(
            onPressed: () {
              final raw = ctrl.text.trim();
              if (raw.isNotEmpty && parseVideoUrl(raw) == null) {
                setLocal(() => error = tr('Lien invalide'));
                return;
              }
              Navigator.pop(ctx, raw.isEmpty ? '' : parseVideoUrl(raw).toString());
            },
            child: Text(tr('Valider')),
          ),
        ],
      ),
    ),
  );
}

/// Écran avec le lecteur YouTube intégré, sans quitter l'application.
class ExerciseVideoScreen extends StatefulWidget {
  const ExerciseVideoScreen({super.key, required this.exercise, required this.videoId});
  final ProgramExercise exercise;
  final String videoId;

  @override
  State<ExerciseVideoScreen> createState() => _ExerciseVideoScreenState();
}

class _ExerciseVideoScreenState extends State<ExerciseVideoScreen> {
  late final YoutubePlayerController controller = YoutubePlayerController.fromVideoId(
    videoId: widget.videoId,
    autoPlay: true,
    params: const YoutubePlayerParams(showFullscreenButton: true, strictRelatedVideos: true, captionLanguage: 'fr', interfaceLanguage: 'fr'),
  );

  @override
  void dispose() {
    controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(e.exercise.name)),
      body: ListView(
        children: [
          if (e.isShortVideo)
            // Short vertical (9:16) : centré, sans dépasser 70 % de la hauteur de l'écran.
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).height * 0.7 * 9 / 16),
                child: YoutubePlayer(controller: controller, aspectRatio: 9 / 16),
              ),
            )
          else
            YoutubePlayer(controller: controller),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Objectif : ${e.sets} × ${e.reps}${e.restSec > 0 ? ' · repos ${e.restSec} s' : ''}'), style: t.titleMedium),
                if (e.exercise.howTo.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(e.exercise.howTo)),
                if (e.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(trLines(e.note))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
