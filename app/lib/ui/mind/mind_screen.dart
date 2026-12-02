// Rubrique « Respiration & concentration », séparée des séances physiques :
// respiration guidée, méditations courtes, exercices de concentration.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mind.dart';
import '../common.dart';
import 'breath_screen.dart';
import 'focus_screen.dart';
import 'meditation_screen.dart';
import 'mind_widgets.dart';

/// Ouvre la rubrique (depuis l'onglet Jour ou une recommandation).
Future<void> openMind(BuildContext context, {String? suggest}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MindScreen(suggest: suggest)));

class MindScreen extends StatefulWidget {
  const MindScreen({super.key, this.suggest});

  /// Exercice de respiration conseillé (ex. « 478 » après une mauvaise nuit).
  final String? suggest;
  @override
  State<MindScreen> createState() => _MindScreenState();
}

class _MindScreenState extends State<MindScreen> {
  final log = MindLog.instance;

  @override
  void initState() {
    super.initState();
    log.load();
  }

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final suggested = widget.suggest == null ? null : breathPatternById(widget.suggest!);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Respiration & concentration'))),
      body: ListenableBuilder(
        listenable: log,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          _Stats(log: log),
          const SizedBox(height: 14),
          if (suggested != null) ...[
            _Section(tr('Conseillé pour toi maintenant')),
            MindCard(
              key: const Key('mind-suggested'),
              color: Color(suggested.color),
              icon: Icons.recommend_outlined,
              title: suggested.name,
              subtitle: suggested.benefit,
              trailing: tr('${suggested.defaultMinutes} min'),
              onTap: () => _push(BreathScreen(pattern: suggested)),
            ),
            const SizedBox(height: 6),
          ],
          _Section(tr('Respiration guidée'), icon: Icons.air),
          for (final p in breathPatterns)
            MindCard(
              key: Key('breath-${p.id}'),
              color: Color(p.color),
              icon: Icons.air,
              title: p.name,
              subtitle: '${p.rhythm} · ${p.benefit}',
              trailing: tr('${p.defaultMinutes} min'),
              onTap: () => _push(BreathScreen(pattern: p)),
            ),
          const SizedBox(height: 6),
          _Section(tr('Méditation'), icon: Icons.self_improvement),
          for (final m in meditations)
            MindCard(
              key: Key('meditation-${m.id}'),
              color: Color(m.color),
              icon: Icons.self_improvement,
              title: m.name,
              subtitle: m.benefit,
              trailing: tr('${m.minutes} min'),
              onTap: () => _push(MeditationScreen(meditation: m)),
            ),
          MindCard(
            key: const Key('meditation-libre'),
            color: const Color(0xFFF1F1EC),
            icon: Icons.timer_outlined,
            title: tr('Minuteur libre'),
            subtitle: tr('Médite en silence, une cloche marque la fin'),
            onTap: () => _push(const MeditationScreen()),
          ),
          const SizedBox(height: 6),
          _Section(tr('Concentration'), icon: Icons.center_focus_strong),
          for (final f in FocusExercise.values)
            MindCard(
              key: Key('focus-${f.name}'),
              color: Color(f.color),
              icon: switch (f) {
                FocusExercise.countBreaths => Icons.exposure_plus_1,
                FocusExercise.fixPoint => Icons.center_focus_strong,
                FocusExercise.reaction => Icons.bolt,
                FocusExercise.digits => Icons.pin_outlined,
              },
              title: f.name,
              subtitle: f.benefit,
              trailing: switch (f) {
                FocusExercise.reaction when log.bestReactionMs != null => '${log.bestReactionMs} ms',
                FocusExercise.digits when log.bestDigits > 0 => tr('${log.bestDigits} chiffres'),
                _ => null,
              },
              onTap: () => _push(FocusScreen(exercise: f)),
            ),
          const SizedBox(height: 10),
          Text(
            tr('Ces exercices aident à gérer le stress et le sommeil ; ils ne remplacent pas l\'avis d\'un médecin. Arrête un exercice de respiration si la tête te tourne.'),
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.icon});
  final String title;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 6)],
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ]),
      );
}

/// Minutes du jour, série et 7 derniers jours.
class _Stats extends StatelessWidget {
  const _Stats({required this.log});
  final MindLog log;

  @override
  Widget build(BuildContext context) {
    final week = log.lastWeek();
    final maxV = week.fold(10, (a, b) => b > a ? b : a);
    final now = DateTime.now();
    final days = switch (appLang) {
      AppLang.ar => const ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'],
      AppLang.en => const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
      AppLang.fr => const ['L', 'M', 'M', 'J', 'V', 'S', 'D'],
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(22)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Aujourd\'hui'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${log.minutesOn(now)}', style: const TextStyle(fontFamily: 'Anton', fontSize: 34, color: lime)),
                TextSpan(text: ' ${tr('min de calme')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
              key: const Key('mind-today'),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Série : ${log.streak()} j · total ${log.totalMinutes} min'),
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ]),
        ),
        SizedBox(
          height: 64,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 7; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(
                    width: 10,
                    height: 4 + 36 * week[i] / maxV,
                    decoration: BoxDecoration(color: week[i] > 0 ? lime : Colors.white24, borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 4),
                  Text(days[DateTime(now.year, now.month, now.day - 6 + i).weekday - 1], style: const TextStyle(color: Colors.white54, fontSize: 10)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Entrée de la rubrique dans l'onglet Jour.
class MindTodayCard extends StatefulWidget {
  const MindTodayCard({super.key});
  @override
  State<MindTodayCard> createState() => _MindTodayCardState();
}

class _MindTodayCardState extends State<MindTodayCard> {
  @override
  void initState() {
    super.initState();
    MindLog.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: MindLog.instance,
        builder: (context, _) {
          final log = MindLog.instance;
          final mins = log.minutesOn(DateTime.now());
          final streak = log.streak();
          return Material(
            key: const Key('mind-tile'),
            color: const Color(0xFFBFE8D3),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openMind(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(11)),
                    child: const Icon(Icons.spa_outlined, color: ink),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('Respirer & se concentrer'), style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
                      Text(
                        mins > 0
                            ? '${tr('$mins min aujourd\'hui')}${streak > 1 ? ' · ${tr('série $streak j')}' : ''}'
                            : tr('Cohérence cardiaque, méditation, concentration'),
                        style: const TextStyle(color: Color(0xFF3B3B36), fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(99)),
                    child: Text(tr('Respirer'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ),
                ]),
              ),
            ),
          );
        },
      );
}
