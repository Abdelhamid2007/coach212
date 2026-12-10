// Activité physique en cours : le client choisit ce qu'il fait (marche, course, vélo…),
// l'app suit le temps et les pas, et calcule les calories selon l'activité (lib/core/activity.dart).
import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/activity.dart';
import '../../core/models.dart';
import '../../services/session.dart';
import '../../services/sounds.dart';
import '../../services/step_counter.dart';
import '../../services/timer_alerts.dart';
import '../common.dart';

Future<void> openActivities(BuildContext context, ClientData client, DateTime date) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => ActivityPickerScreen(client: client, date: date),
  ),
);

String _clock(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String _thousands(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

String _dec(double v) => v.toStringAsFixed(1).replaceFirst('.', ',');

/// Carte de l'onglet Jour : « Bouger maintenant », avec les activités déjà faites aujourd'hui.
class MoveTodayCard extends StatelessWidget {
  const MoveTodayCard({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final done = dayActivities(client.dayLog(isoDate(date)));
    final kcal = done.fold(0.0, (a, r) => a + r.kcal);
    final mins = done.fold(0, (a, r) => a + r.seconds) ~/ 60;
    return Material(
      key: const Key('move-tile'),
      color: lime,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openActivities(context, client, date),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(11)),
                child: const Text('🏃', style: TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Bouger maintenant'),
                      style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    Text(
                      done.isEmpty ? tr('Marche, course, vélo… chrono, pas et calories') : tr('${done.length} activité(s) · $mins min · ${kcal.round()} kcal'),
                      style: const TextStyle(color: Color(0xFF2B2B26), fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_arrow_rounded, color: lime, size: 16),
                    const SizedBox(width: 2),
                    Text(
                      tr('Go'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmojiBubble extends StatelessWidget {
  const _EmojiBubble(this.emoji, {this.size = 44, this.color = Colors.white});
  final String emoji;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: ink.withValues(alpha: 0.08)),
    ),
    child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
  );
}

// ---------------------------------------------------------------------------------------------
// Choix de l'activité
// ---------------------------------------------------------------------------------------------

class ActivityPickerScreen extends StatefulWidget {
  const ActivityPickerScreen({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;
  @override
  State<ActivityPickerScreen> createState() => _ActivityPickerScreenState();
}

class _ActivityPickerScreenState extends State<ActivityPickerScreen> {
  ActivityKind? picked;
  ActivityIntensity intensity = ActivityIntensity.moderate;

  Profile get p => widget.client.profile!;

  /// Calories pour 30 min, pour donner un ordre d'idée sur chaque tuile.
  int _per30(ActivityKind k) => activityKcal(k.met(ActivityIntensity.moderate), p.weightKg, 30).round();

  Future<void> _go() async {
    final k = picked;
    if (k == null) return;
    Sounds.play(Sfx.go);
    HapticFeedback.mediumImpact();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ActivityLiveScreen(client: widget.client, date: widget.date, kind: k, intensity: intensity),
      ),
    );
    if (mounted) setState(() => picked = null);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Bouger maintenant'))),
      body: ListenableBuilder(
        listenable: widget.client,
        builder: (context, _) {
          final done = dayActivities(widget.client.dayLog(isoDate(widget.date))).reversed.toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              Text(tr('Qu\'est-ce que tu fais ?'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                tr('Choisis ton activité : l\'app suit le temps et tes pas, et calcule les calories selon ce que tu fais.'),
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth > 520 ? 4 : 3;
                  const gap = 10.0;
                  Widget tile(ActivityKind k) => _KindTile(
                    kind: k,
                    per30: _per30(k),
                    selected: picked == k,
                    dimmed: picked != null && picked != k,
                    onTap: () {
                      Sounds.play(Sfx.tap);
                      HapticFeedback.selectionClick();
                      setState(() => picked = picked == k ? null : k);
                    },
                  );
                  // Lignes de tuiles de même hauteur.
                  return Column(
                    children: [
                      for (var i = 0; i < activityKinds.length; i += cols)
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var j = i; j < i + cols; j++) ...[
                                  if (j > i) const SizedBox(width: gap),
                                  Expanded(child: j < activityKinds.length ? tile(activityKinds[j]) : const SizedBox()),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text(tr('Aujourd\'hui'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                for (final r in done) _DoneRow(record: r, onDelete: () => _delete(r)),
              ],
            ],
          );
        },
      ),
      bottomSheet: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, child: c),
        child: picked == null ? const SizedBox.shrink() : _startPanel(picked!),
      ),
    );
  }

  Widget _startPanel(ActivityKind k) {
    final kcal = activityKcal(k.met(intensity), p.weightKg, 30).round();
    return Container(
      key: ValueKey('start-${k.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _EmojiBubble(k.emoji, size: 46, color: Color(k.color)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(k.labelFr), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      Text(
                        k.stepBased ? tr('Allure mesurée avec tes pas · ~$kcal kcal / 30 min') : tr('~$kcal kcal / 30 min à cette intensité'),
                        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!k.stepBased) ...[const SizedBox(height: 12), _IntensityPicker(value: intensity, onChanged: (i) => setState(() => intensity = i))],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                key: const Key('activity-start'),
                style: FilledButton.styleFrom(
                  backgroundColor: ink,
                  foregroundColor: lime,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _go,
                icon: const Icon(Icons.play_arrow_rounded, size: 28),
                label: Text(tr('C\'est parti'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(ActivityRecord r) async {
    final log = widget.client.dayLog(isoDate(widget.date));
    final list = [
      for (final a in (log['activities'] as List? ?? const []))
        if (a is! Map || a['start'] != r.toJson()['start']) a,
    ];
    final changes = <String, dynamic>{'activities': list};
    final s = AppScope.of(context);
    if (r.activity?.countsSteps == true && !s.autoHealthSync) {
      changes['steps'] = math.max(0, ((log['steps'] as num?) ?? 0).toInt() - r.steps);
    }
    await guard(context, () => widget.client.updateDayLog(widget.date, changes), success: tr('Activité supprimée'));
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({required this.kind, required this.per30, required this.selected, required this.dimmed, required this.onTap});
  final ActivityKind kind;
  final int per30;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: selected ? 1.06 : 1,
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOutBack,
    child: AnimatedOpacity(
      opacity: dimmed ? 0.55 : 1,
      duration: const Duration(milliseconds: 180),
      child: Material(
        key: ValueKey('activity-${kind.id}'),
        color: Color(kind.color),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? ink : Colors.transparent, width: 2.5),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(kind.emoji, style: const TextStyle(fontSize: 32)),
                const SizedBox(height: 4),
                Text(
                  tr(kind.labelFr),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 12.5, height: 1.15),
                ),
                const SizedBox(height: 4),
                Text(tr('~$per30 kcal/30 min'), style: const TextStyle(color: Color(0xFF4A4A44), fontSize: 10.5)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _IntensityPicker extends StatelessWidget {
  const _IntensityPicker({required this.value, required this.onChanged, this.dark = false});
  final ActivityIntensity value;
  final ValueChanged<ActivityIntensity> onChanged;
  final bool dark;
  static const _icons = ['🙂', '😤', '🔥'];

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final i in ActivityIntensity.values) ...[
        if (i.index > 0) const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            key: ValueKey('intensity-${i.name}'),
            onTap: () {
              Sounds.play(Sfx.toggle);
              onChanged(i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: value == i ? lime : (dark ? Colors.white.withValues(alpha: 0.08) : Theme.of(context).colorScheme.surfaceContainerHighest),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(_icons[i.index], style: const TextStyle(fontSize: 18)),
                  Text(
                    tr(i.labelFr),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: value == i ? ink : (dark ? Colors.white : null)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

class _DoneRow extends StatelessWidget {
  const _DoneRow({required this.record, required this.onDelete});
  final ActivityRecord record;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) {
    final k = record.activity;
    final t = TimeOfDay.fromDateTime(record.start);
    return Card(
      child: ListTile(
        leading: _EmojiBubble(k?.emoji ?? '🏅', size: 42, color: Color(k?.color ?? 0xFFF1F1EC)),
        title: Text(tr(k?.labelFr ?? 'Activité'), style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          [
            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
            tr('${(record.seconds / 60).round()} min'),
            if (record.steps > 0) tr('${_thousands(record.steps)} pas'),
          ].join(' · '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${record.kcal.round()} kcal', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(tooltip: tr('Supprimer'), icon: const Icon(Icons.delete_outline, size: 20), onPressed: onDelete),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Suivi en direct
// ---------------------------------------------------------------------------------------------

enum _StepSource { phone, health, estimate }

class ActivityLiveScreen extends StatefulWidget {
  const ActivityLiveScreen({super.key, required this.client, required this.date, required this.kind, required this.intensity});
  final ClientData client;
  final DateTime date;
  final ActivityKind kind;
  final ActivityIntensity intensity;
  @override
  State<ActivityLiveScreen> createState() => _ActivityLiveScreenState();
}

class _ActivityLiveScreenState extends State<ActivityLiveScreen> with SingleTickerProviderStateMixin {
  late ActivityIntensity intensity = widget.intensity;
  late final DateTime start = clock.now();
  late final AnimationController _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..repeat(reverse: true);
  Timer? _tick;
  LiveStepCounter? _counter;
  StreamSubscription<int>? _stepSub;
  _StepSource source = _StepSource.estimate;

  Duration _base = Duration.zero; // temps avant la dernière pause
  DateTime? _resumedAt;
  int _raw = 0; // pas comptés depuis le début (pauses comprises)
  int _pausedSteps = 0; // pas faits pendant les pauses, retirés
  int _rawAtPause = 0;
  final _samples = <(DateTime, int)>[]; // pour la cadence de la dernière minute
  bool saving = false;

  ActivityKind get k => widget.kind;
  Profile get p => widget.client.profile!;
  bool get paused => _resumedAt == null;
  int get seconds => (_base + (paused ? Duration.zero : clock.now().difference(_resumedAt!))).inSeconds;
  double get minutes => seconds / 60;
  int get steps => !k.countsSteps
      ? 0
      : source == _StepSource.estimate
      ? estimatedSteps(k, minutes)
      : math.max(0, _raw - _pausedSteps);

  /// Cadence (pas/min) de la dernière minute, 0 si inconnue.
  double get cadence {
    if (source == _StepSource.estimate || _samples.length < 2) return 0;
    final a = _samples.first, b = _samples.last;
    final min = b.$1.difference(a.$1).inMilliseconds / 60000;
    return min < 0.25 ? 0 : (b.$2 - a.$2) / min;
  }

  ActivityRecord get record => buildActivity(
    kind: k,
    intensity: intensity,
    start: start,
    seconds: seconds,
    weightKg: p.weightKg,
    heightCm: p.heightCm,
    measuredSteps: source == _StepSource.estimate ? null : steps,
  );

  @override
  void initState() {
    super.initState();
    _resumedAt = start;
    TimerAlerts.keepScreenOn(true);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    if (k.countsSteps) _startSteps();
  }

  /// Session de l'app, lue sans abonnement (utilisable hors de build).
  AppSession? get _session => context.getInheritedWidgetOfExactType<AppScope>()?.notifier;

  Future<void> _startSteps() async {
    final c = LiveStepCounter.create();
    if (await c.start()) {
      if (!mounted) return c.stop();
      _counter = c;
      setState(() => source = _StepSource.phone);
      _stepSub = c.steps.listen((v) {
        _raw = v;
        if (mounted) setState(() {});
      });
      return;
    }
    final s = _session;
    if (s != null && s.health.supported && s.autoHealthSync && await s.health.stepsBetween(start, clock.now()) != null) {
      if (mounted) setState(() => source = _StepSource.health);
    }
  }

  int _ticks = 0;
  Future<void> _onTick() async {
    if (!mounted) return;
    _ticks++;
    if (source == _StepSource.health && _ticks % 20 == 0) {
      final v = await _session?.health.stepsBetween(start, clock.now());
      if (v != null) _raw = v;
    }
    final now = clock.now();
    if (!paused) {
      _samples.add((now, steps));
      _samples.removeWhere((e) => now.difference(e.$1) > const Duration(seconds: 60));
    }
    // Rythme de l'animation : suit la cadence (ou l'intensité).
    final c = cadence > 0 ? cadence : (k.cadence > 0 ? k.cadence.toDouble() : 60.0 + 30 * intensity.index);
    final ms = (60000 / c.clamp(40, 200) * 2).round().clamp(500, 1500);
    if ((_beat.duration!.inMilliseconds - ms).abs() > 60) {
      _beat.duration = Duration(milliseconds: ms);
      if (!paused) _beat.repeat(reverse: true);
    }
    // Petit son chaque minute ronde, pour l'encouragement.
    if (!paused && seconds > 0 && seconds % 60 == 0) HapticFeedback.lightImpact();
    if (mounted) setState(() {});
  }

  void _togglePause() {
    Sounds.play(Sfx.toggle);
    HapticFeedback.mediumImpact();
    setState(() {
      if (paused) {
        _pausedSteps += _raw - _rawAtPause;
        _resumedAt = clock.now();
        _samples.clear();
        _beat.repeat(reverse: true);
      } else {
        _base += clock.now().difference(_resumedAt!);
        _resumedAt = null;
        _rawAtPause = _raw;
        _beat.stop();
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _stepSub?.cancel();
    _counter?.stop();
    _beat.dispose();
    TimerAlerts.keepScreenOn(false);
    super.dispose();
  }

  Future<void> _finish() async {
    final wasPaused = paused;
    if (!paused) _togglePause();
    final r = record;
    final saved = await showModalBottomSheet<ActivityRecord>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FinishSheet(record: r, kind: k, weightKg: p.weightKg, heightCm: p.heightCm),
    );
    if (saved == null || !mounted) {
      if (mounted && paused && !wasPaused) _togglePause(); // « Continuer »
      return;
    }
    setState(() => saving = true);
    final s = AppScope.of(context);
    final log = widget.client.dayLog(isoDate(widget.date));
    final changes = <String, dynamic>{
      'activities': [...(log['activities'] as List? ?? const []), saved.toJson()],
    };
    // Sans synchro Health Connect, les pas de l'activité s'ajoutent aux pas du jour
    // (avec la synchro, le téléphone les compte déjà).
    if (k.countsSteps && !s.autoHealthSync && saved.steps > 0) {
      changes['steps'] = ((log['steps'] as num?) ?? 0).toInt() + saved.steps;
    }
    final nav = Navigator.of(context);
    await guard(
      context,
      () => widget.client.updateDayLog(widget.date, changes),
      success: tr('Bravo ! ${saved.kcal.round()} kcal brûlées'),
      sound: Sfx.celebrate,
    );
    if (mounted) {
      setState(() => _done = true);
      nav.pop();
    }
  }

  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final speed = speedKmh(k, cadence, p.heightCm);
    final accent = Color(k.color);
    return PopScope(
      canPop: _done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: inkDeep,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: tr('Terminer'),
                      onPressed: _finish,
                      icon: const Icon(Icons.close, color: Colors.white70),
                    ),
                    Expanded(
                      child: Text(
                        tr(k.labelFr).toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: 'Anton', color: Colors.white, fontSize: 20, letterSpacing: 1.2),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 6),
                _SourcePill(source: source, countsSteps: k.countsSteps),
                Expanded(
                  child: Center(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final size = math.min(box.maxWidth, box.maxHeight).clamp(200.0, 340.0);
                        return SizedBox(
                          width: size,
                          height: size,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: Size.square(size),
                                painter: _RingPainter(progress: (seconds % 60) / 60, color: lime, track: Colors.white12),
                              ),
                              AnimatedBuilder(
                                animation: _beat,
                                builder: (_, child) {
                                  final v = paused ? 0.0 : Curves.easeInOut.transform(_beat.value);
                                  return Container(
                                    width: size * (0.72 + 0.04 * v),
                                    height: size * (0.72 + 0.04 * v),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: accent.withValues(alpha: 0.10 + 0.06 * v),
                                    ),
                                    child: child,
                                  );
                                },
                                child: Padding(
                                  padding: EdgeInsets.all(size * 0.08),
                                  child: FittedBox(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AnimatedBuilder(
                                          animation: _beat,
                                          builder: (_, child) => Transform.translate(
                                            offset: Offset(0, paused ? 0 : -6 * _beat.value),
                                            child: Transform.rotate(angle: paused ? 0 : (_beat.value - 0.5) * 0.12, child: child),
                                          ),
                                          child: Text(k.emoji, style: TextStyle(fontSize: size * 0.16)),
                                        ),
                                        Text(
                                          _clock(seconds),
                                          key: const Key('activity-clock'),
                                          style: TextStyle(fontFamily: 'Anton', color: Colors.white, fontSize: size * 0.2, height: 1.1),
                                        ),
                                        Text(
                                          paused ? tr('En pause') : tr('En cours'),
                                          style: TextStyle(color: paused ? saffron : lime, fontWeight: FontWeight.w700, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _StatBox(key: const Key('activity-kcal'), value: '${r.kcal.round()}', label: tr('kcal'), icon: '🔥', highlight: true),
                    ),
                    const SizedBox(width: 8),
                    if (k.countsSteps)
                      Expanded(
                        child: _StatBox(
                          key: const Key('activity-steps'),
                          value: '${source == _StepSource.estimate ? '≈' : ''}${_thousands(steps)}',
                          label: tr('pas'),
                          icon: '👣',
                        ),
                      )
                    else
                      Expanded(
                        child: _StatBox(value: _dec(r.met), label: tr('effort (MET)'), icon: '💪'),
                      ),
                    const SizedBox(width: 8),
                    if (k.stepBased && speed > 0)
                      Expanded(
                        child: _StatBox(value: _dec(speed), label: tr('km/h'), icon: '⚡'),
                      )
                    else if (k.countsSteps && cadence > 0)
                      Expanded(
                        child: _StatBox(value: '${cadence.round()}', label: tr('pas/min'), icon: '⚡'),
                      )
                    else
                      Expanded(
                        child: _StatBox(value: '${(r.kcal / math.max(minutes, 1 / 60) * 60).round()}', label: tr('kcal/h'), icon: '⚡'),
                      ),
                  ],
                ),
                if (!k.stepBased) ...[
                  const SizedBox(height: 12),
                  _IntensityPicker(value: intensity, dark: true, onChanged: (i) => setState(() => intensity = i)),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 58,
                        child: OutlinedButton.icon(
                          key: const Key('activity-finish'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white38, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          ),
                          onPressed: saving ? null : _finish,
                          icon: const Icon(Icons.stop_rounded),
                          label: Text(tr('Terminer'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 58,
                        child: FilledButton.icon(
                          key: const Key('activity-pause'),
                          style: FilledButton.styleFrom(
                            backgroundColor: lime,
                            foregroundColor: ink,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          ),
                          onPressed: _togglePause,
                          icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 28),
                          label: Text(paused ? tr('Reprendre') : tr('Pause'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill({required this.source, required this.countsSteps});
  final _StepSource source;
  final bool countsSteps;
  @override
  Widget build(BuildContext context) {
    final text = !countsSteps
        ? tr('Calories selon l\'activité et l\'intensité')
        : switch (source) {
            _StepSource.phone => tr('Pas comptés par le téléphone'),
            _StepSource.health => tr('Pas lus dans Health Connect'),
            _StepSource.estimate => tr('Pas estimés : corrige-les à la fin'),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({super.key, required this.value, required this.label, required this.icon, this.highlight = false});
  final String value;
  final String label;
  final String icon;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
    decoration: BoxDecoration(color: highlight ? lime : Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(18)),
    child: Column(
      children: [
        Text(icon, style: const TextStyle(fontSize: 16)),
        FittedBox(
          child: Text(
            value,
            style: TextStyle(fontFamily: 'Anton', fontSize: 26, color: highlight ? ink : Colors.white, height: 1.15),
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: highlight ? ink : Colors.white70, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.track});
  final double progress;
  final Color color;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    final bg = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawCircle(c, r, bg);
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 10;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false, fg);
    // Repères des 12 « heures » de la minute.
    final tick = Paint()..color = Colors.white24;
    for (var i = 0; i < 12; i++) {
      final a = -math.pi / 2 + i * math.pi / 6;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 16), 2, tick);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

// ---------------------------------------------------------------------------------------------
// Fin de l'activité : résumé, pas corrigeables, enregistrement
// ---------------------------------------------------------------------------------------------

class _FinishSheet extends StatefulWidget {
  const _FinishSheet({required this.record, required this.kind, required this.weightKg, required this.heightCm});
  final ActivityRecord record;
  final ActivityKind kind;
  final double weightKg;
  final double heightCm;
  @override
  State<_FinishSheet> createState() => _FinishSheetState();
}

class _FinishSheetState extends State<_FinishSheet> {
  late int steps = widget.record.steps;
  late bool measured = widget.record.stepsMeasured;

  ActivityRecord get r => buildActivity(
    kind: widget.kind,
    intensity: widget.record.intensity,
    start: widget.record.start,
    seconds: widget.record.seconds,
    weightKg: widget.weightKg,
    heightCm: widget.heightCm,
    measuredSteps: measured ? steps : null,
  );

  void _bump(int delta) {
    Sounds.play(Sfx.tap);
    setState(() {
      steps = math.max(0, steps + delta);
      measured = true; // corrigé à la main : on s'en sert pour l'allure
    });
  }

  @override
  Widget build(BuildContext context) {
    final rec = r;
    final tooShort = rec.seconds < 30;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.kind.emoji, style: const TextStyle(fontSize: 44)),
            Text(
              tooShort ? tr('Activité trop courte') : tr('Bien joué !'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(tr(widget.kind.labelFr), style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 16),
            Row(
              children: [
                _SumBox(value: _clock(rec.seconds), label: tr('durée')),
                _SumBox(key: const Key('finish-kcal'), value: '${rec.kcal.round()}', label: tr('kcal brûlées'), strong: true),
                if (widget.kind.stepBased && rec.stepsMeasured && rec.minutes >= 0.5)
                  _SumBox(value: _dec(speedKmh(widget.kind, rec.steps / rec.minutes, widget.heightCm)), label: tr('km/h'))
                else
                  _SumBox(value: _dec(rec.met), label: tr('MET')),
              ],
            ),
            if (widget.kind.countsSteps) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  children: [
                    IconButton(key: const Key('steps-minus'), onPressed: () => _bump(-100), icon: const Icon(Icons.remove_circle_outline)),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            _thousands(steps),
                            key: const Key('finish-steps'),
                            style: const TextStyle(fontFamily: 'Anton', fontSize: 24),
                          ),
                          Text(measured ? tr('pas') : tr('pas estimés · corrige si besoin'), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton(key: const Key('steps-plus'), onPressed: () => _bump(100), icon: const Icon(Icons.add_circle_outline)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              tr('Calories en plus de ton métabolisme de base, ajoutées au « Dépensé » du jour.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('activity-continue'),
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(tr('Continuer')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const Key('activity-save'),
                    onPressed: tooShort ? null : () => Navigator.pop(context, rec),
                    style: FilledButton.styleFrom(
                      backgroundColor: ink,
                      foregroundColor: lime,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(tr('Enregistrer'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SumBox extends StatelessWidget {
  const _SumBox({super.key, required this.value, required this.label, this.strong = false});
  final String value;
  final String label;
  final bool strong;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(color: strong ? lime : Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: TextStyle(fontFamily: 'Anton', fontSize: 24, color: strong ? ink : null),
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: strong ? ink : null, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
