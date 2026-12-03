// Partage des progrès et parrainage : un message court à envoyer à ses amis (WhatsApp, Instagram…),
// avec le lien d'inscription et le code de parrainage.
import 'package:coach212/l10n/l10n.dart';

const siteUrl = 'https://coach212.pages.dev';

String referralLink(String code) => '$siteUrl/?ref=$code';

class ProgressSummary {
  const ProgressSummary({required this.weeks, required this.sessions, this.kgChange, this.waistChange});
  final int weeks;
  final int sessions;
  final double? kgChange;
  final double? waistChange;
}

/// Progrès depuis la première mesure (ou la première séance).
ProgressSummary progressSummary({required List<Map<String, dynamic>> measurements, required List<Map<String, dynamic>> sessions, required DateTime now}) {
  double? change(String key) {
    final pts = [for (final m in measurements) if ((m['data'] as Map)[key] is num) ((m['data'] as Map)[key] as num).toDouble()];
    return pts.length < 2 ? null : double.parse((pts.last - pts.first).toStringAsFixed(1));
  }
  final dates = [...measurements.map((m) => m['date'] as String), ...sessions.map((s) => s['date'] as String)]..sort();
  final start = dates.isEmpty ? now : DateTime.parse(dates.first);
  return ProgressSummary(
    weeks: (now.difference(start).inDays / 7).floor(),
    sessions: sessions.length,
    kgChange: change('weight'),
    waistChange: change('waist'),
  );
}

String _num(double v) => v.abs().toStringAsFixed(1).replaceAll('.', ',');

/// Message de partage. Sans code, le lien mène simplement au site.
/// `days` : jours de Coach IA offerts à l'ami qui s'inscrit avec le code.
String shareMessage(ProgressSummary s, {String? code, int days = 7}) {
  final parts = <String>[
    if (s.kgChange != null && s.kgChange! < 0) tr('-${_num(s.kgChange!)} kg'),
    if (s.kgChange != null && s.kgChange! > 0) tr('+${_num(s.kgChange!)} kg'),
    if (s.waistChange != null && s.waistChange! < 0) tr('-${_num(s.waistChange!)} cm de tour de taille'),
    if (s.sessions > 0) tr('${s.sessions} séances'),
  ];
  final head = parts.isEmpty
      ? tr('Je me suis lancé(e) avec Coach212 💪')
      : s.weeks >= 1
          ? tr('Avec Coach212 : ${parts.join(', ')} en ${s.weeks} semaines 💪')
          : tr('Avec Coach212 : ${parts.join(', ')} 💪');
  final body = tr('Mon plan repas marocain et mes séances sont faits par le Coach IA.');
  final link = code == null || code.isEmpty
      ? tr('Essaie : $siteUrl')
      : days == 1
          ? tr('Essaie avec mon code $code (1 jour offert) : ${referralLink(code)}')
          : tr('Essaie avec mon code $code ($days jours offerts) : ${referralLink(code)}');
  return '$head\n$body\n$link';
}
