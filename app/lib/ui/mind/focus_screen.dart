// Exercices de concentration : compter ses respirations, fixer un point, test de réaction,
// mémoire des chiffres.
import 'dart:async';
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mind.dart';
import '../../services/sounds.dart';
import '../common.dart';
import 'mind_widgets.dart';

class FocusScreen extends StatelessWidget {
  const FocusScreen({super.key, required this.exercise});
  final FocusExercise exercise;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(exercise.name), actions: const [GuideToggles()]),
        body: SafeArea(
          child: switch (exercise) {
            FocusExercise.countBreaths => const _TimedFocus(counting: true),
            FocusExercise.fixPoint => const _TimedFocus(counting: false),
            FocusExercise.reaction => const _Reaction(),
            FocusExercise.digits => const _Digits(),
          },
        ),
      );
}

Widget _intro(BuildContext context, {required IconData icon, required Color color, required String text, required List<Widget> children}) =>
    ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 56, color: ink),
        ),
      ),
      const SizedBox(height: 18),
      Text(text, textAlign: TextAlign.center),
      const SizedBox(height: 20),
      ...children,
    ]);

// ---------------- Compter ses respirations / Fixer un point ----------------

class _TimedFocus extends StatefulWidget {
  const _TimedFocus({required this.counting});
  final bool counting;
  @override
  State<_TimedFocus> createState() => _TimedFocusState();
}

class _TimedFocusState extends State<_TimedFocus> with SingleTickerProviderStateMixin {
  int minutes = 3;
  bool running = false;
  bool done = false;
  int count = 0; // respiration en cours (1 à 10)
  int rounds = 0; // séries de 10 réussies
  int lost = 0; // fil perdu / distractions
  Timer? _timer;
  int left = 0;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat(reverse: true);

  FocusExercise get ex => widget.counting ? FocusExercise.countBreaths : FocusExercise.fixPoint;

  @override
  void initState() {
    super.initState();
    MindPrefs.load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    keepScreenOn(false);
    super.dispose();
  }

  void _start() {
    setState(() {
      running = true;
      done = false;
      count = 0;
      rounds = 0;
      lost = 0;
      left = minutes * 60;
    });
    keepScreenOn(true);
    cue(Sfx.bowl);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => left--);
      if (left <= 0) _stop(completed: true);
    });
  }

  void _stop({required bool completed}) {
    _timer?.cancel();
    keepScreenOn(false);
    final secs = minutes * 60 - left.clamp(0, minutes * 60);
    MindLog.instance.addPractice(secs);
    cue(Sfx.bowl, strong: true);
    setState(() {
      running = false;
      done = true;
    });
  }

  void _breath() {
    setState(() {
      count++;
      if (count >= 10) {
        count = 0;
        rounds++;
        cue(Sfx.check);
      } else {
        cue(Sfx.tap);
      }
    });
  }

  void _lostIt() {
    setState(() {
      lost++;
      count = 0;
    });
    cue(Sfx.breathHold);
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(ex.color);
    if (done) {
      return MindDone(
        title: tr('Exercice terminé'),
        lines: widget.counting
            ? [tr('Séries de 10 réussies : $rounds'), tr('Fil perdu : $lost fois')]
            : [tr('Distractions remarquées : $lost'), tr('Chaque retour au point entraîne ton attention.')],
        onAgain: _start,
      );
    }
    if (!running) {
      return _intro(
        context,
        icon: widget.counting ? Icons.air : Icons.center_focus_strong,
        color: color,
        text: widget.counting
            ? tr('Respire normalement. À chaque expiration, touche le cercle pour compter de 1 à 10, puis recommence. Si tu perds le compte ou que ton esprit part ailleurs, touche « J\'ai perdu le fil » et reprends à 1.')
            : tr('Pose le téléphone devant toi et garde le regard sur le point, sans bouger les yeux. Chaque fois que ton esprit s\'échappe, touche l\'écran puis reviens au point.'),
        children: [
          Text(tr('Durée'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          MinutesPicker(value: minutes, options: const [1, 2, 3, 5], onChanged: (v) => setState(() => minutes = v)),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('focus-start'),
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: Text(tr('Commencer')),
          ),
        ],
      );
    }
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(children: [
      const SizedBox(height: 8),
      Text(mmss(left), style: const TextStyle(fontFamily: 'Anton', fontSize: 30)),
      Text(
        widget.counting ? tr('Séries : $rounds · fil perdu : $lost') : tr('Distractions : $lost'),
        style: TextStyle(color: muted, fontWeight: FontWeight.w600),
      ),
      Expanded(
        child: widget.counting
            ? Center(
                child: GestureDetector(
                  key: const Key('focus-breath'),
                  onTap: _breath,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, child) => Container(
                      width: 220 + 16 * _pulse.value,
                      height: 220 + 16 * _pulse.value,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 24)]),
                      alignment: Alignment.center,
                      child: child,
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$count', key: const Key('focus-count'), style: const TextStyle(fontFamily: 'Anton', fontSize: 72, color: ink, height: 1)),
                      Text(tr('Touche à chaque expiration'), style: const TextStyle(color: ink, fontSize: 12)),
                    ]),
                  ),
                ),
              )
            : GestureDetector(
                key: const Key('focus-distraction'),
                behavior: HitTestBehavior.opaque,
                onTap: _lostIt,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, _) => Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dark ? lime : ink,
                        boxShadow: [BoxShadow(color: (dark ? lime : ink).withValues(alpha: 0.25 + 0.2 * _pulse.value), blurRadius: 12, spreadRadius: 6 * _pulse.value)],
                      ),
                    ),
                  ),
                ),
              ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
          OutlinedButton.icon(onPressed: () => _stop(completed: false), icon: const Icon(Icons.stop), label: Text(tr('Arrêter'))),
          if (widget.counting)
            FilledButton.tonalIcon(key: const Key('focus-lost'), onPressed: _lostIt, icon: const Icon(Icons.restart_alt), label: Text(tr('J\'ai perdu le fil'))),
          if (!widget.counting) Text(tr('Touche l\'écran à chaque distraction'), style: TextStyle(color: muted)),
        ]),
      ),
    ]);
  }
}

