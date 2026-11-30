import 'package:coach212/l10n/l10n.dart';
// Planning de la semaine du client : villes et fuseaux horaires, horaires des prières,
// plages libres par jour et créneaux de séance placés automatiquement dans ces plages.
import 'dart:math' as math;

import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// ---------------- Villes et fuseaux horaires ----------------

class City {
  const City(this.lat, this.lon, this.zone, {this.country = 'Maroc'});
  final double lat;
  final double lon;
  /// Fuseau horaire IANA (Africa/Casablanca suit le passage à GMT pendant le Ramadan).
  final String zone;
  final String country;
}

const _ma = 'Africa/Casablanca';

/// Villes proposées dans le profil : le Maroc, puis les villes de la diaspora.
const cities = <String, City>{
  'Casablanca': City(33.5731, -7.5898, _ma),
  'Rabat': City(34.0209, -6.8416, _ma),
  'Marrakech': City(31.6295, -7.9811, _ma),
  'Fès': City(34.0181, -5.0078, _ma),
  'Tanger': City(35.7595, -5.8340, _ma),
  'Agadir': City(30.4278, -9.5981, _ma),
  'Meknès': City(33.8935, -5.5473, _ma),
  'Oujda': City(34.6814, -1.9086, _ma),
  'Kénitra': City(34.2610, -6.5802, _ma),
  'Tétouan': City(35.5889, -5.3626, _ma),
  'El Jadida': City(33.2316, -8.5007, _ma),
  'Safi': City(32.2994, -9.2372, _ma),
  'Béni Mellal': City(32.3373, -6.3498, _ma),
  'Nador': City(35.1681, -2.9335, _ma),
  'Laâyoune': City(27.1253, -13.1625, _ma),
  'Dakhla': City(23.6848, -15.9580, _ma),
  'Errachidia': City(31.9314, -4.4288, _ma),
  'Ouarzazate': City(30.9189, -6.8934, _ma),
  'Paris': City(48.8566, 2.3522, 'Europe/Paris', country: 'France'),
  'Lyon': City(45.7640, 4.8357, 'Europe/Paris', country: 'France'),
  'Marseille': City(43.2965, 5.3698, 'Europe/Paris', country: 'France'),
  'Bruxelles': City(50.8503, 4.3517, 'Europe/Brussels', country: 'Belgique'),
  'Amsterdam': City(52.3676, 4.9041, 'Europe/Amsterdam', country: 'Pays-Bas'),
  'Madrid': City(40.4168, -3.7038, 'Europe/Madrid', country: 'Espagne'),
  'Barcelone': City(41.3874, 2.1686, 'Europe/Madrid', country: 'Espagne'),
  'Milan': City(45.4642, 9.1900, 'Europe/Rome', country: 'Italie'),
  'Londres': City(51.5072, -0.1276, 'Europe/London', country: 'Royaume-Uni'),
  'Montréal': City(45.5019, -73.5674, 'America/Toronto', country: 'Canada'),
  'Dubaï': City(25.2048, 55.2708, 'Asia/Dubai', country: 'Émirats'),
  'Doha': City(25.2854, 51.5310, 'Asia/Qatar', country: 'Qatar'),
  'Riyad': City(24.7136, 46.6753, 'Asia/Riyadh', country: 'Arabie saoudite'),
};

City cityOf(String name) => cities[name] ?? cities['Casablanca']!;

bool _tzReady = false;

tz.Location cityLocation(String city) {
  if (!_tzReady) {
    tzdata.initializeTimeZones();
    _tzReady = true;
  }
  return tz.getLocation(cityOf(city).zone);
}

/// Heure murale dans la ville (année, mois, jour, heure, minute) pour un instant donné.
DateTime cityWallClock(DateTime instant, String city) {
  final t = tz.TZDateTime.from(instant.toUtc(), cityLocation(city));
  return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
}

/// Instant réel (pour programmer une notification) d'une heure murale dans la ville.
/// [minutes] peut dépasser 24 h : le rappel tombe alors le lendemain.
DateTime cityInstant(DateTime day, int minutes, String city) {
  final t = tz.TZDateTime(cityLocation(city), day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
  return DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);
}

