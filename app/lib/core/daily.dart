// Journée du client : horaires du jeûne, heure de coucher, rappels, suivi de progression.
import 'package:coach212/l10n/l10n.dart';
import 'dart:math' as math;

import 'models.dart';

// ---------------- Villes du Maroc et horaires du jeûne ----------------

const moroccanCities = <String, (double lat, double lon)>{
  'Casablanca': (33.5731, -7.5898),
  'Rabat': (34.0209, -6.8416),
  'Marrakech': (31.6295, -7.9811),
  'Fès': (34.0181, -5.0078),
  'Tanger': (35.7595, -5.8340),
  'Agadir': (30.4278, -9.5981),
  'Meknès': (33.8935, -5.5473),
  'Oujda': (34.6814, -1.9086),
  'Kénitra': (34.2610, -6.5802),
  'Tétouan': (35.5889, -5.3626),
  'El Jadida': (33.2316, -8.5007),
  'Safi': (32.2994, -9.2372),
  'Béni Mellal': (32.3373, -6.3498),
  'Nador': (35.1681, -2.9335),
  'Laâyoune': (27.1253, -13.1625),
  'Dakhla': (23.6848, -15.9580),
  'Errachidia': (31.9314, -4.4288),
  'Ouarzazate': (30.9189, -6.8934),
};

/// Heure (UTC) à laquelle le soleil passe à `angle` degrés sous l'horizon.
/// morning = true pour l'aube. Algorithme NOAA simplifié (précision ~1-2 min).
DateTime? _sunAngleTimeUtc(DateTime date, double lat, double lon, double angle, {required bool morning}) {
  final n = DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(date.year, 1, 1)).inDays + 1;
  final gamma = 2 * math.pi / 365 * (n - 1);
  final eqTime = 229.18 *
      (0.000075 + 0.001868 * math.cos(gamma) - 0.032077 * math.sin(gamma) - 0.014615 * math.cos(2 * gamma) - 0.040849 * math.sin(2 * gamma));
  final decl = 0.006918 - 0.399912 * math.cos(gamma) + 0.070257 * math.sin(gamma) - 0.006758 * math.cos(2 * gamma) +
      0.000907 * math.sin(2 * gamma) - 0.002697 * math.cos(3 * gamma) + 0.00148 * math.sin(3 * gamma);
  final latR = lat * math.pi / 180;
  final zenith = (90 + angle) * math.pi / 180;
  final cosHa = (math.cos(zenith) / (math.cos(latR) * math.cos(decl))) - math.tan(latR) * math.tan(decl);
  if (cosHa < -1 || cosHa > 1) return null;
  final ha = math.acos(cosHa) * 180 / math.pi;
  final minutes = 720 - 4 * (lon + (morning ? ha : -ha)) - eqTime;
  return DateTime.utc(date.year, date.month, date.day).add(Duration(seconds: (minutes * 60).round()));
}

class FastingTimes {
  FastingTimes(this.fajr, this.maghrib);
  /// Début du jeûne (fajr) et rupture (maghrib), en heure locale de l'appareil.
  final DateTime fajr;
  final DateTime maghrib;
}

/// Horaires approximatifs selon la convention marocaine (fajr à 19°, maghrib = coucher + 5 min).
/// À vérifier avec le calendrier officiel du ministère des Habous.
FastingTimes? fastingTimes(DateTime date, String city) {
  final c = moroccanCities[city] ?? moroccanCities['Casablanca']!;
  final fajr = _sunAngleTimeUtc(date, c.$1, c.$2, 19, morning: true);
  final sunset = _sunAngleTimeUtc(date, c.$1, c.$2, 0.833, morning: false);
  if (fajr == null || sunset == null) return null;
  return FastingTimes(fajr.toLocal(), sunset.add(const Duration(minutes: 5)).toLocal());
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
  final days = schedule[p.trainingDaysPerWeek.clamp(1, 7)]!;
  final place = days.contains(weekday)
      ? (p.place == TrainingPlace.aucun ? TrainingPlace.maison : (mode == DayMode.teletravail && p.place == TrainingPlace.salle ? TrainingPlace.salle : p.place))
      : TrainingPlace.aucun;
  final fasting = ramadan && p.fastsRamadan;
  return DayContext(mode: fasting ? DayMode.jeune : mode, place: place, fasting: fasting);
}

