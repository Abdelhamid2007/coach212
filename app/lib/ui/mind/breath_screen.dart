// Respiration guidée : cercle animé, compte à rebours par phase, son et vibration à chaque changement.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mind.dart';
import '../../services/sounds.dart';
import 'mind_widgets.dart';

enum _Stage { setup, ready, running, done }

class BreathScreen extends StatefulWidget {
  const BreathScreen({super.key, required this.pattern});
  final BreathPattern pattern;
  @override
  State<BreathScreen> createState() => _BreathScreenState();
}

class _BreathScreenState extends State<BreathScreen> with SingleTickerProviderStateMixin {
  late int minutes = widget.pattern.defaultMinutes;
  _Stage stage = _Stage.setup;
  late final Ticker _ticker = createTicker(_onTick);
  Duration _base = Duration.zero; // temps accumulé avant la dernière pause
  Duration _sinceResume = Duration.zero;
  bool paused = false;
  int _lastPhase = -1;
  int _lastCycle = -1;
  int _lastReady = -1;
  int _practiced = 0;

  BreathPattern get p => widget.pattern;
  double get elapsed => (_base + _sinceResume).inMilliseconds / 1000;
  static const _readySeconds = 3;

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
    _lastPhase = -1;
    _lastCycle = -1;
    _lastReady = -1;
    paused = false;
    keepScreenOn(true);
    setState(() => stage = _Stage.ready);
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  void _onTick(Duration d) {
    _sinceResume = d;
    if (stage == _Stage.ready) {
      final left = _readySeconds - elapsed;
      final n = left.ceil();
      if (n != _lastReady && n > 0) {
        _lastReady = n;
        cue(Sfx.tap);
      }
      if (left <= 0) {
        _ticker.stop();
        _base = Duration.zero;
        _sinceResume = Duration.zero;
        stage = _Stage.running;
        _ticker.start();
      }
      setState(() {});
      return;
    }
    final s = p.stateAt(elapsed, minutes);
    if (s.done) {
      _finish(completed: true);
      return;
    }
    if (s.phaseIndex != _lastPhase || s.cycle != _lastCycle) {
      _lastPhase = s.phaseIndex;
      _lastCycle = s.cycle;
      cue(switch (s.phase.step) {
        BreathStep.inhale => Sfx.breathIn,
        BreathStep.exhale => Sfx.breathOut,
        _ => Sfx.breathHold,
      });
    }
    setState(() {});
  }

  void _togglePause() {
    if (stage != _Stage.running) return;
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
    final secs = completed ? p.totalSeconds(minutes).round() : elapsed.round();
    _practiced = secs;
    if (stage == _Stage.running) {
      MindLog.instance.addPractice(secs);
      cue(Sfx.bell, strong: true);
    }
    setState(() => stage = _Stage.done);
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(p.color);
    return PopScope(
      canPop: stage != _Stage.running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish(completed: false);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(p.name), actions: const [GuideToggles()]),
        body: SafeArea(
          child: switch (stage) {
            _Stage.setup => _setup(context, color),
            _Stage.done => MindDone(
                title: tr('Bravo, séance de respiration terminée'),
                lines: [
                  '${p.name} · ${mmss(_practiced)}',
                  tr('Aujourd\'hui : ${MindLog.instance.minutesOn(DateTime.now())} min de calme'),
                ],
                onAgain: _start,
              ),
            _ => _running(context, color),
          },
        ),
      ),
    );
  }

  Widget _setup(BuildContext context, Color color) {
    final cycles = p.cyclesFor(minutes);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Center(
        child: SizedBox(
          height: 200,
          child: BreathCircle(
            scale: 0.6,
            color: color,
            progress: 0,
            child: Text(p.rhythm, style: const TextStyle(fontFamily: 'Anton', fontSize: 26, color: Color(0xFF0A0A0A))),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(p.benefit, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      const SizedBox(height: 8),
      Text(p.how, textAlign: TextAlign.center),
      const SizedBox(height: 20),
      Text(tr('Durée'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      MinutesPicker(value: minutes, onChanged: (m) => setState(() => minutes = m)),
      const SizedBox(height: 8),
      Text(
        tr('$cycles cycles · ${p.perMinute.toStringAsFixed(p.perMinute == p.perMinute.roundToDouble() ? 0 : 1).replaceFirst('.', ',')} respirations par minute'),
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        key: const Key('breath-start'),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        onPressed: _start,
        icon: const Icon(Icons.play_arrow),
        label: Text(tr('Commencer')),
      ),
      const SizedBox(height: 12),
      Text(
        tr('Assis ou allongé, épaules relâchées. Arrête si tu as la tête qui tourne.'),
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
      ),
    ]);
  }

  Widget _running(BuildContext context, Color color) {
    final ready = stage == _Stage.ready;
    final s = p.stateAt(ready ? 0 : elapsed, minutes);
    final total = p.totalSeconds(minutes);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(children: [
      const SizedBox(height: 8),
      Text(ready ? tr('Prépare-toi') : tr('Cycle ${s.cycle} / ${s.cycles}'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(mmss(ready ? total : total - elapsed), style: const TextStyle(fontFamily: 'Anton', fontSize: 30)),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: BreathCircle(
              scale: ready ? 0 : s.scale,
              color: color,
              progress: ready ? 0 : elapsed / total,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  ready ? tr('Prêt ?') : s.phase.label,
                  key: const Key('breath-phase'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF0A0A0A), fontWeight: FontWeight.w800, fontSize: 20),
                ),
                Text(
                  '${ready ? (_readySeconds - elapsed).ceil().clamp(1, _readySeconds) : s.countdown}',
                  style: const TextStyle(color: Color(0xFF0A0A0A), fontFamily: 'Anton', fontSize: 44, height: 1.1),
                ),
              ]),
            ),
          ),
        ),
      ),
      if (!ready)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < p.phases.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: i == s.phaseIndex ? color : null,
                  label: Text(
                    '${p.phases[i].seconds.toStringAsFixed(0)} s',
                    style: TextStyle(fontWeight: FontWeight.w700, color: i == s.phaseIndex ? const Color(0xFF0A0A0A) : null),
                  ),
                ),
              ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          OutlinedButton.icon(
            key: const Key('breath-stop'),
            onPressed: () => _finish(completed: false),
            icon: const Icon(Icons.stop),
            label: Text(tr('Arrêter')),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            key: const Key('breath-pause'),
            onPressed: ready ? null : _togglePause,
            icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            label: Text(paused ? tr('Reprendre') : tr('Pause')),
          ),
        ]),
      ),
    ]);
  }
}
