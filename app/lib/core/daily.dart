// Journée du client : horaires du jeûne, heure de coucher, rappels, suivi de progression.
import 'package:coach212/l10n/l10n.dart';
import 'dart:math' as math;

import 'models.dart';
import 'ramadan.dart';
import 'schedule.dart';
import 'season.dart';

export 'schedule.dart';

// ---------------- Horaires du jeûne ----------------

class FastingTimes {
  FastingTimes(this.fajr, this.maghrib);
  /// Début du jeûne (fajr) et rupture (maghrib), à l'heure locale de la ville du profil.
  final DateTime fajr;
  final DateTime maghrib;
}

/// Horaires approximatifs selon la convention marocaine (fajr à 19°, maghrib = coucher + 5 min),
/// à l'heure de la ville du profil. À vérifier avec le calendrier officiel du ministère des Habous.
FastingTimes? fastingTimes(DateTime date, String city) {
  final t = prayerTimes(date, city);
  return FastingTimes(t[Prayer.fajr], t[Prayer.maghrib]);
}

// ---------------- Sommeil ----------------

int parseMinutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + (parts.length > 1 ? int.parse(parts[1]) : 0);
}

String formatMinutes(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Heure de coucher pour dormir `sleepHours` avant le réveil (+15 min d'endormissement).
String bedtime(String wakeTime, double sleepHours) =>
    formatMinutes(parseMinutes(wakeTime) - (sleepHours * 60).round() - 15);

// ---------------- Mode du jour ----------------

/// Mode proposé par défaut selon le profil et le jour de la semaine.
DayContext defaultDayContext(Profile p, DateTime date, {bool ramadan = false}) {
  final weekday = date.weekday;
  final isWorkday = weekday <= 5;
  final mode = !isWorkday ? DayMode.repos : (p.officeDays.contains(weekday) ? DayMode.bureau : DayMode.teletravail);
  // Répartition des séances : lundi, mercredi, vendredi… selon le nombre de séances.
  const schedule = {
    1: [3], 2: [1, 4], 3: [1, 3, 5], 4: [1, 2, 4, 5], 5: [1, 2, 3, 5, 6], 6: [1, 2, 3, 4, 5, 6], 7: [1, 2, 3, 4, 5, 6, 7],
  };
  final plan = p.weekPlan;
  final days = plan != null && plan.trainingDays.isNotEmpty ? plan.trainingDays : schedule[p.trainingDaysPerWeek.clamp(1, 7)]!;
  final place = days.contains(weekday)
      ? (p.place == TrainingPlace.aucun ? TrainingPlace.maison : (mode == DayMode.teletravail && p.place == TrainingPlace.salle ? TrainingPlace.salle : p.place))
      : TrainingPlace.aucun;
  final fasting = ramadan && p.fastsRamadan;
  return DayContext(mode: fasting ? DayMode.jeune : mode, place: place, fasting: fasting);
}

/// Créneau de séance du jour d'après le planning de la semaine (null si le client n'a pas de planning
/// ou ne s'entraîne pas ce jour-là). Les jours de jeûne, la séance est placée au plus près de 90 min après le ftour
/// (ou pour finir juste avant le ftour si le client l'a choisi).
SlotResult? plannedSession(Profile p, DateTime date, {bool fasting = false}) {
  final plan = p.weekPlan;
  if (plan == null || !plan.trainingDays.contains(date.weekday)) return null;
  return sessionSlot(p, plan, date, fasting: fasting);
}

/// Créneau de séance pour ce jour selon les plages libres de [plan] (jours d'entraînement ou non).
SlotResult sessionSlot(Profile p, WeekPlan plan, DateTime date, {bool fasting = false}) {
  var preferred = parseMinutes(p.preferredTrainingTime);
  if (fasting) {
    final t = fastingTimes(date, p.city);
    if (t != null) preferred = ramadanSessionStart(RamadanTraining.parse(p.ramadanTraining), t, plan.sessionMinutes);
  }
  return placeSession(
    free: plan.freeOn(date.weekday),
    duration: plan.sessionMinutes,
    busy: plan.avoidPrayers ? prayerBusy(date, p.city) : const [],
    preferred: preferred,
  );
}

/// Prochaine date, à partir de [from] (aujourd'hui par défaut), qui tombe ce jour de la semaine.
DateTime nextWeekday(int weekday, {DateTime? from}) {
  final f = from ?? DateTime.now();
  return DateTime(f.year, f.month, f.day + (weekday - f.weekday + 7) % 7);
}

/// Jours de la semaine où une séance trouve sa place dans les plages libres.
Set<int> daysWithSlot(Profile p, WeekPlan plan, {DateTime? from}) =>
    {for (var d = 1; d <= 7; d++) if (sessionSlot(p, plan, nextWeekday(d, from: from)).slot != null) d};

/// « Lun 18:30, Mer 19:00, Ven 18:30 · prières évitées » (null sans planning).
String? weekPlanSummary(Profile p, {DateTime? from}) {
  final plan = p.weekPlan;
  if (plan == null || plan.trainingDays.isEmpty) return null;
  final days = plan.trainingDays.toList()..sort();
  final parts = [
    for (final d in days)
      '${weekdayShort[d - 1]} ${switch (sessionSlot(p, plan, nextWeekday(d, from: from)).slot) { final s? => formatMinutes(s.start), null => '?' }}',
  ];
  return tr('${parts.join(', ')} · ${plan.sessionMinutes} min${plan.avoidPrayers ? ' · hors prières' : ''}');
}

/// Heure de séance conseillée : le créneau du planning s'il y en a un, sinon selon le mode du jour.
String suggestedTrainingTime(Profile p, DayContext day, {DateTime? date}) {
  if (date != null) {
    final slot = plannedSession(p, date, fasting: day.fasting)?.slot;
    if (slot != null) return formatMinutes(slot.start);
  }
  if (day.fasting && date != null) {
    final t = fastingTimes(date, p.city);
    if (t != null) {
      // Séance 90 min après le ftour, ou finie 10 min avant le ftour (choix du client).
      return formatMinutes(ramadanSessionStart(RamadanTraining.parse(p.ramadanTraining), t, p.weekPlan?.sessionMinutes ?? 60));
    }
  }
  return switch (day.mode) {
    DayMode.bureau => formatMinutes(parseMinutes(p.workEnd) + 60),
    DayMode.teletravail => formatMinutes(parseMinutes(p.workEnd) + 15),
    _ => p.preferredTrainingTime,
  };
}

// ---------------- Rappels ----------------

class Reminder {
  Reminder(this.time, this.title, this.body, this.kind);
  final String time; // HH:mm
  final String title;
  final String body;
  final String kind; // eau, seance, coucher, pesee, bilan
}

/// Heure du rappel de bilan du vendredi (10 h).
const bilanMinutes = 10 * 60;

/// [drunkMl] : eau déjà bue ce jour-là. [fromMinutes] : minute (depuis 0 h du jour, au-delà de 1440 après minuit)
/// à partir de laquelle placer les rappels d'eau ; le reste à boire est réparti sur les heures qui restent.
/// [nextDayFasting] : le lendemain est un jour de jeûne (rappel du shour cette nuit), par défaut comme ce jour.
List<Reminder> remindersForDay(Profile p, DayContext day, int waterMl,
    {DateTime? date, bool includeWeighIn = true, int drunkMl = 0, int? fromMinutes, bool? nextDayFasting}) {
  final out = <Reminder>[];
  final wake = parseMinutes(p.wakeTime);
  final bed = parseMinutes(bedtime(p.wakeTime, p.sleepHours));
  var start = wake + 30;
  var end = (bed < wake ? bed + 1440 : bed) - 60;

  if (day.fasting && date != null) {
    final t = fastingTimes(date, p.city);
    if (t != null) {
      // Pendant le jeûne : rappels uniquement entre ftour et shour.
      start = t.maghrib.hour * 60 + t.maghrib.minute + 15;
      end = t.fajr.hour * 60 + t.fajr.minute + 1440 - 30;
      end = math.min(end, (bed < wake ? bed + 1440 : bed) + 0);
    }
  }
  out.addAll(waterReminders(waterMl, start: start, end: end, drunkMl: drunkMl, fromMinutes: fromMinutes,
      season: date == null ? null : seasonOf(date, city: p.city)));
  if (day.training) {
    final slot = date == null ? null : plannedSession(p, date, fasting: day.fasting)?.slot;
    final t = slot?.start ?? parseMinutes(suggestedTrainingTime(p, day, date: date));
    final end = slot?.end ?? t + 90;
    out.add(Reminder(formatMinutes(t - 60), tr('Séance dans 1 h 🏋️'),
        slot == null ? tr('Séance ${day.place.label.toLowerCase()} prévue à ${formatMinutes(t)}') : tr('Séance ${day.place.label.toLowerCase()} de ${formatMinutes(t)} à ${formatMinutes(end)}'), 'seance'));
    out.add(Reminder(formatMinutes(end + 60), tr('Séance faite ?'), tr('Coche ta séance dans l\'app pour ton coach'), 'seance'));
  }
  if (date != null) out.addAll(ramadanReminders(p, date, fasting: day.fasting, nextDayFasting: nextDayFasting ?? day.fasting));
  if (includeWeighIn && !day.fasting) {
    out.add(Reminder(formatMinutes(wake + 10), tr('Pesée du matin ⚖️'), tr('À jeun, après être passé aux toilettes'), 'pesee'));
  }
  if (date?.weekday == p.checkinDay) {
    // Bilan de la semaine, le jour choisi (vendredi par défaut), vers 10 h (une heure après le réveil pour les lève-tard).
    out.add(Reminder(formatMinutes(math.max(bilanMinutes, wake + 60)), tr('Bilan de la semaine 📸'),
        tr('Poids, tour de taille et ressenti en 1 minute : ton Coach IA ajuste ton plan.'), 'bilan'));
  }
  out.add(Reminder(formatMinutes(parseMinutes(bedtime(p.wakeTime, p.sleepHours)) - 30), tr('Prépare-toi à dormir 😴'),
      tr('Couche-toi à ${bedtime(p.wakeTime, p.sleepHours)} pour ${p.sleepHours} h de sommeil'), 'coucher'));
  out.sort((a, b) => a.time.compareTo(b.time));
  return out;
}

/// Rappels du Ramadan : ftour dans 20 min (jour de jeûne) et réveil du shour 50 min avant le fajr
/// (veille d'un jour de jeûne, y compris la veille du premier jour).
List<Reminder> ramadanReminders(Profile p, DateTime date, {required bool fasting, required bool nextDayFasting}) {
  final out = <Reminder>[];
  final t = fastingTimes(date, p.city);
  if (fasting && t != null) {
    out.add(Reminder(formatMinutes(t.maghrib.hour * 60 + t.maghrib.minute - 20), tr('Ftour dans 20 min 🌙'),
        tr('Ftour à ${formatMinutes(t.maghrib.hour * 60 + t.maghrib.minute)} : dattes et eau d\'abord, puis la soupe.'), 'ramadan'));
  }
  final next = fastingTimes(date.add(const Duration(days: 1)), p.city);
  if (nextDayFasting && next != null) {
    final fajr = next.fajr.hour * 60 + next.fajr.minute;
    out.add(Reminder(formatMinutes(fajr - 50), tr('Shour 🌙'),
        tr('Mange et bois avant ${formatMinutes(fajr - imsakMinutes)} : protéines, avoine ou pain complet, dattes et 2 verres d\'eau.'), 'ramadan'));
  }
  return out;
}

/// Rappels d'eau entre [start] et [end] (minutes depuis 0 h du jour).
/// Un verre par rappel ([Season.glassMl] : 200 ml en été, 300 ml en hiver, 250 ml sinon).
/// Ce qui est déjà bu est retiré : le reste est réparti entre [fromMinutes] (ou le réveil) et le soir,
/// avec au moins 30 min entre deux rappels (plusieurs verres par rappel s'il reste beaucoup à boire).
/// Objectif atteint : aucun rappel.
List<Reminder> waterReminders(int waterMl, {required int start, required int end, int drunkMl = 0, int? fromMinutes, Season? season}) {
  final remaining = waterMl - drunkMl;
  if (remaining <= 0) return const [];
  final from = fromMinutes == null ? start : math.max(start, fromMinutes);
  if (from > end) return const [];
  final glass = season?.glassMl ?? 250;
  final fresh = drunkMl <= 0 && fromMinutes == null;
  final room = (end - from) ~/ 30 + 1; // un rappel toutes les 30 min au plus
  final maxCount = math.min(room, season == Season.ete ? 20 : 16);
  final count = math.min((remaining / glass).ceil(), maxCount).clamp(fresh ? math.min(4, maxCount) : 1, 20);
  final glasses = (remaining / glass / count).ceil();
  final step = count == 1 ? 0.0 : (end - from) / (count - 1);
  final goal = (waterMl / 1000).toStringAsFixed(1);
  final left = (remaining / 1000).toStringAsFixed(1);
  final title = glasses <= 1 ? tr('Bois un verre d\'eau 💧') : tr('Bois $glasses verres d\'eau 💧');
  final body = drunkMl <= 0 ? tr('Objectif du jour : $goal L') : tr('Encore $left L pour atteindre $goal L');
  return [for (var i = 0; i < count; i++) Reminder(formatMinutes((from + step * i).round()), title, body, 'eau')];
}

/// Un rappel placé à une date et heure précises.
class TimedReminder {
  TimedReminder(this.at, this.reminder);
  final DateTime at;
  final Reminder reminder;
}

/// Place les rappels de plusieurs jours sur le calendrier, à partir de [now].
/// Les heures avant le réveil (shour, coucher après minuit) tombent le lendemain matin.
/// Les rappels passés, ceux des types coupés et l'eau d'un jour où l'objectif est atteint sont retirés.
List<TimedReminder> timedReminders(
  List<(DateTime day, List<Reminder> reminders)> days, {
  required DateTime now,
  required String wakeTime,
  Set<String> disabledKinds = const {},
  Set<DateTime> waterDoneDays = const {},
  String? city,
}) {
  final wake = parseMinutes(wakeTime);
  final out = <TimedReminder>[];
  final seen = <String>{};
  for (final (day, reminders) in days) {
    final base = DateTime(day.year, day.month, day.day);
    final waterDone = waterDoneDays.any((d) => d.year == base.year && d.month == base.month && d.day == base.day);
    for (final r in reminders) {
      if (disabledKinds.contains(r.kind)) continue;
      if (r.kind == 'eau' && waterDone) continue;
      final minutes = parseMinutes(r.time);
      final wall = minutes + (minutes < wake ? 1440 : 0);
      // Heures du client = heures de sa ville (fuseau du profil), même si le téléphone est réglé autrement.
      final at = city == null ? DateTime(base.year, base.month, base.day, wall ~/ 60, wall % 60) : cityInstant(base, wall, city);
      if (!at.isAfter(now)) continue;
      if (!seen.add('${at.toIso8601String()}|${r.kind}')) continue;
      out.add(TimedReminder(at, r));
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

// ---------------- Progression ----------------

class WeightPoint {
  WeightPoint(this.date, this.kg);
  final DateTime date;
  final double kg;
}

/// Moyenne mobile sur 7 jours (lisse les variations d'eau).
List<WeightPoint> movingAverage(List<WeightPoint> points, {int days = 7}) {
  final sorted = [...points]..sort((a, b) => a.date.compareTo(b.date));
  return [
    for (final p in sorted)
      () {
        final window = sorted.where((q) => !q.date.isAfter(p.date) && p.date.difference(q.date).inDays < days).toList();
        return WeightPoint(p.date, window.map((e) => e.kg).reduce((a, b) => a + b) / window.length);
      }(),
  ];
}

/// Pente en kg/semaine (régression linéaire).
double? weeklyRate(List<WeightPoint> points) {
  if (points.length < 3) return null;
  final t0 = points.first.date;
  final xs = points.map((p) => p.date.difference(t0).inHours / 24.0).toList();
  final ys = points.map((p) => p.kg).toList();
  final n = xs.length;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = ys.reduce((a, b) => a + b) / n;
  var num = 0.0, den = 0.0;
  for (var i = 0; i < n; i++) {
    num += (xs[i] - mx) * (ys[i] - my);
    den += (xs[i] - mx) * (xs[i] - mx);
  }
  if (den == 0) return null;
  return num / den * 7;
}

class CalorieAdjustment {
  CalorieAdjustment(this.deltaKcal, this.reason);
  final int deltaKcal;
  final String reason;
}

/// Ajustement automatique des calories selon la tendance des 14 à 21 derniers jours.
CalorieAdjustment? adaptiveAdjustment(Goal goal, List<WeightPoint> points, int currentKcal) {
  final now = points.isEmpty ? DateTime.now() : points.map((p) => p.date).reduce((a, b) => a.isAfter(b) ? a : b);
  final recent = points.where((p) => now.difference(p.date).inDays <= 21).toList()..sort((a, b) => a.date.compareTo(b.date));
  if (recent.length < 6 || recent.last.date.difference(recent.first.date).inDays < 13) return null;
  final rate = weeklyRate(movingAverage(recent));
  if (rate == null) return null;
  final weight = recent.last.kg;
  final pct = rate / weight * 100; // % du poids par semaine
  final step = (currentKcal * 0.05 / 10).round() * 10;
  switch (goal) {
    case Goal.perteGras || Goal.seche || Goal.recomposition:
      if (goal != Goal.recomposition && pct > -0.25) {
        return CalorieAdjustment(-step, tr('Plateau : ${rate.toStringAsFixed(2)} kg/sem. sur 2-3 semaines. Baisse de $step kcal.'));
      }
      if (pct < -1.0) {
        return CalorieAdjustment(step, tr('Perte trop rapide (${rate.toStringAsFixed(2)} kg/sem.). Hausse de $step kcal pour protéger le muscle.'));
      }
    case Goal.priseMuscle || Goal.prisePoids:
      if (pct < 0.1) return CalorieAdjustment(step, tr('Pas de prise de poids (${rate.toStringAsFixed(2)} kg/sem.). Hausse de $step kcal.'));
      if (pct > 0.5) return CalorieAdjustment(-step, tr('Prise trop rapide (${rate.toStringAsFixed(2)} kg/sem.). Baisse de $step kcal.'));
    case Goal.maintien || Goal.sante || Goal.force || Goal.endurance || Goal.reprise:
      if (pct.abs() > 0.4) {
        return CalorieAdjustment(rate > 0 ? -step : step, tr('Poids qui dérive (${rate.toStringAsFixed(2)} kg/sem.). Ajustement de $step kcal.'));
      }
  }
  return null;
}

/// Date estimée d'atteinte du poids cible, ou null si la tendance ne va pas dans le bon sens.
/// Régression linéaire sur les 28 derniers jours.
DateTime? predictGoalDate(List<WeightPoint> points, double targetKg) {
  final recent = [...points]..sort((a, b) => a.date.compareTo(b.date));
  if (recent.isEmpty) return null;
  final last28 = recent.where((p) => recent.last.date.difference(p.date).inDays <= 28).toList();
  final rate = weeklyRate(last28);
  if (rate == null || rate == 0) return null;
  // Valeur de la droite de tendance au dernier jour.
  final n = last28.length;
  final t0 = last28.first.date;
  final xs = last28.map((p) => p.date.difference(t0).inHours / 24.0).toList();
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = last28.map((p) => p.kg).reduce((a, b) => a + b) / n;
  final current = my + rate / 7 * (xs.last - mx);
  final weeks = (targetKg - current) / rate;
  if (weeks <= 0 || weeks > 156) return null;
  return recent.last.date.add(Duration(days: (weeks * 7).round()));
}

/// Nombre de jours consécutifs (jusqu'à aujourd'hui ou hier) avec un journal rempli.
int streak(Set<String> loggedDates, DateTime today) {
  var d = DateTime(today.year, today.month, today.day);
  if (!loggedDates.contains(isoDate(d))) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (loggedDates.contains(isoDate(d))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// Score de régularité (0-100) sur les 7 derniers jours.
int adherenceScore({required int daysLogged, required int sessionsDone, required int sessionsPlanned, required int waterDaysOk, required int stepsDaysOk}) {
  final log = daysLogged / 7;
  final train = sessionsPlanned == 0 ? 1.0 : (sessionsDone / sessionsPlanned).clamp(0.0, 1.0);
  final water = waterDaysOk / 7;
  final steps = stepsDaysOk / 7;
  return ((log * 0.35 + train * 0.35 + water * 0.15 + steps * 0.15) * 100).round();
}

class Achievement {
  const Achievement(this.id, this.label, this.emoji);
  final String id, label, emoji;
}

List<Achievement> earnedBadges({required int streakDays, required int totalSessions, required double kgChange, required int checkins, int challengesWon = 0, int records = 0, int fullWeeks = 0, double waistChange = 0}) => [
      if (streakDays >= 3) Achievement('streak3', tr('3 jours d\'affilée'), '🔥'),
      if (streakDays >= 7) Achievement('streak7', tr('Une semaine complète'), '🏅'),
      if (streakDays >= 30) Achievement('streak30', tr('30 jours de suite'), '🏆'),
      if (totalSessions >= 1) Achievement('first', tr('Première séance'), '💪'),
      if (totalSessions >= 10) Achievement('s10', tr('10 séances'), '💥'),
      if (totalSessions >= 25) Achievement('s25', tr('25 séances'), '⚡'),
      if (totalSessions >= 50) Achievement('s50', tr('50 séances'), '🚀'),
      if (records >= 1) Achievement('pr1', tr('Premier record'), '🏋️'),
      if (records >= 10) Achievement('pr10', tr('10 records battus'), '🏆'),
      if (fullWeeks >= 4) Achievement('w4', tr('4 semaines sans rater une séance'), '📅'),
      if (waistChange <= -3) Achievement('waist3', tr('-3 cm de tour de taille'), '📏'),
      if (kgChange.abs() >= 2) Achievement('kg2', tr('2 kg de changement'), '📉'),
      if (kgChange.abs() >= 5) Achievement('kg5', tr('5 kg de changement'), '🎯'),
      if (kgChange.abs() >= 10) Achievement('kg10', tr('10 kg de changement'), '🌟'),
      if (checkins >= 4) Achievement('ck4', tr('4 bilans envoyés'), '📝'),
      if (challengesWon >= 1) Achievement('defi1', tr('Premier défi réussi'), '🏁'),
      if (challengesWon >= 5) Achievement('defi5', tr('5 défis réussis'), '🥇'),
    ];