/// Heure de séance conseillée selon le mode du jour.
String suggestedTrainingTime(Profile p, DayContext day, {DateTime? date}) {
  if (day.fasting && date != null) {
    final t = fastingTimes(date, p.city);
    if (t != null) {
      // Séance légère 60 min avant le ftour, ou 90 min après le ftour.
      final after = t.maghrib.add(const Duration(minutes: 90));
      return formatMinutes(after.hour * 60 + after.minute);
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

List<Reminder> remindersForDay(Profile p, DayContext day, int waterMl, {DateTime? date, bool includeWeighIn = true}) {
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
  // Un verre (~250 ml) par rappel.
  final count = (waterMl / 250).ceil().clamp(4, 16);
  final step = (end - start) / math.max(count - 1, 1);
  for (var i = 0; i < count; i++) {
    out.add(Reminder(formatMinutes((start + step * i).round()), tr('Bois un verre d\'eau 💧'), tr('Objectif du jour : ${(waterMl / 1000).toStringAsFixed(1)} L'), 'eau'));
  }
  if (day.training) {
    final t = parseMinutes(suggestedTrainingTime(p, day, date: date));
    out.add(Reminder(formatMinutes(t - 60), tr('Séance dans 1 h 🏋️'), tr('Séance ${day.place.label.toLowerCase()} prévue à ${formatMinutes(t)}'), 'seance'));
    out.add(Reminder(formatMinutes(t + 150), tr('Séance faite ?'), tr('Coche ta séance dans l\'app pour ton coach'), 'seance'));
  }
  if (includeWeighIn && !day.fasting) {
    out.add(Reminder(formatMinutes(wake + 10), tr('Pesée du matin ⚖️'), tr('À jeun, après être passé aux toilettes'), 'pesee'));
  }
  if (date?.weekday == DateTime.friday) {
    // Bilan hebdomadaire du vendredi, vers 10 h (une heure après le réveil pour les lève-tard).
    out.add(Reminder(formatMinutes(math.max(bilanMinutes, wake + 60)), tr('Bilan de la semaine 📸'),
        tr('4 photos (face, dos, profil droit, profil gauche), poids et mensurations : ton coach ajuste ton plan.'), 'bilan'));
  }
  out.add(Reminder(formatMinutes(parseMinutes(bedtime(p.wakeTime, p.sleepHours)) - 30), tr('Prépare-toi à dormir 😴'),
      tr('Couche-toi à ${bedtime(p.wakeTime, p.sleepHours)} pour ${p.sleepHours} h de sommeil'), 'coucher'));
  out.sort((a, b) => a.time.compareTo(b.time));
  return out;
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
      final at = DateTime(base.year, base.month, base.day + (minutes < wake ? 1 : 0), minutes ~/ 60, minutes % 60);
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

List<Achievement> earnedBadges({required int streakDays, required int totalSessions, required double kgChange, required int checkins, int challengesWon = 0}) => [
      if (streakDays >= 3) Achievement('streak3', tr('3 jours d\'affilée'), '🔥'),
      if (streakDays >= 7) Achievement('streak7', tr('Une semaine complète'), '🏅'),
      if (streakDays >= 30) Achievement('streak30', tr('30 jours de suite'), '🏆'),
      if (totalSessions >= 1) Achievement('first', tr('Première séance'), '💪'),
      if (totalSessions >= 25) Achievement('s25', tr('25 séances'), '⚡'),
      if (kgChange.abs() >= 2) Achievement('kg2', tr('2 kg de changement'), '📉'),
      if (kgChange.abs() >= 5) Achievement('kg5', tr('5 kg de changement'), '🎯'),
      if (checkins >= 4) Achievement('ck4', tr('4 bilans envoyés'), '📝'),
      if (challengesWon >= 1) Achievement('defi1', tr('Premier défi réussi'), '🏁'),
      if (challengesWon >= 5) Achievement('defi5', tr('5 défis réussis'), '🥇'),
    ];
