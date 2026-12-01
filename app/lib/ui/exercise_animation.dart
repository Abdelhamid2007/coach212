// Animation 3D d'un exercice : vidéo Brick en boucle, sans son (avec l'accord de Brick).
// L'image fixe du mouvement s'affiche le temps que la vidéo se charge.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../core/exercise_anim.dart';
import '../core/training.dart';
import 'common.dart';

class ExerciseAnimation extends StatefulWidget {
  const ExerciseAnimation({super.key, required this.exerciseId, this.radius = 16});
  final String exerciseId;
  final double radius;

  /// Désactivé dans les tests (pas de lecteur vidéo).
  static bool play = true;

  @override
  State<ExerciseAnimation> createState() => _ExerciseAnimationState();
}

class _ExerciseAnimationState extends State<ExerciseAnimation> {
  VideoPlayerController? _video;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final inTest = WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (ExerciseAnimation.play && !inTest && hasAnimation(widget.exerciseId)) _start();
  }

  Future<void> _start() async {
    final v = _video = VideoPlayerController.asset(
      animationVideo(widget.exerciseId),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await v.initialize();
      await v.setLooping(true);
      await v.setVolume(0);
      await v.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Pas de lecteur vidéo : l'image fixe reste affichée.
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!hasAnimation(widget.exerciseId)) return const SizedBox.shrink();
    final v = _video;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: inkDeep,
        child: Stack(fit: StackFit.expand, children: [
          Image.asset(animationPoster(widget.exerciseId), fit: BoxFit.cover, gaplessPlayback: true,
              errorBuilder: (_, _, _) => const Center(child: Icon(Icons.fitness_center, color: lime))),
          if (v != null)
            AnimatedOpacity(
              opacity: _ready ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: v.value.size.width == 0 ? 720 : v.value.size.width,
                  height: v.value.size.height == 0 ? 720 : v.value.size.height,
                  child: VideoPlayer(v),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Miniature (image fixe du mouvement) pour les listes d'exercices.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exerciseId, this.width = 52});
  final String exerciseId;
  final double width;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width,
        child: hasAnimation(exerciseId)
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(animationPoster(exerciseId), fit: BoxFit.cover, cacheWidth: (width * 3).round(),
                    errorBuilder: (_, _, _) => const Icon(Icons.fitness_center)),
              )
            : DecoratedBox(
                decoration: BoxDecoration(color: tinted(context, lime).$1, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.fitness_center, color: tinted(context, lime).$2, size: 22),
              ),
      );
}

/// Fiche de l'exercice avec son animation en grand.
Future<void> openExerciseAnimation(BuildContext context, ProgramExercise e, {VoidCallback? onYoutube, VoidCallback? onSwap}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        final x = e.exercise;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(tr('${e.sets} × ${e.reps}${e.restSec > 0 ? ' · repos ${e.restSec} s' : ''}'), style: t.bodyMedium),
              const SizedBox(height: 14),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AspectRatio(aspectRatio: 1, child: ExerciseAnimation(key: const Key('exercise-animation'), exerciseId: x.id, radius: 20)),
                ),
              ),
              const SizedBox(height: 6),
              Center(child: Text(animationCredit, style: t.labelSmall?.copyWith(color: t.bodySmall?.color?.withValues(alpha: 0.7)))),
              if (x.howTo.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.tips_and_updates_outlined, size: 20, color: lime),
                  const SizedBox(width: 10),
                  Expanded(child: Text(x.howTo)),
                ]),
              ],
              if (e.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(trLines(e.note), style: t.bodySmall),
              ],
              if (onSwap != null) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('animation-swap'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onSwap();
                    },
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(tr('Appareil absent ? Choisir un autre exercice')),
                  ),
                ),
              ],
              if (onYoutube != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    onYoutube();
                  },
                  icon: const Icon(Icons.smart_display_outlined),
                  label: Text(tr('Voir aussi une vidéo')),
                ),
              ],
            ]),
          ),
        );
      },
    );
