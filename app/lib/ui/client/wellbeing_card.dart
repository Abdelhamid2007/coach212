// « Comment te sens-tu aujourd'hui ? » : le client signale fièvre, fatigue…,
// reçoit des recommandations immédiates, et son coach est prévenu.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/wellbeing.dart';
import '../../services/session.dart';
import '../common.dart';
import '../mind/mind_screen.dart';

class WellbeingCard extends StatelessWidget {
  const WellbeingCard({super.key, required this.client, required this.date, this.onMessageCoach});
  final ClientData client;
  final DateTime date;
  final VoidCallback? onMessageCoach;

  Future<void> _save(BuildContext context, Wellbeing w) => guard(context, () async {
        final ctx = client.dayContext(date);
        final notified = await client.reportWellbeing(date, w, urgent: w.urgent);
        if (!context.mounted) return;
        if (w.feelsFine) {
          toast(context, tr('Super, bonne journée ! 💪'));
        } else {
          toast(context, notified ? tr('Ton Coach IA en tient compte. Regarde tes recommandations.') : tr('Recommandations prêtes.'));
          if (w.skipTraining && ctx.training) {
            // La séance prévue n'est pas adaptée : on propose tout de suite le repos.
            await _offerRest(context);
          }
        }
      });

  Future<void> _offerRest(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.hotel, color: sleepColor),
        title: Text(tr('Remplacer ta séance par du repos ?')),
        content: Text(tr('Dans ton état, mieux vaut ne pas t\'entraîner aujourd\'hui. Ta séance sera retirée de ta journée et tes objectifs seront recalculés.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Garder ma séance'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Oui, repos'))),
        ],
      ),
    );
    if (ok == true && context.mounted) await _setRest(context);
  }

  Future<void> _setRest(BuildContext context) => guard(context, () async {
        final ctx = client.dayContext(date);
        ctx.place = TrainingPlace.aucun;
        await client.updateDayLog(date, {'context': ctx.toJson()});
      }, success: tr('Séance remplacée par du repos'));

  Future<void> _edit(BuildContext context) async {
    final w = await showModalBottomSheet<Wellbeing>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WellbeingSheet(initial: client.wellbeing(date), female: client.profile?.sex == Sex.femme),
    );
    if (w != null && context.mounted) await _save(context, w);
  }

  @override
  Widget build(BuildContext context) {
    final w = client.wellbeing(date);
    final cs = Theme.of(context).colorScheme;

    if (w == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconBadge(Icons.favorite, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Comment te sens-tu aujourd\'hui ?'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(tr('Ton programme s\'adapte à ton état du jour.'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () => _save(context, Wellbeing()),
                  child: Text(tr('😀  En forme'), overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _edit(context),
                  child: Text(tr('🤒  Pas en forme'), overflow: TextOverflow.ellipsis),
                ),
              ),
            ]),
          ]),
        ),
      );
    }

    if (w.feelsFine) {
      return Card(
        child: ListTile(
          leading: const IconBadge(Icons.sentiment_very_satisfied, color: stepsColor),
          title: Text(tr('En forme aujourd\'hui 💪')),
          subtitle: Text(tr('Un souci dans la journée ? Signale-le ici.')),
          trailing: TextButton(onPressed: () => _edit(context), child: Text(tr('Modifier'))),
        ),
      );
    }

    final advice = wellbeingAdvice(w, trainingPlanned: client.dayContext(date).training);
    final color = w.urgent ? Colors.redAccent : accent;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: color.withValues(alpha: 0.6), width: 1.4)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(Icons.healing, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Ton état aujourd\'hui'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in Symptom.values)
                    if (w.symptoms.contains(s)) Pill('${s.emoji} ${s.label}', color: color),
                  Pill(w.intensity == Intensity.forte ? tr('Intensité forte') : tr('Intensité légère'), color: cs.onSurfaceVariant),
                ]),
              ]),
            ),
          ]),
          if (w.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('« ${w.note} »', style: TextStyle(fontStyle: FontStyle.italic, color: cs.onSurfaceVariant)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.notifications_active, size: 16, color: stepsColor),
            const SizedBox(width: 6),
            Expanded(child: Text(tr('Ton Coach IA en tient compte et adapte ton programme.'), style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant))),
          ]),
          const Divider(height: 24),
          Text(tr('Mes recommandations'), style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final a in advice) _AdviceTile(a),
          if (w.symptoms.any(const {Symptom.stress, Symptom.malDormi, Symptom.mauxTete, Symptom.fatigue}.contains)) ...[
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('wellbeing-breathe'),
                onPressed: () => openMind(context, suggest: w.symptoms.contains(Symptom.malDormi) ? '478' : (w.symptoms.contains(Symptom.stress) ? 'coherence' : 'calm46')),
                icon: const Icon(Icons.spa_outlined),
                label: Text(tr('Faire un exercice de respiration')),
              ),
            ),
          ],
          if (w.skipTraining && client.dayContext(date).training) ...[
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(onPressed: () => _setRest(context), icon: const Icon(Icons.hotel), label: Text(tr('Passer ma séance en repos'))),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (onMessageCoach != null)
              TextButton.icon(onPressed: onMessageCoach, icon: const Icon(Icons.chat_bubble_outline), label: Text(tr('Écrire à mon coach'))),
            TextButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.edit), label: Text(tr('Modifier'))),
            TextButton.icon(onPressed: () => _save(context, Wellbeing()), icon: const Icon(Icons.check_circle_outline), label: Text(tr('Ça va mieux'))),
          ]),
        ]),
      ),
    );
  }
}