/// « GMT+1 », « GMT », « GMT-5 » pour la ville à cette date.
String cityOffsetLabel(String city, DateTime date) {
  final t = tz.TZDateTime(cityLocation(city), date.year, date.month, date.day, 12);
  final m = t.timeZoneOffset.inMinutes;
  if (m == 0) return 'GMT';
  final h = m.abs() ~/ 60, r = m.abs() % 60;
  return 'GMT${m > 0 ? '+' : '-'}$h${r == 0 ? '' : ':${r.toString().padLeft(2, '0')}'}';
}

// ---------------- Horaires des prières ----------------

/// Position du soleil (déclinaison en radians, équation du temps en minutes). NOAA simplifié.
(double decl, double eqTime) _sun(DateTime date) {
  final n = DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(date.year, 1, 1)).inDays + 1;
  final g = 2 * math.pi / 365 * (n - 1);
  final eq = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g) - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g));
  final decl = 0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g) +
      0.000907 * math.sin(2 * g) - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g);
  return (decl, eq);
}

/// Minutes UTC (depuis 0 h UTC du jour) du passage du soleil à la hauteur [altitude] (degrés, négative sous l'horizon).
double? _altitudeMinutesUtc(DateTime date, City c, double altitude, {required bool morning}) {
  final (decl, eq) = _sun(date);
  final lat = c.lat * math.pi / 180;
  final cosHa = (math.sin(altitude * math.pi / 180) - math.sin(lat) * math.sin(decl)) / (math.cos(lat) * math.cos(decl));
  if (cosHa < -1 || cosHa > 1) return null;
  final ha = math.acos(cosHa) * 180 / math.pi;
  return 720 - 4 * (c.lon + (morning ? ha : -ha)) - eq;
}

double _noonMinutesUtc(DateTime date, City c) => 720 - 4 * c.lon - _sun(date).$2;

enum Prayer {
  fajr('Fajr', 'الفجر'),
  dhuhr('Dhuhr', 'الظهر'),
  asr('Asr', 'العصر'),
  maghrib('Maghrib', 'المغرب'),
  isha('Icha', 'العشاء');

  const Prayer(this.labelFr, this.arabic);
  final String labelFr;
  String get label => tr(labelFr);
  final String arabic;
}

class PrayerTimes {
  PrayerTimes(this.times, this.sunrise);
  /// Heures murales dans la ville du profil.
  final Map<Prayer, DateTime> times;
  final DateTime sunrise;
  DateTime operator [](Prayer p) => times[p]!;
}

/// Horaires des prières dans la ville, à l'heure locale de la ville. Méthode du ministère des Habous
/// (Maroc) : fajr à 19°, icha à 17°, dhuhr 5 min après le zénith, asr chaféite (ombre = 1 fois l'objet),
/// maghrib 5 min après le coucher. Aux latitudes où le soleil ne descend pas assez (été en Europe),
/// fajr et icha sont placés au septième de la nuit. Estimation : à vérifier avec la mosquée.
PrayerTimes prayerTimes(DateTime date, String city) {
  final c = cityOf(city);
  final base = DateTime.utc(date.year, date.month, date.day);
  DateTime at(double minutes) => cityWallClock(base.add(Duration(seconds: (minutes * 60).round())), city);
  final (decl, _) = _sun(date);
  final sunrise = _altitudeMinutesUtc(date, c, -0.833, morning: true)!;
  final sunset = _altitudeMinutesUtc(date, c, -0.833, morning: false)!;
  final night = 1440 - (sunset - sunrise);
  final fajr = _altitudeMinutesUtc(date, c, -19, morning: true) ?? sunrise - night / 7;
  final isha = _altitudeMinutesUtc(date, c, -17, morning: false) ?? sunset + night / 7;
  final noon = _noonMinutesUtc(date, c);
  // Asr : hauteur du soleil quand l'ombre égale l'objet + l'ombre de midi.
  final asrAlt = math.atan(1 / (1 + math.tan((c.lat * math.pi / 180 - decl).abs()))) * 180 / math.pi;
  final asr = _altitudeMinutesUtc(date, c, asrAlt, morning: false) ?? noon + 180;
  return PrayerTimes({
    Prayer.fajr: at(fajr),
    Prayer.dhuhr: at(noon + 5),
    Prayer.asr: at(asr),
    Prayer.maghrib: at(sunset + 5),
    Prayer.isha: at(isha),
  }, at(sunrise));
}

// ---------------- Plages horaires ----------------

int _mins(DateTime t) => t.hour * 60 + t.minute;

