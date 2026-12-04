// « Mon bilan du mois » : une image aux couleurs de Coach212 avec les photos avant / après et les
// chiffres clés du mois, à partager sur Instagram, WhatsApp… (format publication 4:5 ou story 9:16).
// Le code de parrainage du client est écrit sur l'image : chaque partage fait connaître l'app.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/month_report.dart';
import '../../core/session_summary.dart' show formatVolume;
import '../../core/share_progress.dart' show siteUrl;
import '../../services/session.dart';
import '../common.dart';
import '../guides.dart' show BodyView;

/// Format de l'image partagée.
enum ReportFormat {
  post('Publication', Size(360, 450)),
  story('Story', Size(360, 640));

  const ReportFormat(this.labelFr, this.size);
  final String labelFr;
  /// Taille logique de la carte ; l'image fait 3 fois plus (1080 × 1350 ou 1080 × 1920).
  final Size size;
  String get label => tr(labelFr);
}

/// Envoi de l'image (remplacé dans les tests).
typedef ShareImage = Future<void> Function(Uint8List png, String fileName, String text);

Future<void> _sharePlatform(Uint8List png, String fileName, String text) async {
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png', name: fileName)],
    fileNameOverrides: [fileName],
    text: text,
    // Navigateur sans partage de fichiers (ordinateur) : l'image est téléchargée.
    downloadFallbackEnabled: true,
    mailToFallbackEnabled: false,
  ));
}

class MonthReportScreen extends StatefulWidget {
  const MonthReportScreen({super.key, required this.client, this.now});
  final ClientData client;
  final DateTime? now;

  static ShareImage share = _sharePlatform;

  @override
  State<MonthReportScreen> createState() => _MonthReportScreenState();
}

class _MonthReportScreenState extends State<MonthReportScreen> {
  final _cardKey = GlobalKey();
  late final DateTime now = widget.now ?? DateTime.now();
  late final List<DateTime> months;
  late DateTime month;
  ReportFormat format = ReportFormat.post;
  bool showPhotos = true;
  bool showCode = true;
  String? pose;
  Map<String, dynamic>? referral;
  bool sharing = false;

  ClientData get c => widget.client;

  MonthReport get report => buildMonthReport(
        month: month,
        measurements: c.measurements,
        sessions: c.sessions,
        foods: c.foodEntries,
        dayLogs: c.dayLogs,
        photos: c.photos,
      );

