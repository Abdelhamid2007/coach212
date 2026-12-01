// Récap du mois et petites victoires : ce qui a changé sur 30 jours (poids, tour de taille,
// séances, records, jours notés), pour voir ses progrès d'un coup d'œil.
class MonthRecap {
  const MonthRecap({required this.sessions, required this.records, required this.loggedDays, this.kgChange, this.waistChange});
  final int sessions;
  final int records;
  final int loggedDays;
  /// Variation sur la période (dernière mesure moins la première), null s'il manque des mesures.
  final double? kgChange;
  final double? waistChange;

  bool get isEmpty => sessions == 0 && loggedDays == 0 && kgChange == null && waistChange == null;
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

double? _change(List<Map<String, dynamic>> measurements, String key, String from) {
  final pts = [
    for (final m in measurements)
      if ((m['date'] as String).compareTo(from) >= 0 && (m['data'] as Map)[key] is num) ((m['data'] as Map)[key] as num).toDouble(),
  ];
  if (pts.length < 2) return null;
  return double.parse((pts.last - pts.first).toStringAsFixed(1));
}

/// Récap des 30 derniers jours.
MonthRecap monthRecap({
  required DateTime now,
  required List<Map<String, dynamic>> measurements,
  required List<Map<String, dynamic>> sessions,
  required List<Map<String, dynamic>> foods,
}) {
  final from = _iso(now.subtract(const Duration(days: 30)));
  final recent = sessions.where((s) => (s['date'] as String).compareTo(from) >= 0).toList();
  var records = 0;
  for (final s in recent) {
    final data = s['data'] as Map? ?? const {};
    records += ((data['sets'] as List?) ?? const []).where((x) => x is Map && x['pr'] == true).length;
  }
  final days = {for (final f in foods) if ((f['date'] as String).compareTo(from) >= 0) f['date']};
  return MonthRecap(
    sessions: recent.length,
    records: records,
    loggedDays: days.length,
    kgChange: _change(measurements, 'weight', from),
    waistChange: _change(measurements, 'waist', from),
  );
}

/// Semaines complètes d'affilée (jusqu'à la semaine dernière) où le nombre de séances prévu a été fait.
int fullWeeksInARow(List<Map<String, dynamic>> sessions, int perWeek, DateTime now) {
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  var n = 0;
  for (var w = 1; w <= 52; w++) {
    final start = _iso(monday.subtract(Duration(days: 7 * w)));
    final end = _iso(monday.subtract(Duration(days: 7 * (w - 1))));
    final count = sessions.where((s) => (s['date'] as String).compareTo(start) >= 0 && (s['date'] as String).compareTo(end) < 0).length;
    if (count < perWeek) break;
    n++;
  }
  return n;
}
