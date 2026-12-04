// « Mes analyses » : analyses de sang, scan DEXA, test InBody et plis cutanés.
// Le client importe des photos ou un PDF ; l'IA recopie les valeurs ; l'app montre ce qui est à
// surveiller (avec renvoi vers le médecin) et propose les changements du profil, un par un.
// Le document n'est pas gardé : seules les valeurs validées le sont (visibles par le client et son coach).
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:coach212/l10n/l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health_import.dart';
import '../../core/models.dart';
import '../../services/api.dart';
import '../../services/session.dart';
import '../common.dart';

String _today() => isoDate(clock.now());

Color levelColor(LabLevel l) => switch (l) {
      LabLevel.ok => mint,
      LabLevel.info => waterColor,
      LabLevel.attention => saffron,
      LabLevel.alerte => Colors.red,
    };

IconData kindIcon(String k) => switch (k) {
      'analyses' => Icons.bloodtype,
      'dexa' => Icons.accessibility_new,
      'plis' => Icons.straighten,
      _ => Icons.monitor_weight,
    };

/// Bandeau « parles-en à ton médecin ».
class DoctorBanner extends StatelessWidget {
  const DoctorBanner({super.key, required this.urgent});
  final bool urgent;
  @override
  Widget build(BuildContext context) {
    final c = urgent ? Colors.red : saffron;
    final (bg, fg) = tinted(context, c);
    return Container(
      key: const Key('doctor-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.local_hospital, color: fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            urgent
                ? tr('Certaines valeurs sont nettement hors normes : prends rendez-vous avec ton médecin rapidement. Coach212 adapte tes repas, mais ne remplace pas un avis médical.')
                : tr('Certaines valeurs sont à surveiller : parles-en à ton médecin à ta prochaine visite. Coach212 adapte tes repas, mais ne remplace pas un avis médical.'),
            style: TextStyle(color: fg, fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}

/// Une valeur d'analyse avec son interprétation.
class LabTile extends StatelessWidget {
  const LabTile({super.key, required this.lab, required this.sex, this.onTap, this.showTip = false});
  final LabValue lab;
  final Sex sex;
  final VoidCallback? onTap;
  final bool showTip;
  @override
  Widget build(BuildContext context) {
    final s = labStatus(lab, sex);
    final tip = showTip && s.level != LabLevel.ok ? labFoodTip(lab.key) : '';
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Icon(s.level == LabLevel.ok ? Icons.check_circle : Icons.error, color: levelColor(s.level)),
      title: Text(lab.name),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (lab.ref.isNotEmpty) Text(tr('Référence : ${lab.ref}')),
        if (s.message.isNotEmpty) Text(s.message, style: TextStyle(color: levelColor(s.level), fontWeight: FontWeight.w600)),
        if (tip.isNotEmpty) Text(tip),
      ]),
      trailing: Text('${fmtValue(lab.value)} ${lab.unit}', style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}

// ---------------------------------------------------------------------------
// Écran « Mes analyses ».

class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key, required this.client, this.coachView = false});
  final ClientData client;
  final bool coachView;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: client,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(tr('Mes analyses'))),
          body: _body(context),
        ),
      );

  Widget _body(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = client.profile!;
    final docs = [for (final r in client.healthDocs) (r, HealthDoc.fromJson(r['data'] as Map))];
    HealthDoc? latestOf(String k) => docs.where((d) => d.$2.kind == k).map((d) => d.$2).lastOrNull;
    final analyses = latestOf('analyses');
    final flagged = analyses == null ? <LabValue>[] : analyses.labs.where((l) => labStatus(l, p.sex).level != LabLevel.ok).toList();
    final urgent = flagged.any((l) => labStatus(l, p.sex).level == LabLevel.alerte);
    final lastWaist = client.measurements.reversed.map((m) => (m['data'] as Map)['waist']).whereType<num>().firstOrNull;

    return ListView(padding: const EdgeInsets.all(16), children: [
      if (!coachView) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Ton coach lit tes analyses'), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(tr('Importe tes analyses de sang, un scan DEXA ou un test InBody (photo ou PDF). L\'app lit les valeurs, te montre ce qui est à surveiller et te propose de mettre ton profil à jour : rien ne change sans ton accord.')),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  key: const Key('health-import'),
                  icon: const Icon(Icons.upload_file),
                  label: Text(tr('Importer un document')),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HealthImportPage(client: client))),
                ),
                OutlinedButton.icon(
                  key: const Key('skinfold-open'),
                  icon: const Icon(Icons.straighten),
                  label: Text(tr('Mesurer mes plis cutanés')),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SkinfoldPage(client: client))),
                ),
              ]),
            ]),
          ),
        ),
      ],
      if (docs.isEmpty)
        Padding(padding: const EdgeInsets.all(16), child: Text(tr('Aucune analyse pour le moment.'), textAlign: TextAlign.center)),

      // ---------- Analyses de sang ----------
      if (analyses != null) ...[
        SectionTitle(tr('Analyses du ${frShortDate(analyses.date)}')),
        if (flagged.isNotEmpty) ...[DoctorBanner(urgent: urgent), const SizedBox(height: 8)],
        Card(
          child: Column(children: [
            if (flagged.isEmpty)
              ListTile(leading: const Icon(Icons.check_circle, color: mint), title: Text(tr('Toutes les valeurs lues sont dans les normes.'))),
            for (final l in flagged) LabTile(lab: l, sex: p.sex, showTip: true),
            if (analyses.labs.length > flagged.length)
              ExpansionTile(
                title: Text(tr('Valeurs normales (${analyses.labs.length - flagged.length})')),
                children: [for (final l in analyses.labs.where((l) => !flagged.contains(l))) LabTile(lab: l, sex: p.sex)],
              ),
          ]),
        ),
      ],

      // ---------- Composition corporelle ----------
      if (docs.any((d) => d.$2.kind != 'analyses') || lastWaist != null) SectionTitle(tr('Composition corporelle')),
      for (final k in const ['dexa', 'plis', 'inbody'])
        if (latestOf(k) != null) _BodyCard(kind: k, docs: [for (final d in docs) if (d.$2.kind == k) d.$2], sex: p.sex),
      if (lastWaist != null) _WaistCard(waistCm: lastWaist.toDouble(), heightCm: p.heightCm),
      if (p.bodyFat != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            tr('Calories calculées sur ta masse maigre (${p.bodyFat!.pct.toStringAsFixed(1).replaceAll('.', ',')} % de masse grasse, ${docKindLabel(p.bodyFat!.source)} du ${frShortDate(p.bodyFat!.date)}).'),
            style: t.bodySmall,
          ),
        ),

      // ---------- Historique ----------
      if (docs.isNotEmpty) ...[
        SectionTitle(tr('Historique')),
        Card(
          child: Column(children: [
            for (final (r, d) in docs.reversed)
              ListTile(
                leading: IconBadge(kindIcon(d.kind), color: d.kind == 'analyses' ? Colors.red : waterColor),
                title: Text('${docKindLabel(d.kind)} · ${frShortDate(d.date)}'),
                subtitle: Text(_summary(d), maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: coachView
                    ? null
                    : IconButton(
                        tooltip: tr('Supprimer'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(context, r['id'] as String),
                      ),
                onTap: () => _detail(context, d, p.sex),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Text(
        tr('Tes documents ne sont pas gardés : seules les valeurs que tu valides le sont, visibles par toi et ton coach. Tu peux les supprimer à tout moment.'),
        style: t.bodySmall,
      ),
      const SizedBox(height: 24),
    ]);
  }

  String _summary(HealthDoc d) {
    if (d.kind == 'analyses') return d.labs.map((l) => '${l.name} ${fmtValue(l.value)} ${l.unit}').join(' · ');
    return [
      if (d['bodyFatPct'] != null) tr('${fmtValue(d['bodyFatPct']!)} % MG'),
      if (d['muscleKg'] != null) tr('${fmtValue(d['muscleKg']!)} kg de muscle'),
      if (d['leanMassKg'] != null) tr('${fmtValue(d['leanMassKg']!)} kg de masse maigre'),
      if (d['weightKg'] != null) '${fmtValue(d['weightKg']!)} kg',
    ].join(' · ');
  }

  Future<void> _delete(BuildContext context, String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Supprimer ce document ?')),
        content: Text(tr('Les valeurs disparaissent de « Mes analyses ». Ton profil et tes mesures ne changent pas.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Supprimer'))),
        ],
      ),
    );
    if (ok == true && context.mounted) await guard(context, () => client.deleteHealthDoc(id), success: tr('Supprimé'));
  }

  void _detail(BuildContext context, HealthDoc d, Sex sex) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
            Text('${docKindLabel(d.kind)} · ${frShortDate(d.date)}', style: Theme.of(ctx).textTheme.titleLarge),
            if (d.source.isNotEmpty) Text(d.source),
            if (reliabilityLabel(d.kind).isNotEmpty) Text(reliabilityLabel(d.kind)),
            const SizedBox(height: 8),
            for (final e in d.body.entries) _bodyRow(e.key, e.value),
            for (final l in d.labs) LabTile(lab: l, sex: sex, showTip: true),
          ]),
        ),
      );
}

