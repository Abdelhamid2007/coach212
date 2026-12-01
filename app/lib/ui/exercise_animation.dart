// Animation d'un exercice : les images du mouvement jouées en boucle, avec un fondu.
// Images libres de droits (free-exercise-db, domaine public), dans assets/exercises.
import 'dart:async';

import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../core/exercise_anim.dart';
import '../core/training.dart';
import 'common.dart';

class ExerciseAnimation extends StatefulWidget {
  const ExerciseAnimation({super.key, required this.exerciseId, this.radius = 16, this.period = const Duration(milliseconds: 1100)});
  final String exerciseId;
  final double radius;
  /// Durée de chaque position (début, fin du mouvement).
  final Duration period;

  /// Désactivé dans les tests (pas de minuterie qui tourne sans fin).
  static bool play = true;

  @override
  State<ExerciseAnimation> createState() => _ExerciseAnimationState();
}

class _ExerciseAnimationState extends State<ExerciseAnimation> {
  Timer? _timer;
  int _frame = 0;
  bool _cached = false;

  List<String> get _frames => animationFrames(widget.exerciseId);

  @override
  void initState() {
    super.initState();
    final inTest = WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (ExerciseAnimation.play && !inTest && _frames.length > 1) {
      _timer = Timer.periodic(widget.period, (_) {
        if (mounted) setState(() => _frame = (_frame + 1) % _frames.length);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Les images sont chargées d'avance : pas de clignotement à chaque tour.
    if (!_cached) {
      _cached = true;
      for (final f in _frames) {
        precacheImage(AssetImage(f), context).catchError((_) {});
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frames = _frames;
    if (frames.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: Colors.white,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
          child: Image.asset(
            frames[_frame],
            key: ValueKey(_frame),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Center(child: Icon(Icons.fitness_center)),
          ),
        ),
      ),
    );
  }
}

/// Petite animation pour les listes d'exercices.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exerciseId, this.width = 64});
  final String exerciseId;
  final double width;
  @override
  Widget build(BuildContext context) => hasAnimation(exerciseId)
      ? SizedBox(width: width, height: width * 0.68, child: ExerciseAnimation(exerciseId: exerciseId, radius: 10))
      : SizedBox(width: width, height: width * 0.68, child: DecoratedBox(
          decoration: BoxDecoration(color: tinted(context, lime).$1, borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.fitness_center, color: tinted(context, lime).$2, size: 22),
        ));
}

/// Fiche de l'exercice avec son animation en grand.
Future<void> openExerciseAnimation(BuildContext context, ProgramExercise e, {VoidCallback? onYoutube}) => showModalBottomSheet<void>(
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
              AspectRatio(aspectRatio: 3 / 2, child: ExerciseAnimation(key: const Key('exercise-animation'), exerciseId: x.id, radius: 20)),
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
