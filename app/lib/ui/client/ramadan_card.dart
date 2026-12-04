// Carte Ramadan de l'onglet Jour : proposition d'activer (ou de couper) le mode Ramadan selon le calendrier,
// et les jours de jeûne : compte à rebours, déroulé de la nuit, eau entre le ftour et le shour,
// moment de la séance (avant ou après le ftour), jour sans jeûne et conseils du mois.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/daily.dart';
import '../../core/models.dart';
import '../../core/occasions.dart';
import '../../core/ramadan.dart';
import '../../core/season.dart';
import '../../services/session.dart';
import '../common.dart';

const _moon = Color(0xFFFFB400);

class RamadanCard extends StatefulWidget {
  const RamadanCard({super.key, required this.client, required this.date, this.now});
  final ClientData client;
  final DateTime date;

  /// Heure actuelle (tests). Par défaut : maintenant.
  final DateTime? now;

  @override
  State<RamadanCard> createState() => _RamadanCardState();
}

class _RamadanCardState extends State<RamadanCard> {
  static String _dismissKey(int year) => 'coach212_ramadan_later_$year';
  bool _dismissed = false;

  ClientData get client => widget.client;

  @override
  void initState() {
    super.initState();
    _loadDismissed();
  }

  Future<void> _loadDismissed() async {
    final p = client.profile!;
    final year = ramadanStatus(widget.date, city: p.city).dates.start.year;
    final prefs = await SharedPreferences.getInstance();
    if (mounted && (prefs.getBool(_dismissKey(year)) ?? false)) setState(() => _dismissed = true);
  }

  Future<void> _setActive(bool on) async {
    final p = client.profile!;
    p.ramadanActive = on;
    await client.saveProfile(p);
  }

  @override
  Widget build(BuildContext context) {
    final p = client.profile!;
    final ctx = client.dayContext(widget.date);
    if (ctx.fasting) return _fastingCard(context, p, ctx);
    final prompt = ramadanPrompt(p, widget.date);
    if (prompt == RamadanPrompt.activer && !_dismissed) return _activateCard(context, p);
    if (prompt == RamadanPrompt.desactiver) return _endCard(context, p);
    return const SizedBox.shrink();
  }