Widget _bodyRow(String k, double v, {VoidCallback? onTap}) {
  final (label, unit) = bodyFields[k] ?? (k, '');
  return ListTile(
    dense: true,
    onTap: onTap,
    title: Text(tr(label)),
    trailing: Text('${fmtValue(v)} $unit'.trim(), style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}

class _BodyCard extends StatelessWidget {
  const _BodyCard({required this.kind, required this.docs, required this.sex});
  final String kind;
  final List<HealthDoc> docs;
  final Sex sex;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = docs.last;
    final prev = docs.length > 1 ? docs[docs.length - 2] : null;
    final delta = prev == null ? const <String, double>{} : bodyDelta(prev, last);
    final bf = last['bodyFatPct'];
    String signed(double v, String unit) => '${v > 0 ? '+' : ''}${fmtValue(v)} $unit';
    final nextTest = DateTime.parse(last.date).add(Duration(days: 7 * retestWeeks(kind)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(kindIcon(kind), color: waterColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${docKindLabel(kind)} · ${frShortDate(last.date)}', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(reliabilityLabel(kind), style: t.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (bf != null) InfoChip(Icons.percent, tr('${fmtValue(bf)} % MG · ${bodyFatCategory(sex, bf)}')),
            if (last['muscleKg'] != null) InfoChip(Icons.fitness_center, tr('${fmtValue(last['muscleKg']!)} kg de muscle')),
            if (last['leanMassKg'] != null) InfoChip(Icons.accessibility_new, tr('${fmtValue(last['leanMassKg']!)} kg de masse maigre')),
            if (last['visceralFat'] != null) InfoChip(Icons.warning_amber, tr('Viscérale : niveau ${fmtValue(last['visceralFat']!)}')),
            if (last['vatG'] != null) InfoChip(Icons.warning_amber, tr('Viscérale : ${fmtValue(last['vatG']!)} g')),
            if (last['boneTScore'] != null) InfoChip(Icons.healing, tr('Os : T-score ${fmtValue(last['boneTScore']!)}')),
          ]),
          if (prev != null && delta.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(tr('Depuis le ${frShortDate(prev.date)}'), style: t.labelLarge),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (delta['bodyFatPct'] != null) Pill(tr('MG ${signed(delta['bodyFatPct']!, '%')}'), color: delta['bodyFatPct']! <= 0 ? mint : saffron),
              if (delta['muscleKg'] != null) Pill(tr('Muscle ${signed(delta['muscleKg']!, 'kg')}'), color: delta['muscleKg']! >= 0 ? mint : saffron),
              if (delta['leanMassKg'] != null) Pill(tr('Masse maigre ${signed(delta['leanMassKg']!, 'kg')}'), color: delta['leanMassKg']! >= 0 ? mint : saffron),
              if (delta['weightKg'] != null) Pill(tr('Poids ${signed(delta['weightKg']!, 'kg')}')),
            ]),
            if (kind == 'inbody')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tr('Un écart de moins de 1 % de masse grasse entre deux tests InBody n\'est pas significatif.'), style: t.bodySmall),
              ),
          ],
          if (last['boneTScore'] != null && last['boneTScore']! <= -1) ...[
            const SizedBox(height: 8),
            Text(
              last['boneTScore']! <= -2.5
                  ? tr('T-score de -2,5 ou moins : densité osseuse basse, à voir avec ton médecin. Le renforcement musculaire et les sauts aident les os.')
                  : tr('T-score entre -1 et -2,5 : densité osseuse un peu basse. Musculation, calcium et vitamine D aident les os.'),
              style: TextStyle(color: saffron, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 8),
          Text(tr('Prochain test conseillé : ${frShortDate(isoDate(nextTest))}, dans les mêmes conditions.'), style: t.bodySmall),
        ]),
      ),
    );
  }
}