  @override
  void initState() {
    super.initState();
    months = reportMonths(now: now, measurements: c.measurements, sessions: c.sessions, foods: c.foodEntries, photos: c.photos);
    month = defaultReportMonth(now, months);
    if (months.isEmpty) months.add(month);
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await c.api.referral();
      if (mounted) setState(() => referral = r);
    } catch (_) {
      // Hors ligne : l'image renvoie simplement vers le site.
    }
  }

  String? get _code => showCode ? (referral?['code'] as String?) : null;
  int get _days => (referral?['daysPerFriend'] as num?)?.toInt() ?? 7;

  Future<void> _share(MonthReport r, PhotoPair? pair) async {
    setState(() => sharing = true);
    try {
      // Les photos doivent être chargées avant de dessiner l'image.
      if (pair != null) {
        await Future.wait([
          for (final p in [pair.before, pair.after]) precacheImage(NetworkImage(p.url), context, onError: (_, _) {}),
        ]);
        await WidgetsBinding.instance.endOfFrame;
      }
      final boundary = _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final name = 'bilan-coach212-${month.year}-${month.month.toString().padLeft(2, '0')}.png';
      await MonthReportScreen.share(data!.buffer.asUint8List(), name, monthShareMessage(r, code: _code, days: _days));
    } catch (e) {
      if (mounted) toast(context, tr('Partage impossible : $e'));
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    final poses = [for (final v in BodyView.values) if (r.photos.containsKey(v.id)) v];
    final chosen = poses.any((v) => v.id == pose) ? pose : r.defaultPose;
    final pair = showPhotos && chosen != null ? r.photos[chosen] : null;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon bilan du mois'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        // Mois
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final m in months)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('report-month-${m.year}-${m.month}'),
                  label: Text(m.year == now.year && m.month == now.month ? tr('${monthName(m.month)} (en cours)') : monthLabel(m)),
                  selected: m == month,
                  onSelected: (_) => setState(() => month = m),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        // Format
        SegmentedButton<ReportFormat>(
          segments: [
            for (final f in ReportFormat.values)
              ButtonSegment(value: f, label: Text(f.label), icon: Icon(f == ReportFormat.post ? Icons.crop_portrait : Icons.smartphone)),
          ],
          selected: {format},
          onSelectionChanged: (s) => setState(() => format = s.first),
        ),
        const SizedBox(height: 12),
        // Aperçu, à la taille de l'écran (l'image partagée est en haute définition).
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: format == ReportFormat.post ? 380 : 320),
            child: FittedBox(
              child: RepaintBoundary(
                key: _cardKey,
                child: MonthShareCard(report: r, format: format, pair: pair, code: _code, days: _days),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (r.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(tr('Pas encore de séance, de pesée ni de repas notés ce mois-ci : l\'image affichera tes premiers pas.'), style: t.bodySmall),
          ),
        Card(
          child: Column(children: [
            SwitchListTile(
              key: const Key('report-photos'),
              title: Text(tr('Photos avant / après')),
              subtitle: Text(r.photos.isEmpty
                  ? tr('Pas de photos à comparer pour ce mois (il en faut une avant et une pendant le mois).')
                  : tr('Tu choisis : elles ne sont partagées que si tu envoies l\'image.')),
              value: showPhotos && r.photos.isNotEmpty,
              onChanged: r.photos.isEmpty ? null : (v) => setState(() => showPhotos = v),
            ),
            if (showPhotos && poses.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(spacing: 8, children: [
                  for (final v in poses) ChoiceChip(label: Text(v.label), selected: chosen == v.id, onSelected: (_) => setState(() => pose = v.id)),
                ]),
              ),
            SwitchListTile(
              key: const Key('report-code'),
              title: Text(tr('Mon code de parrainage')),
              subtitle: Text(referral?['code'] == null
                  ? tr('Sans code, l\'image renvoie vers $siteUrl.')
                  : _days == 1
                      ? tr('Tes amis gagnent 1 jour de Coach IA offert, toi aussi.')
                      : tr('Tes amis gagnent $_days jours de Coach IA offerts, toi aussi.')),
              value: showCode && referral?['code'] != null,
              onChanged: referral?['code'] == null ? null : (v) => setState(() => showCode = v),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('report-share'),
          icon: sharing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.ios_share),
          label: Text(tr('Partager l\'image (Instagram, WhatsApp…)')),
          onPressed: sharing ? null : () => _share(r, pair),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          icon: const Icon(Icons.copy_all),
          label: Text(tr('Copier le message')),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: monthShareMessage(r, code: _code, days: _days)));
            toast(context, tr('Message copié'));
          },
        ),
      ]),
    );
  }
}

/// Image partagée : en-tête Coach212, mois, avant / après (ou le chiffre phare), chiffres clés et code.
class MonthShareCard extends StatelessWidget {
  const MonthShareCard({super.key, required this.report, this.format = ReportFormat.post, this.pair, this.code, this.days = 7});
  final MonthReport report;
  final ReportFormat format;
  final PhotoPair? pair;
  final String? code;
  final int days;

  static const _grey = Color(0xFFA3A3A3);

  /// Chiffres clés, dans l'ordre d'importance ; les 6 premiers sont affichés.
  List<(String, String)> get stats {
    final r = report;
    // Sans photos, le chiffre phare est déjà en grand : il n'est pas répété dans la grille.
    final hero = pair == null ? _heroKind : null;
    return [
      if (r.kgChange != null && hero != 'kg') ('${signedNum(r.kgChange!)} kg', tr('Poids')),
      if (r.waistChange != null && hero != 'waist') ('${signedNum(r.waistChange!)} cm', tr('Tour de taille')),
      if (r.bodyFatChange != null) ('${signedNum(r.bodyFatChange!)} %', tr('Masse grasse')),
      if (hero != 'sessions') ('${r.sessions}', r.sessions > 1 ? tr('Séances') : tr('Séance')),
      if (r.volumeKg > 0) (formatVolume(r.volumeKg), tr('Soulevés')),
      if (r.records > 0) ('${r.records}', r.records > 1 ? tr('Records') : tr('Record')),
      if (r.minutes > 0) (r.minutes >= 120 ? '${(r.minutes / 60).round()} h' : '${r.minutes} min', tr('D\'entraînement')),
      if (r.stepsAvg != null) (_thousands(r.stepsAvg!), tr('Pas par jour')),
      if (hero != 'days') ('${r.activeDays}', tr('Jours suivis')),
    ].take(6).toList();
  }

