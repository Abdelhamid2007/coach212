// Bilan mensuel à partager : les chiffres d'un mois calendaire (poids, tour de taille, masse grasse,
// séances, charge soulevée, records, pas, jours suivis) et la paire de photos avant / après,
// pour une image aux couleurs de Coach212 (Instagram, WhatsApp…). Calculé sur le téléphone.
import 'package:coach212/l10n/l10n.dart';

import 'share_progress.dart' show referralLink, siteUrl;

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Noms des mois en entier (« novembre »), traduits.
String monthName(int month) => tr(const ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'][month - 1]);

/// « novembre 2026 ».
String monthLabel(DateTime month) => '${monthName(month.month)} ${month.year}';

/// Une photo du bilan (vue, date, adresse signée).
class ReportPhoto {
  const ReportPhoto({required this.date, required this.url});
  final String date;
  final String url;
}

/// Avant / après pour une vue (face, dos, côté gauche, côté droit).
class PhotoPair {
  const PhotoPair({required this.pose, required this.before, required this.after});
  final String pose;
  final ReportPhoto before, after;
}

class MonthReport {
  const MonthReport({
    required this.month,
    required this.sessions,
    required this.minutes,
    required this.volumeKg,
    required this.records,
    required this.activeDays,
    this.stepsAvg,
    this.kgChange,
    this.waistChange,
    this.bodyFatChange,
    this.photos = const {},
  });

  /// Premier jour du mois.
  final DateTime month;
  final int sessions;
  /// Minutes d'entraînement (durée des séances).
  final int minutes;
  /// Charge totale soulevée (kg × répétitions).
  final double volumeKg;
  /// Séries record battues dans le mois.
  final int records;
  /// Jours où le client a noté un repas ou fait une séance.
  final int activeDays;
  /// Moyenne des pas sur les jours où des pas sont notés.
  final int? stepsAvg;
  /// Variations sur le mois (dernière mesure du mois moins la référence de début), null s'il manque des mesures.
  final double? kgChange, waistChange, bodyFatChange;
  /// Avant / après par vue (clé : `face`, `dos`, `gauche`, `droite`).
  final Map<String, PhotoPair> photos;

  bool get isEmpty => sessions == 0 && activeDays == 0 && kgChange == null && waistChange == null && photos.isEmpty;

  /// Vue proposée par défaut : la face d'abord.
  String? get defaultPose => const ['face', 'droite', 'gauche', 'dos'].where(photos.containsKey).firstOrNull;
}

/// Mois (premier jour) qui ont des données, du plus récent au plus ancien (12 au plus).
List<DateTime> reportMonths({
  required DateTime now,
  required List<Map<String, dynamic>> measurements,
  required List<Map<String, dynamic>> sessions,
  List<Map<String, dynamic>> foods = const [],
  List<Map<String, dynamic>> photos = const [],
}) {
  final keys = <String>{
    for (final l in [measurements, sessions, foods, photos])
      for (final r in l)
        if (r['date'] is String && (r['date'] as String).length >= 7) (r['date'] as String).substring(0, 7),
  };
  final current = DateTime(now.year, now.month);
  final out = [
    for (final k in keys)
      if (int.tryParse(k.substring(0, 4)) != null && int.tryParse(k.substring(5, 7)) != null) DateTime(int.parse(k.substring(0, 4)), int.parse(k.substring(5, 7))),
  ].where((m) => !m.isAfter(current)).toList()
    ..sort((a, b) => b.compareTo(a));
  return out.take(12).toList();
}

/// Mois proposé à l'ouverture : le mois dernier pendant la première semaine (bilan complet),
/// sinon le mois en cours.
DateTime defaultReportMonth(DateTime now, List<DateTime> months) {
  final current = DateTime(now.year, now.month);
  final previous = DateTime(now.year, now.month - 1);
  if (now.day <= 7 && months.contains(previous)) return previous;
  if (months.contains(current) || months.isEmpty) return current;
  return months.first;
}

/// Variation d'une mesure sur le mois : la référence est la dernière mesure avant le mois
/// (31 jours au plus, sinon la première du mois), comparée à la dernière mesure du mois.
double? _change(List<Map<String, dynamic>> measurements, String key, String from, String to, String lookback) {
  final sorted = [
    for (final m in measurements)
      if ((m['data'] as Map?)?[key] is num) (m['date'] as String, ((m['data'] as Map)[key] as num).toDouble()),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final inside = sorted.where((p) => p.$1.compareTo(from) >= 0 && p.$1.compareTo(to) <= 0).toList();
  if (inside.isEmpty) return null;
  final before = sorted.where((p) => p.$1.compareTo(from) < 0 && p.$1.compareTo(lookback) >= 0).lastOrNull;
  final start = before ?? inside.first;
  if (before == null && inside.length < 2) return null;
  return double.parse((inside.last.$2 - start.$2).toStringAsFixed(1));
}

/// Bilan d'un mois calendaire. `month` : n'importe quel jour du mois voulu.
MonthReport buildMonthReport({
  required DateTime month,
  required List<Map<String, dynamic>> measurements,
  required List<Map<String, dynamic>> sessions,
  List<Map<String, dynamic>> foods = const [],
  Map<String, Map<String, dynamic>> dayLogs = const {},
  List<Map<String, dynamic>> photos = const [],
}) {
  final first = DateTime(month.year, month.month);
  final from = _iso(first), to = _iso(DateTime(month.year, month.month + 1, 0));
  // Référence de début : une mesure ou une photo prise peu avant le mois.
  final lookback = _iso(first.subtract(const Duration(days: 31)));
  bool inMonth(Object? d) => d is String && d.compareTo(from) >= 0 && d.compareTo(to) <= 0;

  final monthSessions = sessions.where((s) => inMonth(s['date'])).toList();
  var minutes = 0, records = 0;
  var volume = 0.0;
  for (final s in monthSessions) {
    final data = s['data'] as Map? ?? const {};
    minutes += (data['durationMin'] as num?)?.toInt() ?? 0;
    for (final set in (data['sets'] as List?) ?? const []) {
      if (set is! Map) continue;
      volume += ((set['weight'] as num?) ?? 0) * ((set['reps'] as num?) ?? 0);
      if (set['pr'] == true) records++;
    }
  }

  final active = <String>{
    for (final f in foods) if (inMonth(f['date'])) f['date'] as String,
    for (final s in monthSessions) s['date'] as String,
  };
  final steps = [
    for (final e in dayLogs.entries)
      if (inMonth(e.key) && ((e.value['steps'] as num?) ?? 0) > 0) (e.value['steps'] as num).toInt(),
  ];

  // Photos : pour chaque vue, la dernière photo des 31 jours avant le mois (sinon la première du mois) et la dernière du mois.
  final byPose = <String, List<ReportPhoto>>{};
  for (final p in photos) {
    final data = p['data'] as Map? ?? const {};
    final pose = switch (data['pose']) { 'profil' => 'droite', final String s => s, _ => null };
    final url = data['url'];
    if (pose == null || url is! String || url.isEmpty || p['date'] is! String) continue;
    byPose.putIfAbsent(pose, () => []).add(ReportPhoto(date: p['date'] as String, url: url));
  }
  final pairs = <String, PhotoPair>{};
  byPose.forEach((pose, list) {
    list.sort((a, b) => a.date.compareTo(b.date));
    final inside = list.where((p) => inMonth(p.date)).toList();
    if (inside.isEmpty) return;
    final before = list.where((p) => p.date.compareTo(from) < 0 && p.date.compareTo(lookback) >= 0).lastOrNull ?? inside.first;
    if (identical(before, inside.last)) return;
    pairs[pose] = PhotoPair(pose: pose, before: before, after: inside.last);
  });

  return MonthReport(
    month: first,
    sessions: monthSessions.length,
    minutes: minutes,
    volumeKg: volume,
    records: records,
    activeDays: active.length,
    stepsAvg: steps.isEmpty ? null : (steps.reduce((a, b) => a + b) / steps.length).round(),
    kgChange: _change(measurements, 'weight', from, to, lookback),
    waistChange: _change(measurements, 'waist', from, to, lookback),
    bodyFatChange: _change(measurements, 'bodyFatNavy', from, to, lookback),
    photos: pairs,
  );
}

String _num(double v) => v.abs().toStringAsFixed(1).replaceAll('.', ',');

/// « -2,4 » ou « +1,0 ».
String signedNum(double v) => '${v < 0 ? '-' : v > 0 ? '+' : ''}${_num(v)}';

/// Message qui accompagne l'image (WhatsApp ; Instagram ne garde que l'image).
String monthShareMessage(MonthReport r, {String? code, int days = 7}) {
  final parts = <String>[
    if (r.kgChange != null && r.kgChange! < 0) tr('-${_num(r.kgChange!)} kg'),
    if (r.kgChange != null && r.kgChange! > 0) tr('+${_num(r.kgChange!)} kg'),
    if (r.waistChange != null && r.waistChange! < 0) tr('-${_num(r.waistChange!)} cm de tour de taille'),
    if (r.sessions > 0) tr('${r.sessions} séances'),
    if (r.records > 0) tr('${r.records} records'),
  ];
  final m = monthLabel(r.month);
  final head = parts.isEmpty ? tr('Mon bilan de $m avec Coach212 💪') : tr('Mon bilan de $m avec Coach212 : ${parts.join(', ')} 💪');
  final link = code == null || code.isEmpty
      ? tr('Essaie : $siteUrl')
      : days == 1
          ? tr('Essaie avec mon code $code (1 jour offert) : ${referralLink(code)}')
          : tr('Essaie avec mon code $code ($days jours offerts) : ${referralLink(code)}');
  return '$head\n$link';
}
