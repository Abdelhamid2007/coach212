// Défis : carte de progression (client et coach) et formulaire du coach pour lancer un défi.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../core/challenges.dart';
import '../services/session.dart';
import 'common.dart';

Color challengeColor(ChallengeType t) => switch (t) {
      ChallengeType.steps => stepsColor,
      ChallengeType.water => waterColor,
      ChallengeType.sleep => sleepColor,
      ChallengeType.workouts => accent,
      _ => const Color(0xFF00A88F),
    };

String _short(String iso) => '${iso.substring(8)}/${iso.substring(5, 7)}';

/// Message envoyé dans la conversation quand le coach lance un défi.
String challengeAnnouncement(Challenge c) =>
    tr('🏁 Nouveau défi : ${c.title}\n${c.rule}, du ${_short(c.start)} au ${_short(c.end)}.'
    '${c.note.isEmpty ? '' : '\n« ${c.note} »'}\nTu suis ta progression dans l\'onglet Jour. Courage 💪');

class ChallengeCard extends StatelessWidget {
  const ChallengeCard({super.key, required this.progress, this.onCheckToday, this.onDelete});
  final ChallengeProgress progress;
  /// Défi libre : le client coche sa journée.
  final ValueChanged<bool>? onCheckToday;
  /// Coach : arrêter le défi.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final c = p.challenge;
    final color = p.status == ChallengeStatus.won ? stepsColor : challengeColor(c.type);
    final cs = Theme.of(context).colorScheme;
    final count = c.type == ChallengeType.workouts ? '${p.done} / ${c.goal} séances' : '${p.done} / ${c.goal} jours';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(13)),
              child: Text(p.status == ChallengeStatus.won ? '🏆' : c.type.emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(c.rule, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
            if (onDelete != null) IconButton(tooltip: tr('Arrêter le défi'), icon: const Icon(Icons.close), onPressed: onDelete),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(count, style: const TextStyle(fontWeight: FontWeight.w700))),
                Pill(p.statusLabel, color: color),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: p.ratio, minHeight: 10, color: color, backgroundColor: color.withValues(alpha: 0.15)),
              ),
              if (c.type.daily && c.days <= 31 && p.dayResults.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  for (var i = 0; i < c.days; i++)
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < p.dayResults.length ? (p.dayResults[i] ? color : cs.outlineVariant) : null,
                        border: Border.all(color: i < p.dayResults.length && p.dayResults[i] ? color : cs.outlineVariant),
                      ),
                    ),
                ]),
              ],
              if (c.note.isNotEmpty) ...[const SizedBox(height: 6), Text('« ${c.note} »', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12))],
              if (onCheckToday != null && c.type == ChallengeType.custom && p.status != ChallengeStatus.upcoming && p.status != ChallengeStatus.lost && p.daysLeft >= 0 && !DateTime.now().isAfter(c.endDate.add(const Duration(days: 1))))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: p.todayDone,
                  onChanged: (v) => onCheckToday!(v ?? false),
                  title: Text(tr('Fait aujourd\'hui')),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Section « Défis du coach » dans l'onglet Jour du client.
class ClientChallenges extends StatelessWidget {
  const ClientChallenges({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final shown = visibleChallenges(client.challengeProgressList(now: now), now);
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(tr('Défis de ton coach')),
      for (final p in shown)
        ChallengeCard(
          progress: p,
          onCheckToday: (v) => guard(context, () => client.setChallengeChecked(p.challenge, now, v)),
        ),
    ]);
  }
}

/// Section « Défis » de la fiche client côté coach.
class CoachChallenges extends StatelessWidget {
  const CoachChallenges({super.key, required this.client, required this.clientName});
  final ClientData client;
  final String clientName;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final all = client.challengeProgressList(now: now);
    final shown = visibleChallenges(all, now);
    final won = all.where((p) => p.status == ChallengeStatus.won).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(
        won == 0 ? tr('Défis') : tr('Défis · $won réussi${won > 1 ? 's' : ''}'),
        trailing: TextButton.icon(icon: const Icon(Icons.flag), label: Text(tr('Lancer un défi')), onPressed: () => launchChallenge(context, client, clientName)),
      ),
      if (shown.isEmpty)
        Card(child: ListTile(leading: Text('🏁', style: TextStyle(fontSize: 22)), title: Text(tr('Aucun défi en cours')), subtitle: Text(tr('Un défi de 7 jours (pas, eau, séances…) motive et garde le client actif.')))),
      for (final p in shown)
        ChallengeCard(
          progress: p,
          onDelete: () => guard(context, () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(tr('Arrêter ce défi ?')),
                content: Text(tr('« ${p.challenge.title} » disparaîtra de l\'espace du client.')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Arrêter'))),
                ],
              ),
            );
            if (ok == true) await client.saveChallenges([for (final c in client.challenges) if (c.id != p.challenge.id) c]);
          }, success: null),
        ),
    ]);
  }
}

/// Le coach lance un défi pour ce client, et s'il le veut pour tous ses clients.
Future<void> launchChallenge(BuildContext context, ClientData client, String clientName) async {
  final c = await showDialog<(Challenge, bool)>(context: context, builder: (_) => const ChallengeDialog());
  if (c == null || !context.mounted) return;
  final (challenge, everyone) = c;
  final api = AppScope.of(context).api;
  var count = 1;
  await guard(context, () async {
    await client.saveChallenges([...client.challenges, challenge]);
    await api.sendMessage(client.uid, challengeAnnouncement(challenge));
    if (everyone) {
      for (final other in await api.clients()) {
        final id = other['id'] as String;
        if (id == client.uid) continue;
        final existing = Challenge.listFromPlan(await api.plan(id, 'challenges'));
        await api.savePlan(id, 'challenges', {'items': [for (final e in [...existing, challenge]) e.toJson()]});
        await api.sendMessage(id, challengeAnnouncement(challenge));
        count++;
      }
    }
  });
  if (context.mounted) toast(context, count > 1 ? tr('Défi lancé pour $count clients') : tr('Défi lancé pour $clientName'));
}

