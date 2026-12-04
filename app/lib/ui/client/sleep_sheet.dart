// Fiche « Ma nuit » : heures de sommeil et ressenti (1 à 5), 7 dernières nuits, et effet sur la séance du jour.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/daily.dart';
import '../../core/recovery.dart';
import '../../core/wellbeing.dart';
import '../../services/session.dart';
import '../common.dart';

String _hours(double h) => h.toStringAsFixed(h == h.roundToDouble() ? 0 : 1).replaceFirst('.', ',');

/// Ouvre la fiche « Ma nuit » pour la nuit qui se termine le [date].
Future<void> openSleepSheet(BuildContext context, ClientData client, DateTime date) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SleepSheet(client: client, date: date),
    );

class SleepSheet extends StatefulWidget {
  const SleepSheet({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  State<SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<SleepSheet> {
  late final SleepNight? night = widget.client.sleepNight(widget.date);
  late double hours = night?.hours ?? widget.client.profile?.sleepHours ?? 8;
  late int? quality = night?.quality;
  bool saving = false;

  void _step(double d) => setState(() => hours = (hours + d).clamp(0, 14).toDouble());

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final t = Theme.of(context).textTheme;
    final target = c.profile?.sleepHours ?? 8;
    final preview = assessRecovery(
      night: SleepNight(hours: hours, quality: quality, deepMin: night?.deepMin, remMin: night?.remMin, lightMin: night?.lightMin, awakeMin: night?.awakeMin),
      previous: [for (var i = 1; i <= 3; i++) c.sleepNight(widget.date.subtract(Duration(days: i)))],
      targetHours: target,
      reportedBadSleep: c.wellbeing(widget.date)?.symptoms.contains(Symptom.malDormi) ?? false,
    );
    final training = c.dayContext(widget.date).training;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const IconBadge(Icons.bedtime, color: sleepColor),
              const SizedBox(width: 12),
              Expanded(child: Text(tr('Ma nuit'), style: t.titleLarge)),
              if (night?.fromHealth == true) Pill(tr('Health Connect'), icon: Icons.watch, color: sleepColor),
            ]),
            if (night?.hasStages == true) ...[
              const SizedBox(height: 8),
              Text(
                tr('Profond ${night!.deepMin} min · paradoxal ${night!.remMin ?? 0} min · léger ${night!.lightMin ?? 0} min · éveillé ${night!.awakeMin ?? 0} min'),
                style: t.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            Text(tr('Combien d\'heures as-tu dormi ?'), style: t.titleSmall),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(key: const ValueKey('sleep_minus'), onPressed: () => _step(-0.5), icon: const Icon(Icons.remove)),
              SizedBox(
                width: 120,
                child: Text('${_hours(hours)} h', key: const ValueKey('sleep_hours'), textAlign: TextAlign.center, style: t.headlineMedium),
              ),
              IconButton.filledTonal(key: const ValueKey('sleep_plus'), onPressed: () => _step(0.5), icon: const Icon(Icons.add)),
            ]),
            Center(child: Text(tr('Objectif ${_hours(target)} h · coucher conseillé ${bedtime(c.profile?.wakeTime ?? '07:00', target)}'), style: t.bodySmall)),
            const SizedBox(height: 16),
            Text(tr('Comment as-tu dormi ?'), style: t.titleSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var q = 1; q <= 5; q++)
                ChoiceChip(
                  key: ValueKey('sleep_q_$q'),
                  label: Text('${sleepQualityEmoji(q)} ${sleepQualityLabel(q)}'),
                  selected: quality == q,
                  onSelected: (on) => setState(() => quality = on ? q : null),
                ),
            ]),
            if (quality == null && night?.stageQuality != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tr('D\'après ta montre : ${sleepQualityLabel(night!.stageQuality!).toLowerCase()}'), style: t.bodySmall),
              ),
            const SizedBox(height: 16),
            _RecoveryPreview(recovery: preview, training: training, allowed: c.sleepLightAllowed),
            const SizedBox(height: 16),
            Text(tr('7 dernières nuits'), style: t.titleSmall),
            const SizedBox(height: 8),
            _LastNights(client: c, date: widget.date, target: target, today: hours),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('sleep_save'),
                icon: const Icon(Icons.check),
                label: Text(tr('Enregistrer ma nuit')),
                onPressed: saving
                    ? null
                    : () async {
                        setState(() => saving = true);
                        final nav = Navigator.of(context);
                        await guard(context, () => c.saveSleep(widget.date, hours: hours, quality: quality), success: tr('Nuit enregistrée'));
                        if (mounted) nav.pop();
                      },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RecoveryPreview extends StatelessWidget {
  const _RecoveryPreview({required this.recovery, required this.training, required this.allowed});
  final Recovery recovery;
  final bool training;
  final bool allowed;

  @override
  Widget build(BuildContext context) {
    final color = recoveryColor(recovery.level);
    final text = !training
        ? tr('Pas de séance aujourd\'hui : profite-en pour récupérer.')
        : !allowed
            ? tr('Ton coach garde ta séance telle que prévue.')
            : recovery.changes;
    return Container(
      key: const ValueKey('sleep_preview'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(recoveryIcon(recovery.level), color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Récupération ${recovery.score}/100 · ${recovery.title}'), style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 4),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

Color recoveryColor(RecoveryLevel l) => switch (l) {
      RecoveryLevel.normal => const Color(0xFF2BB673),
      RecoveryLevel.light => const Color(0xFFF4A51C),
      RecoveryLevel.recovery => const Color(0xFFE5383B),
    };

IconData recoveryIcon(RecoveryLevel l) => switch (l) {
      RecoveryLevel.normal => Icons.battery_full,
      RecoveryLevel.light => Icons.battery_4_bar,
      RecoveryLevel.recovery => Icons.battery_1_bar,
    };

/// Barres des 7 dernières nuits (la nuit en cours d'édition comprise), ligne de l'objectif.
class _LastNights extends StatelessWidget {
  const _LastNights({required this.client, required this.date, required this.target, required this.today});
  final ClientData client;
  final DateTime date;
  final double target;
  final double today;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 6; i >= 0; i--) date.subtract(Duration(days: i))];
    final values = [for (final d in days) d == date ? today : client.sleepNight(d)?.hours];
    final known = values.whereType<double>().toList();
    final avg = known.isEmpty ? null : known.reduce((a, b) => a + b) / known.length;
    final debt = known.fold<double>(0, (s, h) => s + (target - h).clamp(0, 24));
    const maxH = 10.0, barH = 70.0;
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: barH + 18,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  height: values[i] == null ? 3 : (values[i]!.clamp(0, maxH) / maxH * barH).clamp(3, barH).toDouble(),
                  decoration: BoxDecoration(
                    color: values[i] == null
                        ? Colors.grey.withValues(alpha: 0.3)
                        : (values[i]! >= target - 0.25 ? sleepColor : sleepColor.withValues(alpha: 0.45)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Text(shortWeekday(days[i]), style: t.labelSmall),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Text(
        avg == null
            ? tr('Note tes nuits pour voir ta moyenne.')
            : '${tr('Moyenne ${_hours(avg)} h')} · ${debt < 0.25 ? tr('pas de dette de sommeil') : tr('dette ${_hours(debt)} h sur la semaine')}',
        style: t.bodySmall,
      ),
    ]);
  }
}

/// Initiale du jour : L, M, M, J, V, S, D.
String shortWeekday(DateTime d) => switch (appLang) {
      AppLang.ar => const ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'],
      AppLang.en => const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
      AppLang.fr => const ['L', 'M', 'M', 'J', 'V', 'S', 'D'],
    }[d.weekday - 1];

/// Carte en haut de la séance du jour : nuit à noter, ou séance allégée après une mauvaise nuit (annulable).
class RecoveryCard extends StatelessWidget {
  const RecoveryCard({super.key, required this.client, required this.date});
  final ClientData client;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    if (!client.sleepLightAllowed) return const SizedBox.shrink();
    final r = client.recovery(date);
    final t = Theme.of(context).textTheme;
    if (!r.known) {
      return Card(
        key: const ValueKey('recovery_card'),
        child: ListTile(
          leading: const IconBadge(Icons.bedtime_outlined, color: sleepColor),
          title: Text(tr('Comment as-tu dormi ?')),
          subtitle: Text(tr('Note ta nuit : ta séance s\'allège toute seule si elle a été mauvaise.')),
          trailing: TextButton(
            key: const ValueKey('recovery_log_sleep'),
            onPressed: () => openSleepSheet(context, client, date),
            child: Text(tr('Noter')),
          ),
        ),
      );
    }
    final off = client.sleepAdjustOff(date);
    final color = recoveryColor(r.level);
    return Card(
      key: const ValueKey('recovery_card'),
      color: r.adjusts && !off ? color.withValues(alpha: 0.10) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(recoveryIcon(r.level), color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                !r.adjusts ? tr('Bien récupéré (${r.score}/100) : séance normale') : (off ? tr('Séance normale gardée malgré ta nuit') : r.title),
                style: t.titleSmall,
              ),
            ),
          ]),
          if (r.adjusts) ...[
            if (r.reasons.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.reasons.join(' · '), style: t.bodySmall)),
            if (!off) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.changes, style: t.bodySmall)),
          ],
          Wrap(alignment: WrapAlignment.end, children: [
            TextButton(
              key: const ValueKey('recovery_edit_sleep'),
              onPressed: () => openSleepSheet(context, client, date),
              child: Text(tr('Modifier ma nuit')),
            ),
            if (r.adjusts)
              TextButton(
                key: ValueKey(off ? 'recovery_lighten' : 'recovery_keep_normal'),
                onPressed: () => guard(context, () => client.updateDayLog(date, {'sleepAdjust': off ? null : 'off'}),
                    success: off ? tr('Séance allégée pour aujourd\'hui') : tr('Séance normale pour aujourd\'hui')),
                child: Text(off ? tr('Alléger ma séance') : tr('Garder ma séance normale')),
              ),
          ]),
        ]),
      ),
    );
  }
}
