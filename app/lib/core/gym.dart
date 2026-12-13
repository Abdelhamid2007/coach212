// « Ma salle de sport » : la salle du client et ses horaires d'ouverture, gardés dans le profil
// (donc disponibles hors ligne), pour dire dans l'onglet Séance si elle est ouverte maintenant,
// jusqu'à quand, et si la séance prévue tombe pendant les horaires.
//
// Les horaires viennent de la fiche Google Maps de la salle (semaine déjà convertie par l'API, relue
// une fois par semaine), d'OpenStreetMap (format `opening_hours`, lu par [parseOsmHours]) ou sont
// saisis à la main. Une plage qui passe minuit (22:00-02:00) est coupée en deux jours.
import 'package:coach212/l10n/l10n.dart';

import 'daily.dart' show formatMinutes;
import 'schedule.dart' show TimeRange, mergeRanges, weekdayShort;

class Gym {
  Gym({required this.name, this.address = '', this.placeId, this.osmHours, this.week, this.source = 'manuel', this.updated});

  String name;
  String address;
  /// Identifiant de la fiche trouvée : « google:ChIJ… » (Google Maps) ou « node/123 » (OpenStreetMap).
  String? placeId;
  /// Horaires bruts d'OpenStreetMap, gardés pour les montrer tels quels.
  String? osmHours;
  /// Horaires par jour : index 0 = lundi … 6 = dimanche. null = horaires inconnus.
  List<List<TimeRange>>? week;
  /// « google » (fiche Google Maps, relue chaque semaine), « osm » (OpenStreetMap) ou « manuel » (saisis ou corrigés par le client).
  String source;
  /// Date (AAAA-MM-JJ) de la dernière mise à jour des horaires.
  String? updated;

  bool get hoursKnown => week != null && week!.any((d) => d.isNotEmpty);
  bool get alwaysOpen => week != null && week!.every((d) => d.length == 1 && d.first.start == 0 && d.first.end >= 1440);

  List<TimeRange> on(int weekday) => week == null ? const [] : week![weekday - 1];

  Map<String, dynamic> toJson() => {
        'name': name,
        if (address.isNotEmpty) 'address': address,
        if (placeId != null) 'placeId': placeId,
        if (osmHours != null) 'osmHours': osmHours,
        if (week != null) 'week': [for (final d in week!) [for (final r in d) r.toJson()]],
        'source': source,
        if (updated != null) 'updated': updated,
      };

  static Gym? fromJson(Object? j) {
    if (j is! Map || j['name'] is! String || (j['name'] as String).trim().isEmpty) return null;
    final week = weekFromJson(j['week']);
    return Gym(
      name: j['name'] as String,
      address: j['address'] as String? ?? '',
      placeId: j['placeId'] as String?,
      osmHours: j['osmHours'] as String?,
      week: week,
      source: j['source'] as String? ?? 'manuel',
      updated: j['updated'] as String?,
    );
  }

  Gym copy() => Gym.fromJson(toJson())!;
}

/// Semaine renvoyée par l'API (`week` : 7 listes de [début, fin]) ; null si absente ou vide.
List<List<TimeRange>>? weekFromJson(Object? w) {
  if (w is! List || w.length != 7) return null;
  final week = [for (final d in w) mergeRanges([if (d is List) for (final r in d) ?TimeRange.fromJson(r)])];
  return week.any((d) => d.isNotEmpty) ? week : null;
}

/// Lit une salle trouvée par la recherche (Google Maps ou OpenStreetMap).
Gym gymFromSearch(Map<String, dynamic> r, String today) {
  final google = r['source'] == 'google';
  final raw = r['openingHours'] as String?;
  final week = google ? weekFromJson(r['week']) : parseOsmHours(raw);
  return Gym(
    name: r['name'] as String? ?? '',
    address: r['address'] as String? ?? '',
    placeId: r['id'] as String?,
    osmHours: google ? null : raw,
    week: week,
    source: week == null ? 'manuel' : (google ? 'google' : 'osm'),
    updated: today,
  );
}

/// Une salle Google dont les horaires n'ont pas été relus depuis 7 jours (et pas corrigés à la main).
bool gymNeedsRefresh(Gym g, DateTime today) {
  if (g.source != 'google' || g.placeId == null || !g.placeId!.startsWith('google:')) return false;
  final u = DateTime.tryParse(g.updated ?? '');
  return u == null || today.difference(u).inDays >= 7;
}

/// Semaine vide (fermé tous les jours).
List<List<TimeRange>> emptyWeek() => [for (var i = 0; i < 7; i++) <TimeRange>[]];

