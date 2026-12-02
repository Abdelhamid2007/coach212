// Méditation guidée courte : texte de chaque étape, bol chantant au début et à la fin,
// petit signal à chaque nouvelle étape. Sans [meditation] : minuteur libre en silence.
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mind.dart';
import '../../services/sounds.dart';
import 'mind_widgets.dart';

enum _Stage { setup, running, done }

class MeditationScreen extends StatefulWidget {
  const MeditationScreen({super.key, this.meditation});
  final Meditation? meditation;
  @override
  State<MeditationScreen> createState() => _MeditationScreenState();
}

class _MeditationScreenState extends State<MeditationScreen> with SingleTickerProviderStateMixin {
  int freeMinutes = 5;
  _Stage stage = _Stage.setup;
  late final Ticker _ticker = createTicker(_onTick);
  Duration _base = Duration.zero;
  Duration _sinceResume = Duration.zero;
  bool paused = false;
  int _lastStep = -1;
  int _practiced = 0;

  bool get free => widget.meditation == null;

  Meditation get m =>
      widget.meditation ??
      Meditation(
        id: 'libre',
        nameFr: 'Minuteur libre',
        benefitFr: 'Médite en silence, une cloche marque la fin',
        color: 0xFFF1F1EC,
        steps: [GuideStep(freeMinutes * 60, 'Assieds-toi, ferme les yeux et laisse ta respiration se faire toute seule.')],
      );

  double get elapsed => (_base + _sinceResume).inMilliseconds / 1000;

  @override
  void initState() {
    super.initState();
    MindPrefs.load().then((_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _ticker.dispose();
    keepScreenOn(false);
    super.dispose();
  }

  void _start() {
    _base = Duration.zero;
    _sinceResume = Duration.zero;
    _lastStep = 0;
    paused = false;
    keepScreenOn(true);
    cue(Sfx.bell, strong: true);
    setState(() => stage = _Stage.running);
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  void _onTick(Duration d) {
    _sinceResume = d;
    final step = m.stepAt(elapsed.floor());
    if (step == null) {
      _finish(completed: true);
      return;
    }
    if (step != _lastStep) {
      _lastStep = step;
      cue(Sfx.breathHold);
    }
    setState(() {});
  }

  void _togglePause() {
    setState(() {
      if (paused) {
        paused = false;
        _ticker.start();
      } else {
        paused = true;
        _base += _sinceResume;
        _sinceResume = Duration.zero;
        _ticker.stop();
      }
    });
  }

  void _finish({required bool completed}) {
    if (_ticker.isActive) _ticker.stop();
    keepScreenOn(false);
    _practiced = completed ? m.totalSeconds : elapsed.round();
    if (stage == _Stage.running) {
      MindLog.instance.addPractice(_practiced);
      cue(Sfx.bell, strong: true);
    }
    setState(() => stage = _Stage.done);
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(m.color);
    return PopScope(
      canPop: stage != _Stage.running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish(completed: false);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(m.name), actions: const [GuideToggles()]),
        body: SafeArea(
          child: switch (stage) {
            _Stage.setup => _setup(context, color),
            _Stage.running => _running(context, color),
            _Stage.done => MindDone(
                title: tr('Méditation terminée'),
                lines: ['${m.name} · ${mmss(_practiced)}', tr('Aujourd\'hui : ${MindLog.instance.minutesOn(DateTime.now())} min de calme')],
                onAgain: _start,
              ),
          },
        ),
      ),
    );
  }

  Widget _setup(BuildContext context, Color color) => ListView(padding: const EdgeInsets.all(20), children: [
        Center(
          child: SizedBox(
            height: 180,
            child: BreathCircle(scale: 0.5, color: color, progress: 0, child: const Icon(Icons.self_improvement, size: 56, color: Color(0xFF0A0A0A))),
          ),
        ),
        const SizedBox(height: 16),
        Text(m.benefit, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 12),
        if (free) ...[
          Text(tr('Durée'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          MinutesPicker(value: freeMinutes, options: const [3, 5, 10, 15, 20], onChanged: (v) => setState(() => freeMinutes = v)),
        ] else
          Text(
            tr('${m.minutes} min · ${m.steps.length} étapes guidées. Lis chaque consigne, puis ferme les yeux : un signal t\'indique l\'étape suivante.'),
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('meditation-start'),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: _start,
          icon: const Icon(Icons.play_arrow),
          label: Text(tr('Commencer')),
        ),
      ]);

  Widget _running(BuildContext context, Color color) {
    final i = m.stepAt(elapsed.floor()) ?? m.steps.length - 1;
    final step = m.steps[i];
    final total = m.totalSeconds;
    // Respiration lente du cercle (environ 6 par minute).
    final pulse = (math.sin(elapsed * 2 * math.pi / 10) + 1) / 2;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(children: [
      const SizedBox(height: 8),
      if (!free) Text(tr('Étape ${i + 1} / ${m.steps.length}'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(mmss(total - elapsed), style: const TextStyle(fontFamily: 'Anton', fontSize: 30)),
      Expanded(
        flex: 5,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: BreathCircle(scale: 0.3 + 0.4 * pulse, color: color, progress: elapsed / total, child: const Icon(Icons.self_improvement, size: 48, color: Color(0xFF0A0A0A))),
          ),
        ),
      ),
      Expanded(
        flex: 3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600),
              child: Text(step.text, key: ValueKey(i), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          OutlinedButton.icon(key: const Key('meditation-stop'), onPressed: () => _finish(completed: false), icon: const Icon(Icons.stop), label: Text(tr('Arrêter'))),
          const SizedBox(width: 12),
          FilledButton.icon(onPressed: _togglePause, icon: Icon(paused ? Icons.play_arrow : Icons.pause), label: Text(paused ? tr('Reprendre') : tr('Pause'))),
        ]),
      ),
    ]);
  }
}