class ChallengeDialog extends StatefulWidget {
  const ChallengeDialog({super.key});
  @override
  State<ChallengeDialog> createState() => _ChallengeDialogState();
}

class _ChallengeDialogState extends State<ChallengeDialog> {
  var type = ChallengeType.steps;
  var days = 7;
  var goal = 7;
  var everyone = false;
  var startTomorrow = false;
  final title = TextEditingController(text: tr('7 jours à 10 000 pas'));
  final target = TextEditingController(text: '10000');
  final note = TextEditingController();
  bool titleEdited = false;

  String get _autoTitle => switch (type) {
        ChallengeType.steps => tr('$days jours à ${target.text} pas'),
        ChallengeType.water => tr('$days jours bien hydraté'),
        ChallengeType.sleep => tr('$days nuits de ${target.text} h'),
        ChallengeType.workouts => tr('$goal séances en $days jours'),
        ChallengeType.foodlog => tr('$days jours de journal'),
        ChallengeType.custom => tr('Défi de $days jours'),
      };

  void _refreshTitle() {
    if (!titleEdited) title.text = _autoTitle;
  }

  @override
  Widget build(BuildContext context) {
    final maxGoal = type == ChallengeType.workouts ? days : days;
    if (goal > maxGoal) goal = maxGoal;
    return AlertDialog(
      title: Text(tr('Lancer un défi')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<ChallengeType>(
              key: const Key('challenge-type'),
              initialValue: type,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Type de défi')),
              items: [for (final t in ChallengeType.values) DropdownMenuItem(value: t, child: Text('${t.emoji} ${t.label}', overflow: TextOverflow.ellipsis))],
              onChanged: (t) => setState(() {
                type = t!;
                target.text = type == ChallengeType.sleep ? '7' : type.defaultTarget.round().toString();
                goal = type == ChallengeType.workouts ? (days / 2).ceil() : days;
                _refreshTitle();
              }),
            ),
            const SizedBox(height: 12),
            if (type == ChallengeType.custom)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(tr('Le client coche chaque jour où il a tenu le défi (ex. zéro soda, 10 min d\'étirements).'), style: TextStyle(fontSize: 12)),
              ),
            TextField(
              key: const Key('challenge-title'),
              controller: title,
              decoration: InputDecoration(labelText: tr('Nom du défi')),
              onChanged: (_) => titleEdited = true,
            ),
            if (type.hasTarget) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('challenge-target'),
                controller: target,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('Objectif par jour'), suffixText: type.unit),
                onChanged: (_) => setState(_refreshTitle),
              ),
            ],
            const SizedBox(height: 16),
            Text(tr('Durée')),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final d in const [3, 7, 14, 21, 30])
                ChoiceChip(
                  label: Text('$d jours'),
                  selected: days == d,
                  onSelected: (_) => setState(() {
                    final wasAll = goal == days;
                    days = d;
                    goal = type == ChallengeType.workouts ? (d / 2).ceil() : (wasAll ? d : goal.clamp(1, d));
                    _refreshTitle();
                  }),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: Text(type == ChallengeType.workouts ? tr('Séances demandées : $goal') : tr('Jours réussis demandés : $goal / $days'))),
              IconButton(onPressed: goal > 1 ? () => setState(() { goal--; _refreshTitle(); }) : null, icon: const Icon(Icons.remove_circle_outline)),
              IconButton(onPressed: goal < maxGoal ? () => setState(() { goal++; _refreshTitle(); }) : null, icon: const Icon(Icons.add_circle_outline)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: startTomorrow,
              onChanged: (v) => setState(() => startTomorrow = v),
              title: Text(tr('Commencer demain')),
              subtitle: Text(tr('Sinon le défi commence aujourd\'hui')),
            ),
            TextField(controller: note, maxLines: 2, decoration: InputDecoration(labelText: tr('Mot d\'encouragement (facultatif)'))),
            CheckboxListTile(
              key: const Key('challenge-everyone'),
              contentPadding: EdgeInsets.zero,
              value: everyone,
              onChanged: (v) => setState(() => everyone = v ?? false),
              title: Text(tr('Lancer pour tous mes clients')),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annuler'))),
        FilledButton(
          onPressed: () {
            final now = DateTime.now();
            final start = DateTime(now.year, now.month, now.day + (startTomorrow ? 1 : 0));
            final value = double.tryParse(target.text.replaceAll(' ', '').replaceAll(',', '.')) ?? type.defaultTarget;
            final t = title.text.trim();
            Navigator.pop(context, (
              Challenge(
                id: 'd${now.millisecondsSinceEpoch}',
                title: t.isEmpty ? _autoTitle : t,
                type: type,
                start: isoDate(start),
                days: days,
                target: type.hasTarget ? (value > 0 ? value : type.defaultTarget) : 0,
                goal: goal,
                note: note.text.trim(),
              ),
              everyone,
            ));
          },
          child: Text(tr('Lancer le défi')),
        ),
      ],
    );
  }
}