String _hm(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Plage horaire d'une journée, en minutes depuis minuit (fin exclue, au plus 24:00).
class TimeRange {
  const TimeRange(this.start, this.end);
  final int start;
  final int end;
  int get length => end - start;
  String get label => '${_hm(start)} – ${end >= 1440 ? '24:00' : _hm(end)}';
  bool overlaps(TimeRange o) => start < o.end && o.start < end;

  List<int> toJson() => [start, end];
  static TimeRange? fromJson(Object? j) {
    if (j is! List || j.length != 2 || j[0] is! num || j[1] is! num) return null;
    final s = (j[0] as num).toInt().clamp(0, 1440), e = (j[1] as num).toInt().clamp(0, 1440);
    return e > s ? TimeRange(s, e) : null;
  }

  @override
  bool operator ==(Object other) => other is TimeRange && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

/// Trie et fusionne des plages qui se chevauchent ou se touchent.
List<TimeRange> mergeRanges(Iterable<TimeRange> ranges) {
  final sorted = [...ranges]..sort((a, b) => a.start.compareTo(b.start));
  final out = <TimeRange>[];
  for (final r in sorted) {
    if (out.isNotEmpty && r.start <= out.last.end) {
      out[out.length - 1] = TimeRange(out.last.start, math.max(out.last.end, r.end));
    } else {
      out.add(r);
    }
  }
  return out;
}

/// Retire des plages libres les moments occupés.
List<TimeRange> subtractRanges(List<TimeRange> free, List<TimeRange> busy) {
  var out = mergeRanges(free);
  for (final b in busy) {
    out = [
      for (final f in out)
        if (!f.overlaps(b))
          f
        else ...[
          if (b.start > f.start) TimeRange(f.start, b.start),
          if (b.end < f.end) TimeRange(b.end, f.end),
        ],
    ];
  }
  return out;
}

// ---------------- Planning de la semaine ----------------

/// Planning choisi par le client dans ses réglages.
class WeekPlan {
  WeekPlan({Map<int, List<TimeRange>>? free, Set<int>? trainingDays, this.sessionMinutes = 60, this.avoidPrayers = true})
      : free = free ?? {},
        trainingDays = trainingDays ?? {};

  /// Plages libres par jour (1 = lundi … 7 = dimanche).
  Map<int, List<TimeRange>> free;
  /// Jours où le client veut s'entraîner.
  Set<int> trainingDays;
  /// Durée d'une séance, échauffement compris.
  int sessionMinutes;
  /// Ne pas placer de séance pendant les prières.
  bool avoidPrayers;

  List<TimeRange> freeOn(int weekday) => free[weekday] ?? const [];

  WeekPlan copy() => WeekPlan(
        free: {for (final e in free.entries) e.key: [...e.value]},
        trainingDays: {...trainingDays},
        sessionMinutes: sessionMinutes,
        avoidPrayers: avoidPrayers,
      );

  Map<String, dynamic> toJson() => {
        'free': {for (final e in free.entries) if (e.value.isNotEmpty) '${e.key}': [for (final r in mergeRanges(e.value)) r.toJson()]},
        'trainingDays': (trainingDays.toList()..sort()),
        'sessionMinutes': sessionMinutes,
        'avoidPrayers': avoidPrayers,
      };

  static WeekPlan? fromJson(Object? j) {
    if (j is! Map) return null;
    final free = <int, List<TimeRange>>{};
    for (final e in ((j['free'] as Map?) ?? const {}).entries) {
      final d = int.tryParse('${e.key}');
      if (d == null || d < 1 || d > 7 || e.value is! List) continue;
      free[d] = mergeRanges([for (final r in e.value as List) ?TimeRange.fromJson(r)]);
    }
    return WeekPlan(
      free: free,
      trainingDays: {for (final d in (j['trainingDays'] as List?) ?? const []) if (d is num && d >= 1 && d <= 7) d.toInt()},
      sessionMinutes: ((j['sessionMinutes'] as num?)?.toInt() ?? 60).clamp(20, 180),
      avoidPrayers: j['avoidPrayers'] as bool? ?? true,
    );
  }
}

/// Moment occupé qui empêche une séance (prière, jeûne…).
class Busy {
  const Busy(this.range, this.label);
  final TimeRange range;
  final String label;
}

/// Temps réservés aux prières : 5 min avant à 25 min après l'adhan, la prière du vendredi
/// (dhuhr) de 30 min avant à 50 min après pour le sermon.
List<Busy> prayerBusy(DateTime date, String city) {
  final t = prayerTimes(date, city);
  return [
    for (final p in Prayer.values)
      () {
        final m = _mins(t[p]);
        final friday = p == Prayer.dhuhr && date.weekday == DateTime.friday;
        return Busy(TimeRange(math.max(0, m - (friday ? 30 : 5)), math.min(1440, m + (friday ? 50 : 25))),
            friday ? tr('Prière du vendredi (${_hm(m)})') : '${p.label} (${_hm(m)})');
      }(),
  ];
}

class SlotResult {
  SlotResult({this.slot, this.blockedBy = const [], this.reason});
  final TimeRange? slot;
  /// Prières qui tombent dans les plages libres du jour.
  final List<Busy> blockedBy;
  /// Pourquoi aucun créneau n'a été trouvé.
  final String? reason;
}

/// Place une séance de [duration] minutes dans les plages libres du jour, en évitant les moments occupés,
/// au plus près de l'heure [preferred] (début arrondi au quart d'heure quand c'est possible).
SlotResult placeSession({required List<TimeRange> free, required int duration, List<Busy> busy = const [], required int preferred}) {
  if (free.isEmpty) return SlotResult(reason: tr('Aucune plage libre ce jour-là'));
  final merged = mergeRanges(free);
  final blocking = [for (final b in busy) if (merged.any((f) => f.overlaps(b.range))) b];
  final open = subtractRanges(merged, [for (final b in busy) b.range]);
  TimeRange? best;
  var bestScore = 1 << 30;
  for (final r in open) {
    if (r.length < duration) continue;
    final latest = r.end - duration;
    // Début au plus près de l'heure préférée, puis arrondi au quart d'heure si la séance tient toujours.
    var start = preferred.clamp(r.start, latest);
    final rounded = ((start + 14) ~/ 15) * 15;
    if (rounded <= latest) {
      start = rounded;
    } else if ((start ~/ 15) * 15 >= r.start) {
      start = (start ~/ 15) * 15;
    }
    final score = (start - preferred).abs();
    if (score < bestScore) {
      bestScore = score;
      best = TimeRange(start, start + duration);
    }
  }
  if (best != null) return SlotResult(slot: best, blockedBy: blocking);
  final longest = merged.map((r) => r.length).reduce(math.max);
  return SlotResult(
    blockedBy: blocking,
    reason: longest < duration
        ? tr('Plages trop courtes pour une séance de $duration min')
        : tr('Pas de $duration min d\'affilée entre les prières'),
  );
}

/// Choisit [count] jours d'entraînement parmi ceux qui ont un créneau, bien répartis dans la semaine.
/// Les jours de [keep] (déjà choisis par le client) sont gardés autant que possible.
Set<int> suggestTrainingDays(Set<int> possible, int count, {Set<int> keep = const {}}) {
  if (count <= 0 || possible.isEmpty) return {};
  if (possible.length <= count) return {...possible};
  final kept = keep.where(possible.contains).toSet();
  if (kept.length >= count) return kept.length == count ? kept : suggestTrainingDays(kept, count);
  const ideal = {
    1: [3], 2: [1, 4], 3: [1, 3, 5], 4: [1, 2, 4, 5], 5: [1, 2, 3, 5, 6], 6: [1, 2, 3, 4, 5, 6], 7: [1, 2, 3, 4, 5, 6, 7],
  };
  final pattern = ideal[count.clamp(1, 7)]!;
  if (kept.isEmpty && pattern.every(possible.contains)) return pattern.toSet();
  // On ajoute à chaque fois le jour le plus éloigné des jours déjà pris (semaine circulaire).
  int gap(int a, int b) => math.min((a - b).abs(), 7 - (a - b).abs());
  final days = possible.toList()..sort();
  final chosen = kept.isEmpty ? <int>{days.first} : kept;
  while (chosen.length < count) {
    final next = days.where((d) => !chosen.contains(d)).reduce((a, b) {
      final ga = chosen.map((c) => gap(a, c)).reduce(math.min), gb = chosen.map((c) => gap(b, c)).reduce(math.min);
      return gb > ga ? b : a;
    });
    chosen.add(next);
  }
  return chosen;
}

List<String> get weekdayNames => const ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'].map(tr).toList();
List<String> get weekdayShort => const ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'].map(tr).toList();