class _WaistCard extends StatelessWidget {
  const _WaistCard({required this.waistCm, required this.heightCm});
  final double waistCm;
  final double heightCm;
  @override
  Widget build(BuildContext context) {
    final r = waistToHeight(waistCm, heightCm);
    final (level, label) = waistToHeightLabel(r);
    return Card(
      child: ListTile(
        key: const Key('waist-height'),
        leading: IconBadge(Icons.straighten, color: levelColor(level)),
        title: Text(tr('Tour de taille / taille : ${r.toStringAsFixed(2).replaceAll('.', ',')}')),
        subtitle: Text(tr('$label. Repère simple et fiable du gras du ventre (tour de taille ${fmtValue(waistCm)} cm).')),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Import d'un document.

class HealthImportPage extends StatefulWidget {
  const HealthImportPage({super.key, required this.client, this.initialDoc});
  final ClientData client;
  /// Pour les tests et les captures : document déjà lu.
  final Map<String, dynamic>? initialDoc;
  @override
  State<HealthImportPage> createState() => _HealthImportPageState();
}

class _HealthImportPageState extends State<HealthImportPage> {
  String _kind = 'analyses';
  final List<(Uint8List, String)> _pages = [];
  bool _pdf = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  HealthDoc? _doc;
  List<ProfileChange> _changes = [];
  /// Lignes d'analyses écartées par le client (mal lues).
  final Set<int> _dropped = {};

  ClientData get client => widget.client;
  Profile get profile => client.profile!;

  @override
  void initState() {
    super.initState();
    if (widget.initialDoc != null) _setDoc(HealthDoc.fromJson(widget.initialDoc!));
  }

  void _setDoc(HealthDoc d) {
    if (d.date.isEmpty) d.date = _today();
    _doc = d;
    _dropped.clear();
    _recompute();
  }

  String? get _lastWeightDate => client.measurements.reversed.where((m) => (m['data'] as Map)['weight'] is num).map((m) => m['date'] as String).firstOrNull;

  void _recompute() {
    final d = _doc!;
    final kept = HealthDoc(kind: d.kind, date: d.date, source: d.source, body: d.body, labs: [for (var i = 0; i < d.labs.length; i++) if (!_dropped.contains(i)) d.labs[i]]);
    final old = {for (final c in _changes) c.label: c.selected};
    _changes = proposeChanges(profile, kept, lastWeightDate: _lastWeightDate, today: _today());
    for (final c in _changes) {
      if (old.containsKey(c.label)) c.selected = old[c.label]!;
    }
  }

  HealthDoc get _kept {
    final d = _doc!;
    return HealthDoc(kind: d.kind, date: d.date, source: d.source, body: d.body, labs: [for (var i = 0; i < d.labs.length; i++) if (!_dropped.contains(i)) d.labs[i]]);
  }

  Future<void> _camera(ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final files = await ImagePicker().pickMultiImage(maxWidth: 2200, maxHeight: 2200, imageQuality: 85, limit: 4);
        for (final f in files.take(4 - _pages.length)) {
          _pages.add((await f.readAsBytes(), f.name));
        }
      } else {
        final f = await ImagePicker().pickImage(source: source, maxWidth: 2200, maxHeight: 2200, imageQuality: 85);
        if (f != null) _pages.add((await f.readAsBytes(), f.name));
      }
      _pdf = false;
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) toast(context, tr('Impossible d\'ouvrir les photos : $e'));
    }
  }

  Future<void> _pickPdf() async {
    try {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
      if (f == null) return;
      final bytes = await f.xFile.readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        if (mounted) toast(context, tr('PDF trop lourd (10 Mo max.)'));
        return;
      }
      setState(() {
        _pages
          ..clear()
          ..add((bytes, f.name));
        _pdf = true;
      });
    } catch (e) {
      if (mounted) toast(context, tr('Impossible d\'ouvrir le fichier : $e'));
    }
  }

