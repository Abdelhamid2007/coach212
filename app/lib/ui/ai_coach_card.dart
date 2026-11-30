// Carte « Coach IA » : dernier bilan analysé (cibles, charges, % de masse grasse estimé, photos),
// sa raison, l'historique, l'accord du client pour ses photos, et pour le coach le choix d'activer l'IA.
import 'package:coach212/l10n/l10n.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/ai_coach.dart';
import '../services/session.dart';
import 'client/progress_tab.dart' show askAiPhotoConsent;
import 'common.dart';

const aiColor = Color(0xFF7B61FF);

class AiCoachCard extends StatefulWidget {
  const AiCoachCard({super.key, required this.client, this.coachView = false, this.onPlanChanged});
  final ClientData client;
  final bool coachView;
  /// Appelé quand les cibles du client ont changé (ajustement appliqué ou annulé).
  final VoidCallback? onPlanChanged;
  @override
  State<AiCoachCard> createState() => _AiCoachCardState();
}

class _AiCoachCardState extends State<AiCoachCard> {
  AiCoachState? state;
  String? error;
  bool busy = false;
  bool showAll = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    widget.client.aiRuns.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.client.aiRuns.removeListener(_load);
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await widget.client.api.aiCoach(widget.client.uid);
      if (!mounted) return;
      final wasRunning = state?.running ?? false;
      setState(() => (state = s, error = null));
      // Analyse en arrière-plan : on recharge toutes les 5 s jusqu'au résultat.
      _poll?.cancel();
      if (s.running) _poll = Timer(const Duration(seconds: 5), _load);
      if (wasRunning && !s.running && s.history.firstOrNull?.status == AiStatus.applied) await _planChanged();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _planChanged() async {
    await widget.client.load();
    widget.onPlanChanged?.call();
  }

  Future<void> _act(Future<void> Function() action, {String? success}) async {
    setState(() => busy = true);
    await guard(context, () async {
      await action();
      await _load();
    }, success: success);
    if (mounted) setState(() => busy = false);
  }

  Future<void> _run() => _act(() async {
        final a = await widget.client.api.runAiCoach(widget.client.uid);
        // Les nouvelles cibles et charges sont dans le plan : on recharge les données du client.
        if (a.status == AiStatus.applied) await _planChanged();
      }, success: tr('Analyse lancée'));

  Future<void> _setConsent(bool v) async {
    if (v) {
      final ok = await askAiPhotoConsent(context);
      if (ok != true) return;
    }
    await _act(() => widget.client.api.setAiPhotoConsent(widget.client.uid, v), success: v ? tr('Analyse des photos activée') : tr('Tes photos ne seront plus envoyées à l\'IA'));
  }

