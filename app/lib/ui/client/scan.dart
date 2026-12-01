// Scan de produits (code-barres) : fiche Limpide, ajout au journal, vérification du panier.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/scan.dart';
import '../../services/api.dart';
import '../../services/session.dart';
import '../common.dart';

final _barcodeRe = RegExp(r'^\d{8,14}$');

Color alertColor(ScanAlert a) => switch (a) {
  ScanAlert.rouge => Colors.red,
  ScanAlert.orange => accent,
  ScanAlert.ok => Colors.green,
};
IconData alertIcon(ScanAlert a) => switch (a) {
  ScanAlert.rouge => Icons.dangerous,
  ScanAlert.orange => Icons.warning_amber,
  ScanAlert.ok => Icons.check_circle,
};

/// Ouvre la caméra (ou la saisie manuelle) et renvoie le code-barres lu.
Future<String?> scanBarcode(BuildContext context) =>
    Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ScannerPage()));

/// Scanner un produit puis afficher sa fiche (ajout au journal possible).
Future<void> scanAndShow(BuildContext context, ClientData client, DateTime date) async {
  final code = await scanBarcode(context);
  if (code == null || !context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => ProductSheet(client: client, code: code, date: date),
  );
}

class ScannerPage extends StatelessWidget {
  const ScannerPage({super.key});

  /// Désactivé dans les tests (pas de caméra).
  static bool cameraEnabled = true;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Scanner un produit'))),
        body: SafeArea(child: BarcodeView(onCode: (code) => Navigator.pop(context, code))),
      );
}

/// Caméra qui lit le code-barres, avec saisie à la main en dessous.
class BarcodeView extends StatefulWidget {
  const BarcodeView({super.key, required this.onCode});
  final ValueChanged<String> onCode;
  @override
  State<BarcodeView> createState() => _BarcodeViewState();
}

class _BarcodeViewState extends State<BarcodeView> {
  final _manual = TextEditingController();
  MobileScannerController? _controller;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (ScannerPage.cameraEnabled) {
      _controller = MobileScannerController(formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE]);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _manual.dispose();
    super.dispose();
  }

  void _finish(String code) {
    if (_done) return;
    _done = true;
    widget.onCode(code);
  }

  @override
  Widget build(BuildContext context) {
    final manualOk = _barcodeRe.hasMatch(_manual.text.trim());
    return Column(
      children: [
        if (_controller != null)
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MobileScanner(
                      controller: _controller,
                      onDetect: (capture) {
                        for (final b in capture.barcodes) {
                          final v = b.rawValue?.trim() ?? '';
                          if (_barcodeRe.hasMatch(v)) return _finish(v);
                        }
                      },
                      errorBuilder: (context, error) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            error.errorCode == MobileScannerErrorCode.permissionDenied
                                ? tr('Accès à la caméra refusé. Autorise-le dans les réglages, ou tape le code ci-dessous.')
                                : tr('Caméra indisponible${kIsWeb ? ' dans ce navigateur' : ''}. Tape le code ci-dessous.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Container(
                        width: 280,
                        height: 160,
                        decoration: BoxDecoration(
                          border: Border.all(color: brand, width: 3),
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    Positioned(bottom: 16, child: Pill(tr('Vise le code-barres du produit'), color: brand)),
                  ],
                ),
              ),
            ),
          )
        else
          const Expanded(child: Center(child: Icon(Icons.qr_code_scanner, size: 96))),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('manual-barcode'),
                  controller: _manual,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr('Ou tape le code-barres'), hintText: '6111…', prefixIcon: Icon(Icons.keyboard)),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (v) => _barcodeRe.hasMatch(v.trim()) ? _finish(v.trim()) : null,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: manualOk ? () => _finish(_manual.text.trim()) : null, child: Text(tr('Valider'))),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bandeau d'alerte (rouge / orange / vert) avec les raisons.
class AlertBanner extends StatelessWidget {
  const AlertBanner({super.key, required this.alert, required this.reasons, this.title});
  final ScanAlert alert;
  final List<String> reasons;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = alertColor(alert);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(alertIcon(alert), color: c),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title ?? alert.label,
                  style: TextStyle(fontWeight: FontWeight.bold, color: c),
                ),
              ),
            ],
          ),
          for (final r in reasons) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $r')),
        ],
      ),
    );
  }
}