  Future<void> _read() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await client.api.readHealthDoc(client.uid, _pages, _kind);
      final d = HealthDoc.fromJson(r);
      if (!d.readable) {
        _error = d.note.isNotEmpty ? d.note : tr('Document illisible : reprends une photo nette, bien éclairée, page entière.');
      } else {
        _setDoc(d);
      }
    } catch (e) {
      _error = e is ApiException ? e.message : tr('Erreur : $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final d = _kept;
    final chosen = _changes.where((c) => c.selected).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Valider ?')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Les valeurs seront gardées dans « Mes analyses ».')),
          const SizedBox(height: 8),
          if (chosen.isEmpty) Text(tr('Ton profil ne change pas.')),
          for (final c in chosen) Text('• ${c.label} : ${c.proposed}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
          FilledButton(key: const Key('health-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Valider'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    final applied = applyChanges(profile, d, _changes, today: _today());
    var done = false;
    await guard(context, () async {
      await client.saveHealthDoc(d.toJson(),
          profile: chosen.any((c) => c.kind != ChangeKind.weighIn && c.kind != ChangeKind.composition) ? applied.profile : null,
          measurement: applied.measurement);
      done = true;
    }, success: chosen.isEmpty ? tr('Analyses enregistrées') : tr('Profil mis à jour'));
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.pop(context);
  }

  Future<void> _editValue({required String title, required double value, required void Function(double) onSave}) async {
    final ctrl = TextEditingController(text: fmtValue(value));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(helperText: tr('Corrige si la valeur a été mal lue.')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.').trim())), child: Text(tr('Enregistrer'))),
        ],
      ),
    );
    if (v != null) setState(() => onSave(v));
  }

  @override
  Widget build(BuildContext context) {
    final d = _doc;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Importer un document'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: d != null
              ? FilledButton.icon(
                  key: const Key('health-save'),
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(_changes.any((c) => c.selected)
                      ? tr('Valider et mettre à jour (${_changes.where((c) => c.selected).length})')
                      : tr('Enregistrer sans changer mon profil')),
                )
              : FilledButton.icon(
                  key: const Key('health-read'),
                  onPressed: _pages.isEmpty || _loading ? null : _read,
                  icon: const Icon(Icons.document_scanner),
                  label: Text(tr('Lire le document')),
                ),
        ),
      ),
      body: d == null ? _pick(context) : _review(context, d),
    );
  }

  Widget _pick(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tips = switch (_kind) {
      'dexa' => tr('Le compte rendu DEXA est la référence pour la masse grasse, le muscle et les os. Le PDF du centre d\'imagerie est idéal.'),
      'inbody' => tr('InBody et les balances à impédance donnent une estimation (±4 à 5 % de masse grasse). Pour comparer deux tests : même appareil, le matin, à jeun, vessie vide, sans sport ni douche chaude avant, et les femmes hors période de règles.'),
      _ => tr('Analyses de sang du laboratoire (PDF ou photos des pages de résultats). Idéalement faites à jeun.'),
    };
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(tr('Quel document ?'), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'analyses', icon: const Icon(Icons.bloodtype), label: Text(tr('Analyses'))),
          ButtonSegment(value: 'dexa', icon: const Icon(Icons.accessibility_new), label: Text(tr('DEXA'))),
          ButtonSegment(value: 'inbody', icon: const Icon(Icons.monitor_weight), label: Text(tr('InBody'))),
        ],
        selected: {_kind},
        onSelectionChanged: (s) => setState(() => _kind = s.first),
      ),
      const SizedBox(height: 12),
      Text(tips),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (!kIsWeb)
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera),
            label: Text(tr('Prendre en photo')),
            onPressed: _pages.length >= 4 || _loading ? null : () => _camera(ImageSource.camera),
          ),
        OutlinedButton.icon(
          icon: const Icon(Icons.photo_library),
          label: Text(tr('Photos (4 pages max.)')),
          onPressed: _pages.length >= 4 || _loading ? null : () => _camera(ImageSource.gallery),
        ),
        OutlinedButton.icon(
          key: const Key('health-pdf'),
          icon: const Icon(Icons.picture_as_pdf),
          label: Text(tr('Fichier PDF')),
          onPressed: _loading ? null : _pickPdf,
        ),
      ]),
      const SizedBox(height: 12),
      if (_pages.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < _pages.length; i++)
            InputChip(
              avatar: Icon(_pdf ? Icons.picture_as_pdf : Icons.image),
              label: Text(_pdf ? _pages[i].$2 : tr('Page ${i + 1}')),
              onDeleted: _loading ? null : () => setState(() => _pages.removeAt(i)),
            ),
        ]),
      if (_loading)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(tr('Lecture attentive des valeurs… (jusqu\'à une minute)'), textAlign: TextAlign.center),
          ]),
        ),
      if (_error != null)
        Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!, style: t.titleMedium?.copyWith(color: Colors.red))),
      const SizedBox(height: 24),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.lock, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            tr('Ton document est lu par l\'IA puis effacé : il n\'est pas gardé. Seules les valeurs que tu valides sont enregistrées, visibles par toi et ton coach. Coach212 ne pose pas de diagnostic.'),
            style: t.bodySmall,
          ),
        ),
      ]),
    ]);
  }

  Widget _review(BuildContext context, HealthDoc d) {
    final t = Theme.of(context).textTheme;
    final p = profile;
    final labs = [for (var i = 0; i < d.labs.length; i++) if (!_dropped.contains(i)) (i, d.labs[i])];
    final levels = [for (final (_, l) in labs) labStatus(l, p.sex).level];
    final seeDoctor = levels.any((l) => l == LabLevel.attention || l == LabLevel.alerte);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        IconBadge(kindIcon(d.kind), color: d.kind == 'analyses' ? Colors.red : waterColor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(docKindLabel(d.kind), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            if (d.source.isNotEmpty) Text(d.source),
          ]),
        ),
        TextButton.icon(
          icon: const Icon(Icons.event),
          label: Text(frShortDate(d.date)),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: DateTime.tryParse(d.date) ?? clock.now(),
              firstDate: DateTime(2000),
              lastDate: clock.now(),
            );
            if (picked == null) return;
            setState(() {
              d.date = isoDate(picked);
              _recompute();
            });
          },
        ),
      ]),
      if (reliabilityLabel(d.kind).isNotEmpty) Text(reliabilityLabel(d.kind), style: t.bodySmall),
      if (d.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(d.note, style: TextStyle(color: saffron, fontWeight: FontWeight.w600))),
      const SizedBox(height: 8),
      Text(tr('Vérifie les valeurs lues : touche une valeur pour la corriger.'), style: t.bodySmall),
      if (seeDoctor) ...[const SizedBox(height: 8), DoctorBanner(urgent: levels.contains(LabLevel.alerte))],
      if (d.body.isNotEmpty) ...[
        SectionTitle(tr('Valeurs lues')),
        Card(
          child: Column(children: [
            for (final e in d.body.entries)
              _bodyRow(e.key, e.value, onTap: () => _editValue(
                    title: tr(bodyFields[e.key]!.$1),
                    value: e.value,
                    onSave: (v) {
                      d.body[e.key] = v;
                      _recompute();
                    },
                  )),
          ]),
        ),
      ],
      if (labs.isNotEmpty) ...[
        SectionTitle(tr('Résultats (${labs.length})')),
        Card(
          child: Column(children: [
            for (final (i, l) in labs)
              Row(children: [
                Expanded(
                  child: LabTile(
                    lab: l,
                    sex: p.sex,
                    showTip: true,
                    onTap: () => _editValue(
                      title: l.name,
                      value: l.value,
                      onSave: (v) {
                        final std = l.std == null || l.value == 0 ? null : l.std! * v / l.value;
                        d.labs[i] = LabValue(key: l.key, name: l.name, value: v, unit: l.unit, ref: l.ref, flag: l.flag, std: std, stdUnit: l.stdUnit);
                        _recompute();
                      },
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Retirer (mal lu)'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    _dropped.add(i);
                    _recompute();
                  }),
                ),
              ]),
          ]),
        ),
      ],
      SectionTitle(tr('Ton profil')),
      if (_changes.isEmpty)
        Text(tr('Rien à changer dans ton profil : les valeurs seront seulement gardées dans « Mes analyses ».'))
      else ...[
        Text(tr('Coche ce que tu veux mettre à jour. Les maladies ne sont jamais cochées d\'avance : c\'est ton choix, idéalement avec l\'avis de ton médecin.'), style: t.bodySmall),
        const SizedBox(height: 8),
        for (final c in _changes)
          Card(
            child: SwitchListTile(
              key: Key('change-${c.kind.name}-${c.condition?.name ?? c.note ?? ''}'),
              value: c.selected,
              onChanged: (v) => setState(() => c.selected = v),
              title: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 4),
                Row(children: [
                  Flexible(child: Text(c.current, style: const TextStyle(decoration: TextDecoration.lineThrough))),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward, size: 16)),
                  Flexible(child: Text(c.proposed, style: const TextStyle(fontWeight: FontWeight.w800))),
                ]),
                if (c.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.why)),
              ]),
            ),
          ),
      ],
      const SizedBox(height: 24),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Plis cutanés guidés.

