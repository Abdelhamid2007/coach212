// Semaine réussie : « Bravo, tu as fait du bon boulot » avec ce que le client a fait, puis au clic
// sur OK le pop-up « Invite tes amis » avec son code promo. Une fois par semaine au plus.
import 'package:coach212/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/week_bravo.dart';
import '../../core/weekly_review.dart';
import '../../services/session.dart';
import '../coach/weekly_review_card.dart' show reviewDays;
import '../common.dart';
import 'share_card.dart';

/// Résumé de la dernière semaine complète (lundi → dimanche) du client.
WeeklyReview lastWeekReview(ClientData client, DateTime now) {
  final week = lastFullWeek(now);
  return buildWeeklyReview(
    end: week.end,
    goal: client.profile!.goal,
    weights: client.weightPoints,
    measurements: client.measurements,
    days: reviewDays(client, week.end),
    checkin: const {},
  );
}

/// À l'ouverture de l'app : Bravo si la semaine passée est réussie et pas encore félicitée,
/// puis l'invitation à parrainer ses amis. Rien sinon.
Future<void> maybeShowWeekBravo(BuildContext context, ClientData client, {DateTime? now}) async {
  if (client.profile == null) return;
  final n = now ?? DateTime.now();
  final SharedPreferences prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {
    return;
  }
  if (!weekBravoDue(prefs.getString(weekBravoPrefKey), n)) return;
  final review = lastWeekReview(client, n);
  if (!weekWorthBravo(review) || !context.mounted) return;
  await prefs.setString(weekBravoPrefKey, weekBravoKey(n));
  if (!context.mounted) return;
  final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => WeekBravoDialog(review: review));
  if (ok != true || !context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => InviteFriendsDialog(client: client));
}

class WeekBravoDialog extends StatelessWidget {
  const WeekBravoDialog({super.key, required this.review});
  final WeeklyReview review;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final from = frDate(review.start, weekday: false), to = frDate(review.end, weekday: false);
    return AlertDialog(
      key: const Key('week-bravo'),
      title: Column(children: [
        const Text('🎉', style: TextStyle(fontSize: 44)),
        const SizedBox(height: 6),
        Text(tr('Bravo, tu as fait du bon boulot !'), textAlign: TextAlign.center, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      ]),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Ta semaine du $from au $to :'), style: t.titleSmall),
            const SizedBox(height: 8),
            for (final p in review.positives.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.check_circle, color: mint, size: 18)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(p)),
                ]),
              ),
            const SizedBox(height: 10),
            Text(tr('Régularité : ${review.score}/100. Continue comme ça 💪'), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('OK')))],
    );
  }
}