class ProductSheet extends StatefulWidget {
  const ProductSheet({super.key, required this.client, required this.code, required this.date});
  final ClientData client;
  final String code;
  final DateTime date;
  @override
  State<ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<ProductSheet> {
  Map<String, dynamic>? _result;
  String? _error;
  final _grams = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _error = null;
      _result = null;
    });
    try {
      final r = await widget.client.api.scanProduct(widget.client.uid, widget.code, refresh: refresh);
      final g = defaultGrams(r['product'] as Map<String, dynamic>);
      _grams.text = g == g.roundToDouble() ? '${g.round()}' : '$g';
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : tr('Erreur : $e'));
    }
  }

  Future<void> _add(Map<String, dynamic> p, Map<String, dynamic> alert) async {
    final g = double.tryParse(_grams.text.replaceAll(',', '.'));
    if (g == null || g <= 0) return toast(context, tr('Indique une quantité en grammes.'));
    if (ScanAlert.of(alert['level']) == ScanAlert.rouge) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.dangerous, color: Colors.red),
          title: Text(tr('Produit à éviter pour toi')),
          content: Text(tr('${((alert['reasons'] as List?) ?? []).join('\n')}\n\nTon Coach IA en tiendra compte si tu l\'ajoutes quand même.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Ajouter quand même')),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final name = [p['name'] ?? tr('Produit ${p['code']}'), if ((p['brand'] as String?)?.isNotEmpty ?? false) p['brand']].join(' · ');
    await guard(
      context,
      () => widget.client.logFood(widget.date, name: name, macros: scanMacros(p, g), grams: g, scan: scanRecord(p, alert)),
      success: tr('Ajouté au journal'),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (_, scroll) {
        if (_error != null) {
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.all(24),
            children: [
              const Icon(Icons.search_off, size: 48),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: t.titleMedium),
              Text(tr('Code ${widget.code}'), textAlign: TextAlign.center, style: t.bodySmall),
              const SizedBox(height: 16),
              Center(
                child: FilledButton.tonalIcon(onPressed: () => _load(refresh: true), icon: const Icon(Icons.refresh), label: Text(tr('Réessayer'))),
              ),
            ],
          );
        }
        if (_result == null) return const Center(child: CircularProgressIndicator());
        final p = _result!['product'] as Map<String, dynamic>;
        final alert = (_result!['alert'] as Map?)?.cast<String, dynamic>() ?? const {};
        final level = ScanAlert.of(alert['level']);
        final verdict = p['verdict'] as Map?;
        final n = p['nutrition_100g'] as Map?;
        final halal = p['halal'] as Map?;
        final additives = ((p['additives'] as List?) ?? []).cast<Map>().where((a) => ((a['points'] as num?) ?? 0) < 0).take(5).toList();
        final approx = ((_result!['approximations'] as List?) ?? []).cast<String>();
        String v(String k, [String unit = 'g']) => n?[k] == null ? '–' : '${(n![k] as num).toStringAsFixed((n[k] as num) >= 10 ? 0 : 1).replaceAll('.', ',')} $unit';

        return ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                if (p['image'] is String)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      p['image'] as String,
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(width: 72, height: 72, child: Icon(Icons.inventory_2)),
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p['name'] as String? ?? tr('Produit ${p['code']}'), style: t.titleMedium),
                      Text([p['brand'], p['quantity']].whereType<String>().where((s) => s.isNotEmpty).join(' · '), style: t.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (p['kind'] == 'cosmetic')
              AlertBanner(
                alert: ScanAlert.orange,
                reasons: ['Ce produit n\'est pas un aliment : il ne peut pas aller au journal.'],
                title: tr('Produit non alimentaire'),
              )
            else
              AlertBanner(
                alert: level,
                reasons: ((alert['reasons'] as List?) ?? []).cast<String>(),
                title: level == ScanAlert.ok ? (verdict?['title'] as String? ?? tr('Rien à signaler pour toi')) : null,
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (p['score'] != null) InfoChip(Icons.speed, tr('Note ${p['score']}/100 · ${p['rating_label'] ?? p['rating']}')),
                if (p['nutriscore'] != null) InfoChip(Icons.label, tr('Nutri-Score ${p['nutriscore']}')),
                if (p['nova'] != null) InfoChip(Icons.factory, 'NOVA ${p['nova']}${p['nova'] == 4 ? ' (ultra-transformé)' : ''}'),
                if (halal != null)
                  InfoChip(
                    Icons.verified_user,
                    halalLabels[halal['status']] ?? (halal['label'] as String? ?? ''),
                    color: switch (halal['status']) {
                      'not_halal' => Colors.red,
                      'doubtful' => accent,
                      'certified' => Colors.green,
                      _ => null,
                    },
                  ),
              ],
            ),
            if (n != null) ...[
              SectionTitle(tr('Pour 100 g')),
              Text(
                tr('${v('energy_kcal', 'kcal')} · protéines ${v('proteins')} · glucides ${v('carbohydrates')} (sucres ${v('sugars')}) · lipides ${v('fat')} · sel ${v('salt')}'),
              ),
            ],
            if (additives.isNotEmpty) ...[
              SectionTitle(tr('Additifs à surveiller')),
              for (final a in additives) Text('• ${a['code']} ${a['name'] ?? ''}${a['risk'] != null ? ' : ${a['risk']}' : ''}', style: t.bodySmall),
            ],
            for (final a in approx)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(a, style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              ),
            const SizedBox(height: 16),
            if (canLog(p))
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: TextField(
                      key: const Key('scan-grams'),
                      controller: _grams,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('Quantité'), suffixText: 'g'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(onPressed: () => _add(p, alert), icon: const Icon(Icons.add), label: Text(tr('Ajouter au journal'))),
                  ),
                ],
              )
            else if (p['kind'] != 'cosmetic')
              Text(tr('Valeurs nutritionnelles manquantes : ajoute plutôt l\'aliment depuis la liste.'), style: t.bodySmall),
            const SizedBox(height: 8),
            Text(tr('Données Open Food Facts (ODbL), analyse Limpide.'), style: t.bodySmall, textAlign: TextAlign.center),
          ],
        );
      },
    );
  }
}