// ---------------- Lecture du format OpenStreetMap ----------------

const _osmDays = ['mo', 'tu', 'we', 'th', 'fr', 'sa', 'su'];

/// Jours (1 = lundi … 7) d'un sélecteur « Mo-Fr », « Sa,Su », « Fr-Mo », « Mo-Fr,PH ».
/// null si le sélecteur contient quelque chose qu'on ne sait pas lire (mois, semaines, dates…).
/// Ensemble vide si seulement « PH » (jours fériés), qu'on ignore.
Set<int>? _days(String sel) {
  final out = <int>{};
  for (final part in sel.split(',')) {
    final p = part.trim().toLowerCase();
    if (p.isEmpty) continue;
    if (p == 'ph' || p == 'sh') continue;
    final range = p.split('-');
    if (range.length == 1) {
      final i = _osmDays.indexOf(p);
      if (i < 0) return null;
      out.add(i + 1);
    } else if (range.length == 2) {
      final a = _osmDays.indexOf(range[0].trim()), b = _osmDays.indexOf(range[1].trim());
      if (a < 0 || b < 0) return null;
      for (var i = a;; i = (i + 1) % 7) {
        out.add(i + 1);
        if (i == b) break;
      }
    } else {
      return null;
    }
  }
  return out;
}

int? _hhmm(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
  if (m == null) return null;
  final h = int.parse(m[1]!), min = int.parse(m[2]!);
  if (h > 48 || min > 59) return null;
  return h * 60 + min;
}

/// Plages (début, fin en minutes, fin > début, peut dépasser 24:00) de « 06:00-12:00,14:00-22:00 ».
List<(int, int)>? _times(String s) {
  final out = <(int, int)>[];
  for (final part in s.split(',')) {
    final p = part.trim();
    if (p.isEmpty) continue;
    final ab = p.split('-');
    if (ab.length != 2) return null;
    final a = _hhmm(ab[0]);
    var b = _hhmm(ab[1]);
    if (a == null || b == null) return null;
    if (b <= a) b += 1440; // passe minuit
    if (b - a > 1440) return null;
    out.add((a, b));
  }
  return out.isEmpty ? null : out;
}

/// Lit les horaires d'OpenStreetMap (cas courants : « 24/7 », « Mo-Fr 06:00-23:00; Sa 08:00-20:00; Su off »,
/// plages qui passent minuit, plusieurs plages par jour, jours fériés ignorés). Une règle plus loin remplace
/// les précédentes pour ses jours. null si le texte contient ce qu'on ne sait pas lire : le client saisit alors
/// les horaires à la main.
List<List<TimeRange>>? parseOsmHours(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (text == '24/7') return [for (var i = 0; i < 7; i++) [const TimeRange(0, 1440)]];
  // Plages par jour, avant de couper ce qui passe minuit.
  final byDay = <int, List<(int, int)>>{};
  for (final rule in text.split(';')) {
    var r = rule.trim();
    if (r.isEmpty) continue;
    if (r.contains('"')) r = r.replaceAll(RegExp(r'"[^"]*"'), '').trim(); // commentaires
    if (r.contains('||') || r.contains('[') || r.contains('+')) return null;
    final m = RegExp(r'^([A-Za-z]{2}(?:\s*[-,]\s*[A-Za-z]{2})*)?\s*(.*)$').firstMatch(r)!;
    final sel = (m[1] ?? '').replaceAll(' ', '');
    final rest = m[2]!.trim().toLowerCase();
    final days = sel.isEmpty ? {1, 2, 3, 4, 5, 6, 7} : _days(sel);
    if (days == null) return null;
    if (days.isEmpty) continue; // « PH off » : jours fériés seuls
    if (rest == 'off' || rest == 'closed') {
      for (final d in days) {
        byDay[d] = [];
      }
      continue;
    }
    final times = rest == '24/7' || rest == '00:00-24:00' ? [(0, 1440)] : _times(rest);
    if (times == null) return null;
    for (final d in days) {
      byDay[d] = times;
    }
  }
  if (byDay.isEmpty) return null;
  final week = emptyWeek();
  for (final e in byDay.entries) {
    for (final (a, b) in e.value) {
      week[e.key - 1].add(TimeRange(a, b > 1440 ? 1440 : b));
      if (b > 1440) week[e.key % 7].add(TimeRange(0, b - 1440));
    }
  }
  return [for (final d in week) mergeRanges(d)];
}

// ---------------- Ouverte maintenant ? ----------------

enum GymState { open, closingSoon, closed, unknown }