  Future<void> _checkKey() async {
    setState(() => busy = true);
    String msg;
    try {
      final problem = await widget.client.api.aiCheck();
      msg = problem ?? tr('La clé fonctionne : l\'IA répond.');
    } catch (e) {
      msg = tr('Test impossible : $e');
    }
    if (!mounted) return;
    setState(() => busy = false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Test de la clé')),
        content: Text(msg),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _revert(AiAdjustment a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Annuler cet ajustement ?')),
        content: Text(tr('Les cibles et charges d\'avant sont remises :\n${[...aiChanges(a.after, a.before), ...a.loadChanges].join('\n')}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Non'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Annuler l\'ajustement'))),
        ],
      ),
    );
    if (ok != true) return;
    await _act(() async {
      await widget.client.api.revertAiAdjustment(widget.client.uid, a.id);
      await _planChanged();
    }, success: tr('Cibles d\'avant remises'));
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final coach = widget.coachView;
    if (s == null) {
      if (!coach) return const SizedBox.shrink();
      return Card(child: ListTile(leading: const IconBadge(Icons.auto_awesome, color: aiColor), title: Text(tr('Coach IA')), subtitle: Text(error == null ? tr('Chargement…') : tr('Indisponible pour l\'instant'))));
    }
    // Côté client, la carte n'apparaît que s'il est suivi par l'IA.
    if (!coach && !s.active) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final canDecide = coach || !s.hasHumanCoach;
    final visible = s.history.where((h) => coach || h.status != AiStatus.error).toList();
    final latest = visible.firstOrNull;
    final older = visible.skip(1).toList();
    final trend = s.bodyFatTrend;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBadge(Icons.auto_awesome, color: aiColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(coach ? tr('Coach IA') : tr('Mon coach IA'), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(
                  !s.active
                      ? tr('Désactivé pour ce client')
                      : s.nextRunAt == null
                          ? tr('Bilan chaque vendredi : nutrition et charges ajustées selon tes résultats')
                          : tr('Prochain bilan le ${frDate(s.nextRunAt!, weekday: false)} vers 10 h'),
                  style: t.bodySmall,
                ),
              ]),
            ),
          ]),
          if (coach && s.hasHumanCoach)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Ajuster le plan automatiquement chaque semaine')),
              subtitle: Text(tr('Calories, protéines, lipides, glucides et repas, avec garde-fous santé. Tu peux annuler chaque changement.')),
              value: s.mode == 'auto',
              onChanged: busy ? null : (v) => _act(() => widget.client.api.setAiCoachMode(widget.client.uid, v), success: v ? tr('Coach IA activé') : tr('Coach IA désactivé')),
            ),
          if (s.active && !coach)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Analyse de mes photos par l\'IA')),
              subtitle: Text(tr('Comparaison semaine après semaine et % de masse grasse estimé (approximatif).')),
              value: s.photoConsent == true,
              onChanged: busy ? null : _setConsent,
            ),
          if (s.active && coach)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                switch (s.photoConsent) {
                  true => tr('Photos : le client accepte leur analyse par l\'IA.'),
                  false => tr('Photos : le client a refusé leur analyse (pas d\'estimation de masse grasse).'),
                  null => tr('Photos : accord demandé au client à son prochain bilan.'),
                },
                style: t.bodySmall,
              ),
            ),
          if (trend.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                tr('Masse grasse estimée sur photos : ${trend.map((e) => '${e.$2.toStringAsFixed(e.$2 == e.$2.roundToDouble() ? 0 : 1)} %').take(4).toList().reversed.join(' → ')}'
                '\nEstimation visuelle approximative (±3 à 5 points) : regarde surtout la tendance.'),
                style: t.bodySmall,
              ),
            ),
          if (!s.configured)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                coach ? tr('La clé de l\'API Anthropic n\'est pas encore branchée sur le serveur : aucune analyse ne sera faite.') : tr('Bientôt disponible.'),
                style: t.bodySmall?.copyWith(color: Colors.orange.shade800),
              ),
            ),
          if (latest != null) ...[
            const SizedBox(height: 10),
            _Entry(a: latest, coachView: coach, highlight: true),
          ] else if (s.active)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                  tr('Aucune analyse pour l\'instant. ${coach ? 'Elle se fera au bilan du vendredi du client (rattrapage le dimanche).' : 'Pèse-toi 2 à 3 matins par semaine, note tes repas et tes séances, puis fais ton bilan le vendredi : l\'IA ajustera ton plan et tes charges.'}'),
                  style: t.bodySmall),
            ),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (canDecide && s.active && s.configured)
              FilledButton.tonalIcon(
                onPressed: busy || s.running ? null : _run,
                icon: busy || s.running ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                label: Text(busy || s.running ? tr('Analyse en cours…') : coach ? tr('Analyser maintenant') : tr('Analyser ma semaine')),
              ),
            if (coach && s.configured) TextButton.icon(onPressed: busy ? null : _checkKey, icon: const Icon(Icons.key), label: Text(tr('Tester la clé'))),
            if (canDecide && s.lastApplied != null && s.lastApplied == latest)
              TextButton.icon(onPressed: busy ? null : () => _revert(latest!), icon: const Icon(Icons.undo), label: Text(tr('Annuler ce changement'))),
            if (older.isNotEmpty)
              TextButton(onPressed: () => setState(() => showAll = !showAll), child: Text(showAll ? tr('Masquer l\'historique') : tr('Historique (${older.length})'))),
          ]),
          if (showAll)
            for (final a in older) ...[const Divider(height: 20), _Entry(a: a, coachView: coach)],
        ]),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({required this.a, required this.coachView, this.highlight = false});
  final AiAdjustment a;
  final bool coachView;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = switch (a.status) {
      AiStatus.pending => aiColor,
      AiStatus.applied => aiColor,
      AiStatus.kept => stepsColor,
      AiStatus.reverted => Colors.grey,
      AiStatus.skipped => Colors.orange,
      AiStatus.error => Colors.red,
    };
    final changes = [...a.changes, ...a.loadChanges];
    final ev = a.assessment;
    // Le client lit le message qui lui est adressé ; le coach voit aussi la raison technique.
    final text = !coachView && (a.message ?? '').isNotEmpty ? a.message! : a.reason;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Pill(a.status.label, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text('${frDate(a.createdAt)}${a.trigger == 'manual' ? ' · à la demande' : ''}', style: t.bodySmall)),
      ]),
      if (changes.isNotEmpty) ...[
        const SizedBox(height: 6),
        for (final c in changes) Text('• $c', style: t.bodyMedium?.copyWith(fontWeight: highlight ? FontWeight.w700 : null)),
      ],
      const SizedBox(height: 6),
      Text(text, style: t.bodyMedium),
      if (ev?.bodyFatLabel != null) ...[
        const SizedBox(height: 6),
        Text(tr('Masse grasse estimée sur photos : ${ev!.bodyFatLabel}'), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        Text(tr('Estimation visuelle approximative, utile surtout pour la tendance.'), style: t.bodySmall),
      ],
      if ((ev?.photoComparison ?? '').isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(tr('Photos : ${ev!.photoComparison}'), style: t.bodySmall),
      ],
      if ((ev?.trainingSummary ?? '').isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(tr('Entraînement : ${ev!.trainingSummary}'), style: t.bodySmall),
      ],
      if (coachView && (a.message ?? '').isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(tr('Message au client : ${a.message}'), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
      ],
      if (a.guards.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(tr('Garde-fous : ${a.guards.join(' · ')}'), style: t.bodySmall?.copyWith(color: Colors.orange.shade800)),
      ],
    ]);
  }
}