/// Vérification d'un panier : jusqu'à 20 produits scannés, puis analyse et résumé.
class BasketPage extends StatefulWidget {
  const BasketPage({super.key, required this.client});
  final ClientData client;
  @override
  State<BasketPage> createState() => _BasketPageState();
}

class _BasketPageState extends State<BasketPage> {
  final _codes = <String>[];
  Map<String, dynamic>? _result;
  bool _busy = false;

  Future<void> _scan() async {
    final code = await scanBarcode(context);
    if (code == null || !mounted) return;
    if (_codes.contains(code)) return toast(context, tr('Déjà dans le panier'));
    setState(() {
      _codes.add(code);
      _result = null;
    });
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    await guard(context, () async {
      final r = await widget.client.checkBasket(_codes);
      if (mounted) setState(() => _result = r);
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final products = ((_result?['products'] as List?) ?? []).cast<Map<String, dynamic>>();
    final s = (_result?['summary'] as Map?)?.cast<String, dynamic>();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Vérifier mon panier'))),
      floatingActionButton: s == null && _codes.length < 20
          ? FloatingActionButton.extended(onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: Text(tr('Scanner')))
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (s != null)
            _Summary(summary: s)
          else
            Text(
              tr('Scanne les produits de ton panier (jusqu\'à 20), puis lance l\'analyse : note moyenne, produits à éviter, ultra-transformés, halal et allergènes.'),
              style: t.bodyMedium,
            ),
          const SizedBox(height: 8),
          if (s == null)
            for (final c in _codes)
              ListTile(
                dense: true,
                leading: const Icon(Icons.qr_code_2),
                title: Text(c),
                trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _codes.remove(c))),
              )
          else
            for (final e in products) _BasketRow(product: e['product'] as Map<String, dynamic>, alert: (e['alert'] as Map?)?.cast<String, dynamic>()),
          const SizedBox(height: 12),
          if (s == null)
            FilledButton.icon(
              onPressed: _codes.isEmpty || _busy ? null : _check,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.fact_check),
              label: Text(tr('Analyser le panier (${_codes.length}/20)')),
            )
          else
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _codes.clear();
                _result = null;
              }),
              icon: const Icon(Icons.restart_alt),
              label: Text(tr('Nouveau panier')),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.summary});
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final avg = summary['averageScore'] as num?;
    final r = (summary['ratings'] as Map?) ?? {};
    List<Map> l(String k) => ((summary[k] as List?) ?? []).cast<Map>();
    final avoid = l('avoid'), ultra = l('ultraProcessed'), notHalal = l('notHalal'), doubtful = l('doubtfulHalal');
    final allergens = ((summary['allergens'] as List?) ?? []).cast<String>();
    final notFound = ((summary['notFound'] as List?) ?? []).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  avg == null ? '–' : '$avg',
                  style: t.displaySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: avg == null
                        ? null
                        : avg >= 50
                        ? Colors.green
                        : avg >= 25
                        ? accent
                        : Colors.red,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Note moyenne du panier sur 100\n${summary['analysed']} produits analysés${notFound > 0 ? ', $notFound introuvable${notFound > 1 ? 's' : ''}' : ''}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                InfoChip(Icons.star, '${r['excellent'] ?? 0} excellent', color: Colors.green),
                InfoChip(Icons.thumb_up, '${r['bon'] ?? 0} bon', color: Colors.lightGreen),
                InfoChip(Icons.remove_circle_outline, tr('${r['mediocre'] ?? 0} médiocre'), color: accent),
                InfoChip(Icons.thumb_down, '${r['mauvais'] ?? 0} mauvais', color: Colors.red),
              ],
            ),
            if (avoid.isNotEmpty) ...[
              const SizedBox(height: 8),
              AlertBanner(
                alert: ScanAlert.rouge,
                title: tr('${avoid.length} à éviter pour toi'),
                reasons: [for (final a in avoid) '${a['name']} : ${((a['reasons'] as List?) ?? []).take(1).join()}'],
              ),
            ],
            const SizedBox(height: 8),
            if (ultra.isNotEmpty) Text(tr('Ultra-transformés (NOVA 4) : ${ultra.map((e) => e['name']).join(', ')}')),
            if (notHalal.isNotEmpty) Text(tr('Non halal : ${notHalal.map((e) => e['name']).join(', ')}'), style: const TextStyle(color: Colors.red)),
            if (doubtful.isNotEmpty) Text(tr('Halal douteux : ${doubtful.map((e) => e['name']).join(', ')}'), style: const TextStyle(color: accent)),
            if (allergens.isNotEmpty) Text(tr('Tes allergènes présents : ${allergens.join(', ')}'), style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    );
  }
}