// ---------------- Test de réaction ----------------

enum _RStage { intro, waiting, go, result, done }

class _Reaction extends StatefulWidget {
  const _Reaction();
  @override
  State<_Reaction> createState() => _ReactionState();
}

class _ReactionState extends State<_Reaction> {
  static const trials = 5;
  final _rand = math.Random();
  _RStage stage = _RStage.intro;
  final results = <int?>[];
  final _watch = Stopwatch();
  Timer? _timer;
  bool record = false;

  @override
  void initState() {
    super.initState();
    MindPrefs.load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _arm() {
    setState(() => stage = _RStage.waiting);
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: 1500 + _rand.nextInt(3000)), () {
      _watch
        ..reset()
        ..start();
      setState(() => stage = _RStage.go);
    });
  }

  Future<void> _tap() async {
    switch (stage) {
      case _RStage.intro:
        results.clear();
        record = false;
        _arm();
      case _RStage.waiting:
        _timer?.cancel();
        results.add(null);
        cue(Sfx.error);
        setState(() => stage = _RStage.result);
      case _RStage.go:
        _watch.stop();
        results.add(_watch.elapsedMilliseconds);
        cue(Sfx.tap);
        setState(() => stage = _RStage.result);
      case _RStage.result:
        if (results.length >= trials) {
          final avg = reactionAverage(results);
          if (avg != null) record = await MindLog.instance.addReaction(avg);
          await MindLog.instance.addPractice(30);
          cue(Sfx.success);
          setState(() => stage = _RStage.done);
        } else {
          _arm();
        }
      case _RStage.done:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (stage == _RStage.done) {
      final avg = reactionAverage(results);
      return MindDone(
        title: avg == null ? tr('Trop tôt à chaque fois !') : tr('Moyenne : $avg ms'),
        lines: [
          if (avg != null) reactionVerdict(avg),
          tr('Essais réussis : ${results.whereType<int>().length} / $trials'),
          if (record) tr('Nouveau record !'),
          if (!record && MindLog.instance.bestReactionMs != null) tr('Record : ${MindLog.instance.bestReactionMs} ms'),
        ],
        onAgain: () => setState(() {
          results.clear();
          record = false;
          _arm();
        }),
      );
    }
    final (bg, title, sub) = switch (stage) {
      _RStage.intro => (const Color(0xFFFFF3B0), tr('Touche pour commencer'), tr('Attends que l\'écran devienne vert, puis touche le plus vite possible. $trials essais.')),
      _RStage.waiting => (const Color(0xFFFFC9C9), tr('Attends…'), tr('Ne touche pas encore')),
      _RStage.go => (const Color(0xFF7BE0A1), tr('Touche !'), ''),
      _ => (
          const Color(0xFFD6E8FF),
          results.last == null ? tr('Trop tôt !') : '${results.last} ms',
          tr('Essai ${results.length} / $trials · touche pour continuer'),
        ),
    };
    return GestureDetector(
      key: const Key('reaction-area'),
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _tap(),
      child: Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(stage == _RStage.go ? Icons.touch_app : Icons.bolt, size: 56, color: ink),
          const SizedBox(height: 12),
          Text(title, key: const Key('reaction-title'), textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Anton', fontSize: 34, color: ink)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: ink)),
          ],
          if (stage == _RStage.intro && MindLog.instance.bestReactionMs != null) ...[
            const SizedBox(height: 12),
            Text(tr('Record : ${MindLog.instance.bestReactionMs} ms'), style: const TextStyle(color: ink, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
    );
  }
}

// ---------------- Mémoire des chiffres ----------------

enum _DStage { intro, showing, input, done }

class _Digits extends StatefulWidget {
  const _Digits();
  @override
  State<_Digits> createState() => _DigitsState();
}

class _DigitsState extends State<_Digits> {
  final _rand = math.Random();
  _DStage stage = _DStage.intro;
  int length = 3;
  int errors = 0;
  int best = 0;
  List<int> seq = [];
  int shown = -1; // index du chiffre affiché
  String typed = '';
  bool? lastOk;
  Timer? _timer;
  bool record = false;

  @override
  void initState() {
    super.initState();
    MindPrefs.load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _begin() {
    length = 3;
    errors = 0;
    best = 0;
    record = false;
    lastOk = null;
    _round();
  }

  void _round() {
    seq = [for (var i = 0; i < length; i++) _rand.nextInt(10)];
    typed = '';
    shown = -1;
    setState(() => stage = _DStage.showing);
    var i = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (i >= seq.length) {
        t.cancel();
        setState(() {
          shown = -1;
          stage = _DStage.input;
        });
        return;
      }
      cue(Sfx.tap);
      setState(() => shown = i++);
    });
  }

  Future<void> _key(int d) async {
    if (stage != _DStage.input) return;
    setState(() => typed += '$d');
    if (typed.length < seq.length) return;
    final ok = typed == seq.join();
    lastOk = ok;
    if (ok) {
      best = math.max(best, length);
      length++;
      cue(Sfx.check);
      _round();
    } else {
      errors++;
      cue(Sfx.error);
      if (errors >= 2) {
        record = await MindLog.instance.addDigits(best);
        await MindLog.instance.addPractice(30 + best * 8);
        setState(() => stage = _DStage.done);
      } else {
        _round();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(FocusExercise.digits.color);
    switch (stage) {
      case _DStage.intro:
        return _intro(
          context,
          icon: Icons.pin_outlined,
          color: color,
          text: tr('Des chiffres s\'affichent un par un. Retiens-les puis tape-les dans l\'ordre. La suite s\'allonge à chaque réussite ; deux erreurs et c\'est fini.'),
          children: [
            if (MindLog.instance.bestDigits > 0)
              Text(tr('Record : ${MindLog.instance.bestDigits} chiffres'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('digits-start'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _begin,
              icon: const Icon(Icons.play_arrow),
              label: Text(tr('Commencer')),
            ),
          ],
        );
      case _DStage.done:
        return MindDone(
          title: tr('Tu as retenu $best chiffres'),
          lines: [
            if (record) tr('Nouveau record !') else if (MindLog.instance.bestDigits > 0) tr('Record : ${MindLog.instance.bestDigits} chiffres'),
            tr('La moyenne des adultes se situe autour de 7 chiffres.'),
          ],
          onAgain: _begin,
        );
      case _DStage.showing:
      case _DStage.input:
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        return Column(children: [
          const SizedBox(height: 12),
          Text(tr('${seq.length} chiffres · erreurs : $errors / 2'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
          if (lastOk != null && stage == _DStage.showing)
            Text(lastOk! ? tr('Bravo !') : tr('Raté, on réessaie'), style: TextStyle(fontWeight: FontWeight.w800, color: lastOk! ? mint : saffron)),
          Expanded(
            child: Center(
              child: stage == _DStage.showing
                  ? Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: Text(shown < 0 ? '' : '${seq[shown]}', key: const Key('digits-shown'), style: const TextStyle(fontFamily: 'Anton', fontSize: 80, color: ink)),
                    )
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(tr('Tape la suite'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(
                        typed.padRight(seq.length, '·').split('').join(' '),
                        key: const Key('digits-typed'),
                        style: const TextStyle(fontFamily: 'Anton', fontSize: 36, letterSpacing: 2),
                      ),
                    ]),
            ),
          ),
          if (stage == _DStage.input)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                  for (final d in [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])
                    SizedBox(
                      width: 72,
                      height: 56,
                      child: FilledButton.tonal(key: Key('digit-$d'), onPressed: () => _key(d), child: Text('$d', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
                    ),
                  SizedBox(
                    width: 72,
                    height: 56,
                    child: IconButton(
                      tooltip: tr('Effacer'),
                      onPressed: typed.isEmpty ? null : () => setState(() => typed = typed.substring(0, typed.length - 1)),
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ),
                ]),
              ),
            ),
        ]);
    }
  }
}