  static String _thousands(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final size = format.size;
    final story = format == ReportFormat.story;
    // Toujours en thème sombre (indépendant du thème de l'app) : c'est une image.
    return Theme(
      data: ThemeData(brightness: Brightness.dark, fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily),
      child: Builder(builder: (context) => Container(
        key: const Key('month-share-card'),
        width: size.width,
        height: size.height,
        padding: EdgeInsets.fromLTRB(18, story ? 28 : 16, 18, story ? 24 : 14),
        decoration: const BoxDecoration(gradient: brandGradient),
        child: DefaultTextStyle(
          style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(color: Colors.white, fontSize: 11, height: 1.2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const BrandLogo(size: 26),
              const SizedBox(width: 8),
              const BrandWordmark(size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: lime, borderRadius: BorderRadius.circular(20)),
                      child: Text(tr('BILAN DU MOIS'), style: const TextStyle(color: ink, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.8)),
                    ),
                  ),
                ),
              ),
            ]),
            SizedBox(height: story ? 18 : 10),
            Text(monthLabel(report.month).toUpperCase(), style: TextStyle(fontFamily: 'Anton', fontSize: story ? 34 : 28, height: 1.05, letterSpacing: 0.6)),
            SizedBox(height: story ? 14 : 8),
            Expanded(child: pair != null ? _photos(pair!) : _hero()),
            SizedBox(height: story ? 14 : 10),
            _grid(),
            SizedBox(height: story ? 16 : 10),
            _footer(),
          ]),
        ),
      )),
    );
  }

  Widget _photos(PhotoPair p) {
    Widget one(ReportPhoto photo, String label, bool after) => Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(fit: StackFit.expand, children: [
              Image.network(photo.url, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: const Color(0xFF1F1F1F), child: const Icon(Icons.person, color: _grey, size: 48))),
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: after ? lime : ink.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(8)),
                  child: Text('$label · ${_short(photo.date)}', style: TextStyle(color: after ? ink : Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                ),
              ),
            ]),
          ),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      one(p.before, tr('AVANT'), false),
      const SizedBox(width: 8),
      one(p.after, tr('APRÈS'), true),
    ]);
  }

  static String _short(String iso) {
    final d = DateTime.parse(iso);
    return frDate(d, weekday: false);
  }

  /// Sans photos : le chiffre phare du mois en très grand.
  String get _heroKind {
    final r = report;
    if (r.kgChange != null && r.kgChange != 0) return 'kg';
    if (r.waistChange != null && r.waistChange! < 0) return 'waist';
    return r.sessions > 0 ? 'sessions' : 'days';
  }

  Widget _hero() {
    final r = report;
    final (String value, String label) = switch (_heroKind) {
      'kg' => ('${signedNum(r.kgChange!)} KG', tr('sur la balance ce mois-ci')),
      'waist' => ('${signedNum(r.waistChange!)} CM', tr('de tour de taille ce mois-ci')),
      'sessions' => ('${r.sessions}', r.sessions > 1 ? tr('séances ce mois-ci') : tr('séance ce mois-ci')),
      _ => ('${r.activeDays}', tr('jours suivis ce mois-ci')),
    };
    return Container(
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(16), border: Border.all(color: lime.withValues(alpha: 0.5))),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FittedBox(child: Text(value, style: const TextStyle(fontFamily: 'Anton', fontSize: 72, color: lime, height: 1))),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: _grey, fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _grid() {
    final s = stats;
    Widget tile((String, String) x) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              FittedBox(child: Text(x.$1, style: const TextStyle(fontFamily: 'Anton', fontSize: 20, color: lime, height: 1.1))),
              const SizedBox(height: 2),
              Text(x.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _grey, fontSize: 9, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    final rows = <List<(String, String)>>[for (var i = 0; i < s.length; i += 3) s.sublist(i, (i + 3).clamp(0, s.length))];
    return Column(children: [
      for (final row in rows)
        Row(children: [
          for (final x in row) tile(x),
          for (var i = row.length; i < 3; i++) const Expanded(child: SizedBox()),
        ]),
    ]);
  }

  Widget _footer() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: lime, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(
                code == null ? tr('Coach IA, repas marocains et séances') : (days == 1 ? tr('Mon code : 1 jour offert') : tr('Mon code : $days jours offerts')),
                style: const TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w700),
              ),
              Text(siteUrl.replaceFirst('https://', ''), style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 9)),
            ]),
          ),
          if (code != null)
            Text(code!, key: const Key('report-card-code'), style: const TextStyle(fontFamily: 'Anton', fontSize: 22, color: ink, letterSpacing: 2, height: 1.1)),
        ]),
      );
}