class SkinfoldPage extends StatefulWidget {
  const SkinfoldPage({super.key, required this.client});
  final ClientData client;
  @override
  State<SkinfoldPage> createState() => _SkinfoldPageState();
}

class _SkinfoldPageState extends State<SkinfoldPage> {
  int _count = 3;
  final Map<Skinfold, TextEditingController> _ctrls = {for (final s in Skinfold.values) s: TextEditingController()};
  bool _useForCalories = true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Profile get profile => widget.client.profile!;
  List<Skinfold> get _sites => skinfoldSites(profile.sex, _count);
  double? _mm(Skinfold s) => double.tryParse(_ctrls[s]!.text.replaceAll(',', '.').trim());

  double? get _result {
    final folds = [for (final s in _sites) _mm(s)];
    if (folds.any((f) => f == null)) return null;
    return skinfoldBodyFat(sex: profile.sex, age: profile.age, foldsMm: folds.cast<double>());
  }

  Future<void> _save() async {
    final bf = _result!;
    final today = _today();
    final doc = HealthDoc(kind: 'plis', date: today, source: tr('$_count plis (Jackson-Pollock)'), body: {'bodyFatPct': bf, 'weightKg': widget.client.currentWeight ?? profile.weightKg});
    final changes = proposeChanges(profile, doc, lastWeightDate: today, today: today);
    for (final c in changes) {
      c.selected = switch (c.kind) {
        ChangeKind.bodyFat => _useForCalories,
        ChangeKind.composition => true,
        _ => false,
      };
    }
    final applied = applyChanges(profile, doc, changes, today: today);
    final json = doc.toJson()..['folds'] = {for (final s in _sites) s.name: _mm(s)};
    setState(() => _saving = true);
    var done = false;
    await guard(context, () async {
      await widget.client.saveHealthDoc(json, profile: _useForCalories ? applied.profile : null, measurement: applied.measurement);
      done = true;
    }, success: tr('Mesure enregistrée'));
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bf = _result;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Plis cutanés'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const Key('skinfold-save'),
            onPressed: bf == null || _saving ? null : _save,
            icon: const Icon(Icons.check),
            label: Text(bf == null ? tr('Remplis tous les plis') : tr('Enregistrer · ${fmtValue(bf)} % de masse grasse')),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('Avec une pince à plis (environ 50 DH), mesure à droite du corps, debout et détendu. Pince la peau et le gras entre le pouce et l\'index, pose la pince 1 cm à côté, lis après 2 secondes. Fais 2 prises par site et note la moyenne. Idéalement, quelqu\'un d\'autre mesure, toujours la même personne.')),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 3, label: Text(tr('3 plis (rapide)'))),
            ButtonSegment(value: 7, label: Text(tr('7 plis (plus précis)'))),
          ],
          selected: {_count},
          onSelectionChanged: (s) => setState(() => _count = s.first),
        ),
        const SizedBox(height: 8),
        for (final s in _sites)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.label, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Text(s.how, style: t.bodySmall),
                  ]),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 90,
                  child: TextField(
                    key: Key('fold-${s.name}'),
                    controller: _ctrls[s],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(suffixText: 'mm', isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ]),
            ),
          ),
        if (bf != null) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('${fmtValue(bf)} % de masse grasse'), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                Text(bodyFatCategory(profile.sex, bf)),
                Text(reliabilityLabel('plis'), style: t.bodySmall),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _useForCalories,
                  onChanged: (v) => setState(() => _useForCalories = v ?? false),
                  title: Text(tr('Calculer mes calories sur ma masse maigre')),
                  subtitle: Text(tr('Plus juste que le calcul selon le poids, surtout si tu es musclé ou en surpoids.')),
                ),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(tr('Refais la mesure toutes les 4 semaines, à la même heure, avant le sport.'), style: t.bodySmall),
      ]),
    );
  }
}
