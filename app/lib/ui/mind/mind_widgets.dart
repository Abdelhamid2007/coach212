// Éléments communs de la rubrique Respiration & concentration.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/mind.dart';
import '../../services/sounds.dart';
import '../common.dart';

/// Réglages du guidage (son et vibration), gardés sur l'appareil.
class MindPrefs {
  MindPrefs._();
  static bool sound = true;
  static bool vibrate = true;
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      sound = p.getBool('coach212_mind_sound') ?? true;
      vibrate = p.getBool('coach212_mind_vibrate') ?? true;
    } catch (_) {}
    _loaded = true;
  }

  static Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('coach212_mind_sound', sound);
      await p.setBool('coach212_mind_vibrate', vibrate);
    } catch (_) {}
  }
}

/// Signal de guidage : son (si activé) et vibration (si activée).
void cue(Sfx s, {bool strong = false}) {
  if (MindPrefs.sound) Sounds.play(s, guide: true);
  if (MindPrefs.vibrate) {
    try {
      strong ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
    } catch (_) {}
  }
}

/// Garde l'écran allumé pendant un exercice.
void keepScreenOn(bool on) {
  try {
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) return;
    (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {});
  } catch (_) {}
}

String mmss(num seconds) {
  final s = seconds.ceil().clamp(0, 99999);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Boutons son / vibration.
class GuideToggles extends StatefulWidget {
  const GuideToggles({super.key});
  @override
  State<GuideToggles> createState() => _GuideTogglesState();
}

class _GuideTogglesState extends State<GuideToggles> {
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          key: const Key('mind-sound'),
          tooltip: MindPrefs.sound ? tr('Couper le son') : tr('Activer le son'),
          icon: Icon(MindPrefs.sound ? Icons.volume_up : Icons.volume_off),
          onPressed: () {
            setState(() => MindPrefs.sound = !MindPrefs.sound);
            MindPrefs.save();
          },
        ),
        IconButton(
          key: const Key('mind-vibrate'),
          tooltip: MindPrefs.vibrate ? tr('Couper la vibration') : tr('Activer la vibration'),
          icon: Icon(MindPrefs.vibrate ? Icons.vibration : Icons.smartphone),
          onPressed: () {
            setState(() => MindPrefs.vibrate = !MindPrefs.vibrate);
            MindPrefs.save();
          },
        ),
      ]);
}

/// Choix de la durée en minutes.
class MinutesPicker extends StatelessWidget {
  const MinutesPicker({super.key, required this.value, required this.onChanged, this.options = const [1, 2, 3, 5, 10]});
  final int value;
  final ValueChanged<int> onChanged;
  final List<int> options;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final m in {...options, value}.toList()..sort())
            ChoiceChip(label: Text(tr('$m min')), selected: m == value, onSelected: (_) => onChanged(m)),
        ],
      );
}

/// Carte pastel d'un exercice (texte toujours foncé : lisible en mode clair et sombre).
class MindCard extends StatelessWidget {
  const MindCard({super.key, required this.color, required this.icon, required this.title, required this.subtitle, this.trailing, this.onTap});
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: ink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: Color(0xFF3B3B36), fontSize: 12.5)),
                  ]),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: ink.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                    child: Text(trailing!, style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: ink),
              ]),
            ),
          ),
        ),
      );
}

/// Écran de fin d'un exercice.
class MindDone extends StatelessWidget {
  const MindDone({super.key, required this.title, required this.lines, required this.onAgain});
  final String title;
  final List<String> lines;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final log = MindLog.instance;
    final streak = log.streak();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(color: lime, shape: BoxShape.circle),
            child: const Icon(Icons.spa, size: 42, color: ink),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(l, textAlign: TextAlign.center)),
          if (streak > 0) ...[
            const SizedBox(height: 6),
            Text(tr('Série : $streak jours de suite'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 24),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            OutlinedButton.icon(onPressed: onAgain, icon: const Icon(Icons.replay), label: Text(tr('Recommencer'))),
            FilledButton.icon(key: const Key('mind-finish'), onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.check), label: Text(tr('Terminer'))),
          ]),
        ]),
      ),
    );
  }
}

/// Cercle de respiration : taille selon [scale] (0 vide, 1 plein), anneau de progression globale.
class BreathCircle extends StatelessWidget {
  const BreathCircle({super.key, required this.scale, required this.color, required this.progress, required this.child});
  final double scale;
  final Color color;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, c) {
      final size = (c.maxWidth < c.maxHeight ? c.maxWidth : c.maxHeight).clamp(160.0, 360.0);
      final inner = size * (0.42 + 0.5 * scale);
      return SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              strokeWidth: 4,
              color: dark ? lime : ink,
              backgroundColor: (dark ? Colors.white : ink).withValues(alpha: 0.08),
            ),
          ),
          // Halo
          Container(
            width: inner + 26,
            height: inner + 26,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.25 + 0.2 * scale)),
          ),
          Container(
            width: inner,
            height: inner,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [Color.lerp(color, Colors.white, 0.45)!, color]),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 30 * scale + 6)],
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ]),
      );
    });
  }
}
