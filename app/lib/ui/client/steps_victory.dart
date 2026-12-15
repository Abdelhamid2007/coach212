// Fête de l'objectif de pas : dès que les pas du jour (Samsung Health via Health Connect,
// ou saisis à la main) atteignent la cible, animation plein écran + fanfare de victoire.
// Une seule fois par jour et par compte (date gardée sur l'appareil).
// La même fête (showVictory) salue aussi la fin d'une séance d'entraînement.
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/sounds.dart';
import '../common.dart';

/// Clé de la dernière fête (date ISO) pour ce compte.
String stepsVictoryKey(String uid) => 'coach212_steps_victory_$uid';

/// Invisible : surveille les pas du jour et lance la fête quand la cible est atteinte.
class StepsVictoryWatcher extends StatefulWidget {
  const StepsVictoryWatcher({super.key, required this.uid, required this.date, required this.steps, required this.goal});
  final String uid;
  final DateTime date;
  final int steps;
  final int goal;

  @override
  State<StepsVictoryWatcher> createState() => _StepsVictoryWatcherState();
}

class _StepsVictoryWatcherState extends State<StepsVictoryWatcher> {
  // Évite deux fêtes si les pas changent pendant la lecture des préférences.
  static bool _busy = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(StepsVictoryWatcher old) {
    super.didUpdateWidget(old);
    if (old.steps != widget.steps || old.goal != widget.goal || old.date != widget.date) _schedule();
  }

  void _schedule() {
    if (!_reached) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  bool get _reached {
    final now = DateTime.now();
    final d = widget.date;
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return today && widget.goal > 0 && widget.steps >= widget.goal;
  }

  Future<void> _check() async {
    if (_busy || !mounted || !_reached) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = stepsVictoryKey(widget.uid);
      final day = isoDate(widget.date);
      if (prefs.getString(key) == day || !mounted) return;
      await prefs.setString(key, day);
      if (!mounted) return;
      await showStepsVictory(context, steps: widget.steps, goal: widget.goal);
    } catch (_) {
      // Une fête ratée ne doit jamais gêner l'utilisateur.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Affiche la fête de l'objectif de pas (confettis, trophée, fanfare).
Future<void> showStepsVictory(BuildContext context, {required int steps, required int goal}) => showVictory(
      context,
      title: tr('Objectif de pas atteint !'),
      headline: tr('${_fmt(steps)} pas aujourd\'hui'),
      detail: tr('Cible de ${_fmt(goal)} pas dépassée. Bravo, continue comme ça !'),
      trophyKey: const Key('steps-victory'),
      okKey: const Key('steps-victory-ok'),
    );

/// Fête plein écran réutilisable (objectif de pas, fin de séance) : confettis, trophée,
/// vibration et fanfare.
Future<void> showVictory(
  BuildContext context, {
  required String title,
  required String headline,
  required String detail,
  Key trophyKey = const Key('victory'),
  Key okKey = const Key('victory-ok'),
}) {
  Sounds.play(Sfx.victory);
  HapticFeedback.heavyImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Fermer'),
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, _) => _VictoryView(title: title, headline: headline, detail: detail, trophyKey: trophyKey, okKey: okKey),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(opacity: anim, child: child),
  );
}

class _VictoryView extends StatefulWidget {
  const _VictoryView({required this.title, required this.headline, required this.detail, required this.trophyKey, required this.okKey});
  final String title, headline, detail;
  final Key trophyKey, okKey;
  @override
  State<_VictoryView> createState() => _VictoryViewState();
}

class _VictoryViewState extends State<_VictoryView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..forward();
  late final List<_Confetto> _confetti = _Confetto.burst(90);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trophy = CurvedAnimation(parent: _c, curve: const Interval(0, 0.35, curve: Curves.elasticOut));
    final text = CurvedAnimation(parent: _c, curve: const Interval(0.12, 0.4, curve: Curves.easeOut));
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(child: CustomPaint(painter: _ConfettiPainter(_confetti, _c))),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: trophy,
                      child: Container(
                        key: widget.trophyKey,
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                          border: Border.all(color: lime, width: 4),
                          boxShadow: [BoxShadow(color: lime.withValues(alpha: 0.45), blurRadius: 36, spreadRadius: 4)],
                        ),
                        child: const Icon(Icons.emoji_events, color: Color(0xFFFFC83D), size: 76),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FadeTransition(
                      opacity: text,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(text),
                        child: Column(
                          children: [
                            Text(widget.title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontFamily: 'Anton', color: lime, fontSize: 34, height: 1.1)),
                            const SizedBox(height: 10),
                            Text(widget.headline,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text(widget.detail,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70, fontSize: 15)),
                            const SizedBox(height: 28),
                            FilledButton(
                              key: widget.okKey,
                              style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: ink, padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14)),
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text(tr('Super !'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 12500 → « 12 500 ».
String _fmt(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

class _Confetto {
  _Confetto(this.x, this.vx, this.vy, this.spin, this.size, this.color, this.round);
  final double x, vx, vy, spin, size;
  final Color color;
  final bool round;

  static const _colors = [lime, Color(0xFFFFC83D), Colors.white, Color(0xFF3DDC97), Color(0xFFFF6B6B), Color(0xFF5AB0FF)];

  /// Gerbe tirée du bas de l'écran, vers le haut, qui retombe ensuite.
  static List<_Confetto> burst(int n) {
    final r = math.Random(212);
    return [
      for (var i = 0; i < n; i++)
        _Confetto(
          0.15 + r.nextDouble() * 0.7,
          (r.nextDouble() - 0.5) * 0.9,
          1.1 + r.nextDouble() * 0.7,
          (r.nextDouble() - 0.5) * 18,
          5 + r.nextDouble() * 6,
          _colors[i % _colors.length],
          r.nextBool(),
        ),
    ];
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.confetti, this.anim) : super(repaint: anim);
  final List<_Confetto> confetti;
  final Animation<double> anim;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value * 3.6; // secondes
    final fade = anim.value < 0.75 ? 1.0 : (1 - (anim.value - 0.75) / 0.25).clamp(0.0, 1.0);
    final paint = Paint();
    for (final c in confetti) {
      // Mouvement balistique en fraction de hauteur d'écran : départ en bas, gravité 0,9.
      final x = (c.x + c.vx * t * 0.35) * size.width;
      final y = size.height * (1.02 - c.vy * t + 0.9 * t * t * 0.5);
      if (y > size.height + 20 || y < -20) continue;
      paint.color = c.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(c.spin * t * 0.3);
      if (c.round) {
        canvas.drawCircle(Offset.zero, c.size / 2, paint);
      } else {
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: c.size, height: c.size * 0.45), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