  Widget _activateCard(BuildContext context, Profile p) {
    final s = ramadanStatus(widget.date, city: p.city);
    final start = s.dates.start;
    final title = s.inProgress ? tr('Ramadan Moubarak 🌙') : tr('Le Ramadan approche 🌙');
    final when = s.inProgress
        ? tr('Jour ${s.day} du Ramadan (date estimée).')
        : tr('Début estimé le ${start.day}/${start.month.toString().padLeft(2, '0')}, à confirmer avec l\'annonce officielle.');
    return Card(
      key: const Key('ramadan-activate'),
      color: _moon.withValues(alpha: 0.14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.nightlight_round, color: _moon),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Text(when),
          const SizedBox(height: 4),
          Text(tr('Le mode Ramadan place tes repas au ftour et au shour, ta séance avant ou après le ftour, et tes rappels d\'eau la nuit.'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
              key: const Key('ramadan-later'),
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(_dismissKey(start.year), true);
                if (mounted) setState(() => _dismissed = true);
              },
              child: Text(tr('Plus tard')),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('ramadan-on'),
              onPressed: () => guard(context, () => _setActive(true), success: tr('Mode Ramadan activé')),
              child: Text(tr('Activer le mode Ramadan')),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _endCard(BuildContext context, Profile p) {
    final s = ramadanStatus(widget.date, city: p.city);
    final eidToday = s.daysSinceEnd == 0 && client.occasionOn(widget.date) == null;
    return Card(
      key: const Key('ramadan-end'),
      color: _moon.withValues(alpha: 0.14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.celebration, color: _moon),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('Aïd Moubarak ! Le Ramadan est fini'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Text(tr('Reviens à tes repas et à tes horaires habituels. Le jour de l\'Aïd, ton plan garde de la place au repas de fête.')),
          Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
            if (eidToday)
              TextButton(
                key: const Key('ramadan-eid'),
                onPressed: () => guard(context, () => client.updateDayLog(widget.date, {'occasion': Occasion.aid.name})),
                child: Text(tr('C\'est l\'Aïd aujourd\'hui')),
              ),
            FilledButton(
              key: const Key('ramadan-off'),
              onPressed: () => guard(context, () => _setActive(false), success: tr('Mode normal rétabli')),
              child: Text(tr('Revenir au mode normal')),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _fastingCard(BuildContext context, Profile p, DayContext ctx) {
    final date = widget.date;
    final t = fastingTimes(date, p.city);
    final next = fastingTimes(date.add(const Duration(days: 1)), p.city);
    if (t == null || next == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final status = ramadanStatus(date, city: p.city);
    final workout = client.workoutFor(date);
    final duration = p.weekPlan?.sessionMinutes ?? 60;
    final sessionStart = workout == null ? null : parseMinutes(suggestedTrainingTime(p, ctx, date: date));
    final night = ramadanNight(today: t, nextFajr: next.fajr, sessionStart: sessionStart, sessionMinutes: duration);
    final waterMl = client.targets(date).waterMl;
    final drunk = client.waterDrunk(date);
    final glass = seasonOf(date, city: p.city).glassMl;
    final water = ramadanWater(waterMl, today: t, nextFajr: next.fajr);
    final training = RamadanTraining.parse(p.ramadanTraining);

    // Compte à rebours (aujourd'hui seulement), à l'heure de la ville.
    String? countdown;
    final now = cityWallClock(widget.now ?? DateTime.now(), p.city);
    if (now.year == date.year && now.month == date.month && now.day == date.day) {
      String left(DateTime to) {
        final m = to.difference(now).inMinutes;
        return m >= 60 ? tr('${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}') : tr('$m min');
      }
      if (now.isBefore(t.fajr)) {
        countdown = tr('Shour encore possible : début du jeûne dans ${left(t.fajr)}');
      } else if (now.isBefore(t.maghrib)) {
        countdown = tr('Ftour dans ${left(t.maghrib)}');
      } else {
        countdown = tr('Bon ftour ! Shour avant ${hhmm(next.fajr.subtract(const Duration(minutes: imsakMinutes)))}');
      }
    }

    IconData icon(String k) => switch (k) {
          'ftour' => Icons.restaurant,
          'seance' => Icons.fitness_center,
          'snack' => Icons.apple,
          'coucher' => Icons.bedtime,
          'shour' => Icons.free_breakfast,
          _ => Icons.water_drop,
        };

    return Card(
      key: const Key('ramadan-card'),
      color: _moon.withValues(alpha: 0.12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.nightlight_round, color: _moon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(status.inProgress ? tr('Ramadan · jour ${status.day}') : tr('Jour de jeûne'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(tr('Shour avant ${hhmm(t.fajr)} · Ftour à ${hhmm(t.maghrib)}'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
              ]),
            ),
          ]),
          if (countdown != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(countdown, key: const Key('ramadan-countdown'), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),

          // ---------- Ma nuit ----------
          const SizedBox(height: 12),
          Text(tr('Ma nuit'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final step in night)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 48, child: Text(step.time, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))),
                Icon(icon(step.icon), size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${step.label}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: step.detail, style: TextStyle(color: cs.onSurfaceVariant)),
                  ]), style: const TextStyle(fontSize: 13)),
                ),
              ]),
            ),

          // ---------- Eau de la nuit ----------
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(tr('Eau entre le ftour et le shour'), style: const TextStyle(fontWeight: FontWeight.w800))),
            Text('${(drunk / 1000).toStringAsFixed(1)} / ${(waterMl / 1000).toStringAsFixed(1)} L', style: TextStyle(color: cs.onSurfaceVariant)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: waterMl == 0 ? 0 : (drunk / waterMl).clamp(0, 1).toDouble(), minHeight: 8),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (final w in water)
              Expanded(
                child: Column(children: [
                  Text(tr('${w.glasses(glass)} verres'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(w.label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ]),
              ),
          ]),

          // ---------- Séance ----------
          const SizedBox(height: 12),
          Text(tr('Ma séance pendant le Ramadan'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          SegmentedButton<RamadanTraining>(
            key: const Key('ramadan-training'),
            showSelectedIcon: false,
            segments: [for (final r in RamadanTraining.values) ButtonSegment(value: r, label: Text(r.label))],
            selected: {training},
            onSelectionChanged: (v) => guard(context, () async {
              p.ramadanTraining = v.first.name;
              await client.saveProfile(p);
            }),
          ),
          const SizedBox(height: 4),
          Text(training.hint, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),

          // ---------- Conseils et jour sans jeûne ----------
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('ramadan-tips'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: Text(tr('Conseils du mois'), style: const TextStyle(fontWeight: FontWeight.w700)),
              children: [
                for (final tip in ramadanTips(p))
                  Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $tip'))),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(tr('Horaires estimés pour ${p.city}. Vérifie avec le calendrier officiel.'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('ramadan-not-fasting'),
              icon: const Icon(Icons.no_food_outlined, size: 18),
              // Règles, maladie, voyage : la journée reprend les repas et les horaires habituels.
              onPressed: () => guard(context, () {
                final normal = defaultDayContext(p, date);
                return client.updateDayLog(date, {'context': DayContext(mode: normal.mode, place: ctx.place).toJson()});
              }),
              label: Text(tr('Je ne jeûne pas aujourd\'hui')),
            ),
          ),
        ]),
      ),
    );
  }
}