class GymStatus {
  const GymStatus(this.state, {this.until, this.nextOpen});
  final GymState state;
  /// Fermeture (ouverte) ; null si ouverte en continu.
  final DateTime? until;
  /// Prochaine ouverture (fermée) ; null s'il n'y en a pas dans la semaine.
  final DateTime? nextOpen;

  bool get isOpen => state == GymState.open || state == GymState.closingSoon;
}

/// Plages d'ouverture réelles (heure murale de la ville), plages qui se touchent à minuit réunies,
/// de la veille de [from] à 8 jours après.
List<(DateTime, DateTime)> _timeline(Gym gym, DateTime from) {
  final out = <(DateTime, DateTime)>[];
  final day0 = DateTime(from.year, from.month, from.day - 1);
  for (var i = 0; i < 9; i++) {
    final day = DateTime(day0.year, day0.month, day0.day + i);
    for (final r in gym.on(day.weekday)) {
      final a = day.add(Duration(minutes: r.start)), b = day.add(Duration(minutes: r.end));
      if (out.isNotEmpty && !a.isAfter(out.last.$2)) {
        if (b.isAfter(out.last.$2)) out[out.length - 1] = (out.last.$1, b);
      } else {
        out.add((a, b));
      }
    }
  }
  return out;
}

/// Ouverte ou fermée à [now] (heure murale de la ville de la salle). « Ferme bientôt » dans la dernière heure.
GymStatus gymStatus(Gym gym, DateTime now) {
  if (!gym.hoursKnown) return const GymStatus(GymState.unknown);
  if (gym.alwaysOpen) return const GymStatus(GymState.open);
  for (final (a, b) in _timeline(gym, now)) {
    if (!now.isBefore(a) && now.isBefore(b)) {
      return GymStatus(b.difference(now).inMinutes <= 60 ? GymState.closingSoon : GymState.open, until: b);
    }
    if (a.isAfter(now)) return GymStatus(GymState.closed, nextOpen: a);
  }
  return const GymStatus(GymState.closed);
}

String _when(DateTime t, DateTime now) {
  final d = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  final hm = formatMinutes(t.hour * 60 + t.minute);
  if (d == 0) return tr('à $hm');
  if (d == 1) return tr('demain à $hm');
  return tr('${weekdayShort[t.weekday - 1]}. à $hm');
}

/// Titre court : « Ouverte jusqu'à 23:00 », « Ferme bientôt (22:30) », « Fermée · ouvre demain à 06:00 ».
String gymStatusLabel(GymStatus s, DateTime now) {
  switch (s.state) {
    case GymState.unknown:
      return tr('Horaires à renseigner');
    case GymState.open:
      if (s.until == null) return tr('Ouverte 24 h/24');
      return tr('Ouverte · ferme ${_when(s.until!, now)}');
    case GymState.closingSoon:
      return tr('Ferme bientôt · dans ${s.until!.difference(now).inMinutes} min (${formatMinutes(s.until!.hour * 60 + s.until!.minute)})');
    case GymState.closed:
      return s.nextOpen == null ? tr('Fermée') : tr('Fermée · ouvre ${_when(s.nextOpen!, now)}');
  }
}

/// « 06:00 – 23:00 », « 06:00 – 12:00, 15:00 – 22:00 », « Fermé », « 24 h/24 ».
String dayHoursLabel(List<TimeRange> d) {
  if (d.isEmpty) return tr('Fermé');
  if (d.length == 1 && d.first.start == 0 && d.first.end >= 1440) return tr('24 h/24');
  return d.map((r) => r.label).join(', ');
}

/// Avertissement si la séance prévue [start]–[end] (minutes du jour [date]) ne tient pas dans les horaires.
/// null si elle tient (ou si les horaires sont inconnus).
String? sessionHoursWarning(Gym gym, DateTime date, int start, int end) {
  if (!gym.hoursKnown || gym.alwaysOpen) return null;
  final day = DateTime(date.year, date.month, date.day);
  final a = day.add(Duration(minutes: start)), b = day.add(Duration(minutes: end));
  for (final (o, c) in _timeline(gym, day)) {
    if (!a.isBefore(o) && !b.isAfter(c)) return null;
    if (!a.isBefore(o) && a.isBefore(c)) {
      return tr('Ta salle ferme à ${formatMinutes(c.hour * 60 + c.minute)}, avant la fin de ta séance (${formatMinutes(end)}).');
    }
  }
  final today = gym.on(date.weekday);
  if (today.isEmpty) return tr('Ta salle est fermée ce jour-là : séance à la maison ou change de jour dans le planning.');
  return tr('Ta salle est fermée à ${formatMinutes(start)} (horaires : ${dayHoursLabel(today)}).');
}