class _AdviceTile extends StatelessWidget {
  const _AdviceTile(this.a);
  final Advice a;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (a.kind) {
      AdviceKind.repos => (Icons.hotel, sleepColor),
      AdviceKind.entrainement => (Icons.fitness_center, accent),
      AdviceKind.nutrition => (Icons.restaurant, stepsColor),
      AdviceKind.hydratation => (Icons.water_drop, waterColor),
      AdviceKind.medecin => (Icons.local_hospital, Colors.redAccent),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBadge(icon, color: color, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(a.text, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      ]),
    );
  }
}

class _WellbeingSheet extends StatefulWidget {
  const _WellbeingSheet({this.initial, required this.female});
  final Wellbeing? initial;
  final bool female;
  @override
  State<_WellbeingSheet> createState() => _WellbeingSheetState();
}

class _WellbeingSheetState extends State<_WellbeingSheet> {
  late final symptoms = {...?widget.initial?.symptoms};
  late Intensity intensity = widget.initial?.intensity ?? Intensity.legere;
  late final note = TextEditingController(text: widget.initial?.note ?? '');

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Qu\'est-ce qui ne va pas ?'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(tr('Coche tout ce qui s\'applique.'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in Symptom.values)
              if (s != Symptom.regles || widget.female)
                FilterChip(
                  label: Text('${s.emoji} ${s.label}'),
                  selected: symptoms.contains(s),
                  onSelected: (v) => setState(() => v ? symptoms.add(s) : symptoms.remove(s)),
                ),
          ]),
          const SizedBox(height: 18),
          Text(tr('Intensité'), style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SegmentedButton<Intensity>(
            segments: [
              ButtonSegment(value: Intensity.legere, label: Text(tr('Léger')), icon: Icon(Icons.sentiment_neutral)),
              ButtonSegment(value: Intensity.forte, label: Text(tr('Fort')), icon: Icon(Icons.sentiment_very_dissatisfied)),
            ],
            selected: {intensity},
            onSelectionChanged: (v) => setState(() => intensity = v.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: note,
            maxLines: 3,
            minLines: 2,
            maxLength: 500,
            decoration: InputDecoration(labelText: tr('Précisions pour ton Coach IA (facultatif)'), hintText: tr('Ex. 38,5 °C depuis hier soir, mal au genou droit…')),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: symptoms.isEmpty
                ? null
                : () => Navigator.pop(context, Wellbeing(symptoms: symptoms, intensity: intensity, note: note.text.trim(), at: DateTime.now())),
            icon: const Icon(Icons.send),
            label: Text(tr('Envoyer et voir mes conseils')),
          ),
        ]),
      ),
    );
  }
}