class _BasketRow extends StatelessWidget {
  const _BasketRow({required this.product, required this.alert});
  final Map<String, dynamic> product;
  final Map<String, dynamic>? alert;

  @override
  Widget build(BuildContext context) {
    if (product['found'] == false) {
      return ListTile(dense: true, leading: const Icon(Icons.help_outline), title: Text(tr('Produit introuvable')), subtitle: Text('${product['code']}'));
    }
    final a = ScanAlert.of(alert?['level']);
    return ListTile(
      dense: true,
      leading: Icon(alertIcon(a), color: alertColor(a)),
      title: Text(product['name'] as String? ?? '${product['code']}'),
      subtitle: Text(
        [
          if (product['score'] != null) '${product['score']}/100',
          if (product['nutriscore'] != null) tr('Nutri-Score ${product['nutriscore']}'),
          if (product['nova'] != null) 'NOVA ${product['nova']}',
          ...((alert?['reasons'] as List?) ?? []).take(1).cast<String>(),
        ].join(' · '),
      ),
    );
  }
}

/// Pastille d'un produit scanné dans le journal (couleur de l'alerte + note).
class ScanBadge extends StatelessWidget {
  const ScanBadge({super.key, required this.scan});
  final Map scan;

  @override
  Widget build(BuildContext context) {
    final a = ScanAlert.of(scan['alert']);
    return Tooltip(
      message: [a.label, ...((scan['reasons'] as List?) ?? []).cast<String>()].join('\n'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(alertIcon(a), color: alertColor(a), size: 20),
          if (scan['score'] != null) Text('${scan['score']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
