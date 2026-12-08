// Guides illustrés : se peser, prendre ses mensurations, photos de la semaine, matériel.
import 'package:coach212/l10n/l10n.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../services/session.dart';
import 'common.dart';

// ---------------------------------------------------------------------------
// Silhouette dessinée (aucune image à télécharger)
// ---------------------------------------------------------------------------

/// Les 4 vues des photos de la semaine.
enum BodyView {
  face('face', 'Face'),
  dos('dos', 'Dos'),
  gauche('gauche', 'Côté gauche'),
  droite('droite', 'Côté droit');

  const BodyView(this.id, this.labelFr);
  final String id;
  final String labelFr;
  String get label => tr(labelFr);

  /// Les anciennes photos « profil » comptent comme côté droit.
  static BodyView? fromPose(String? pose) => switch (pose) {
        'face' => BodyView.face,
        'dos' => BodyView.dos,
        'gauche' => BodyView.gauche,
        'droite' || 'profil' => BodyView.droite,
        _ => null,
      };
}

/// Endroits où passer le mètre ruban.
enum MeasureSpot {
  neck('Cou', 0.205, 0.43, 0.57),
  chest('Poitrine', 0.32, 0.28, 0.72),
  waist('Taille (nombril)', 0.47, 0.36, 0.64),
  hips('Hanches', 0.60, 0.33, 0.67),
  arm('Bras', 0.36, 0.73, 0.84),
  thigh('Cuisse', 0.72, 0.36, 0.50);

  const MeasureSpot(this.labelFr, this.y, this.x1, this.x2);
  final String labelFr;
  String get label => tr(labelFr);
  final double y;
  final double x1;
  final double x2;
}

class BodyFigure extends StatelessWidget {
  const BodyFigure({super.key, this.view = BodyView.face, this.spot, this.height = 220, this.color});
  final BodyView view;
  final MeasureSpot? spot;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: height * 0.55,
      height: height,
      child: CustomPaint(painter: _BodyPainter(view, spot, color ?? (dark ? const Color(0xFF3A4256) : const Color(0xFFD9D0C3)))),
    );
  }
}

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.view, this.spot, this.fill);
  final BodyView view;
  final MeasureSpot? spot;
  final Color fill;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Paint()..color = fill;
    final side = view == BodyView.gauche || view == BodyView.droite;
    // Le côté gauche face à l'objectif : le nez pointe vers la gauche de l'image.
    if (view == BodyView.droite) {
      canvas.save();
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    Offset p(double x, double y) => Offset(x * w, y * h);

    if (!side) {
      // Tête et cou
      canvas.drawCircle(p(0.5, 0.11), 0.075 * h, body);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.44 * w, 0.17 * h, 0.56 * w, 0.23 * h), const Radius.circular(4)), body);
      // Tronc
      final torso = Path()
        ..moveTo(0.28 * w, 0.24 * h)
        ..quadraticBezierTo(0.5 * w, 0.215 * h, 0.72 * w, 0.24 * h)
        ..quadraticBezierTo(0.70 * w, 0.40 * h, 0.64 * w, 0.48 * h)
        ..quadraticBezierTo(0.68 * w, 0.56 * h, 0.67 * w, 0.63 * h)
        ..lineTo(0.33 * w, 0.63 * h)
        ..quadraticBezierTo(0.32 * w, 0.56 * h, 0.36 * w, 0.48 * h)
        ..quadraticBezierTo(0.30 * w, 0.40 * h, 0.28 * w, 0.24 * h)
        ..close();
      canvas.drawPath(torso, body);
      // Bras légèrement écartés
      for (final dir in [-1.0, 1.0]) {
        final x = dir < 0 ? 0.27 : 0.73;
        final arm = Path()
          ..moveTo(x * w, 0.25 * h)
          ..lineTo((x + dir * 0.06) * w, 0.25 * h)
          ..lineTo((x + dir * 0.15) * w, 0.58 * h)
          ..lineTo((x + dir * 0.08) * w, 0.59 * h)
          ..close();
        canvas.drawPath(arm, body);
      }
      // Jambes
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.34 * w, 0.60 * h, 0.49 * w, 0.98 * h), const Radius.circular(8)), body);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.51 * w, 0.60 * h, 0.66 * w, 0.98 * h), const Radius.circular(8)), body);
      final mark = Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      if (view == BodyView.face) {
        canvas.drawCircle(p(0.5, 0.47), 2, Paint()..color = Colors.white.withValues(alpha: 0.7)); // nombril
      } else {
        canvas.drawLine(p(0.5, 0.25), p(0.5, 0.58), mark); // colonne
      }
    } else {
      // Profil : tête, nez, tronc étroit, un bras, jambes superposées.
      canvas.drawCircle(p(0.5, 0.11), 0.075 * h, body);
      final nose = Path()
        ..moveTo(0.5 * w - 0.07 * h, 0.10 * h)
        ..lineTo(0.5 * w - 0.095 * h, 0.125 * h)
        ..lineTo(0.5 * w - 0.065 * h, 0.13 * h)
        ..close();
      canvas.drawPath(nose, body);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.45 * w, 0.17 * h, 0.56 * w, 0.23 * h), const Radius.circular(4)), body);
      final torso = Path()
        ..moveTo(0.40 * w, 0.24 * h)
        ..quadraticBezierTo(0.33 * w, 0.32 * h, 0.38 * w, 0.40 * h)
        ..quadraticBezierTo(0.36 * w, 0.50 * h, 0.40 * w, 0.62 * h)
        ..lineTo(0.64 * w, 0.62 * h)
        ..quadraticBezierTo(0.68 * w, 0.52 * h, 0.62 * w, 0.40 * h)
        ..quadraticBezierTo(0.64 * w, 0.28 * h, 0.58 * w, 0.24 * h)
        ..close();
      canvas.drawPath(torso, body);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.42 * w, 0.60 * h, 0.60 * w, 0.98 * h), const Radius.circular(8)), body);
      final arm = Paint()..color = Color.lerp(fill, Colors.black, 0.15)!;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0.45 * w, 0.25 * h, 0.56 * w, 0.58 * h), const Radius.circular(8)), arm);
      // Flèche qui montre le sens du regard
      final arrow = Paint()
        ..color = electric
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p(0.30, 0.04), p(0.12, 0.04), arrow);
      canvas.drawLine(p(0.12, 0.04), p(0.17, 0.02), arrow);
      canvas.drawLine(p(0.12, 0.04), p(0.17, 0.06), arrow);
    }
    if (view == BodyView.droite) canvas.restore();

    // Repère de mesure
    final sp = spot;
    if (sp != null) {
      final line = Paint()
        ..color = electric
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      final a = p(sp.x1 - 0.03, sp.y), b = p(sp.x2 + 0.03, sp.y);
      canvas.drawLine(a, b, line);
      canvas.drawCircle(a, 4, Paint()..color = electric);
      canvas.drawCircle(b, 4, Paint()..color = electric);
      canvas.drawCircle(Offset((a.dx + b.dx) / 2, a.dy), 10, Paint()..color = electric.withValues(alpha: 0.25));
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.view != view || old.spot != spot || old.fill != fill;
}

// ---------------------------------------------------------------------------
// Écran des guides
// ---------------------------------------------------------------------------

class GuidesScreen extends StatelessWidget {
  const GuidesScreen({super.key, this.initialTab = 0, this.profile});
  final int initialTab;
  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Guides')),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(icon: Icon(Icons.monitor_weight_outlined), text: tr('Se peser')),
            Tab(icon: Icon(Icons.straighten), text: tr('Mensurations')),
            Tab(icon: Icon(Icons.photo_camera_outlined), text: tr('Photos')),
            Tab(icon: Icon(Icons.fitness_center), text: tr('Matériel')),
          ]),
        ),
        body: TabBarView(children: [
          const _WeighGuide(),
          const _MeasureGuide(),
          const _PhotoGuide(),
          _EquipmentGuide(profile: profile),
        ]),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.title, this.text, {this.color});
  final IconData icon;
  final String title;
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(icon, color: color ?? stepsColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(text),
              ]),
            ),
          ]),
        ),
      );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.title, required this.text, required this.art});
  final String title;
  final String text;
  final Widget art;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(text, style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          const SizedBox(width: 12),
          art,
        ]),
      );
}

class _WeighGuide extends StatelessWidget {
  const _WeighGuide();
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        _Hero(
          title: tr('Bien se peser'),
          text: tr('Toujours dans les mêmes conditions : c\'est la tendance qui compte, pas un chiffre isolé.'),
          art: Icon(Icons.monitor_weight, color: electric, size: 72),
        ),
        _Tip(Icons.wb_twilight, tr('Le matin, au réveil'), tr('Après être passé aux toilettes, avant de boire ou de manger. Pendant le Ramadan : au réveil, avant le shour.')),
        _Tip(Icons.checkroom, tr('Même tenue'), tr('Sans vêtements ou en sous-vêtements, toujours la même chose.')),
        _Tip(Icons.grid_on, tr('Sol dur et plat'), tr('Carrelage ou parquet, jamais sur un tapis. Toujours la même balance, au même endroit.')),
        _Tip(Icons.accessibility_new, tr('Pieds bien placés'), tr('Pieds au centre du plateau, poids réparti sur les deux jambes, regard droit devant, sans bouger.')),
        _Tip(Icons.calendar_month, tr('3 à 4 fois par semaine'), tr('Coach212 calcule une moyenne : plus tu te pèses régulièrement, plus la tendance est fiable.')),
        _Tip(Icons.waves, tr('Pas de panique'), tr('Le poids varie de 0,5 à 2 kg d\'un jour à l\'autre (eau, sel, glucides, cycle, digestion). Regarde la courbe orange, pas le point du jour.'), color: accent),
      ]);
}

class _MeasureGuide extends StatelessWidget {
  const _MeasureGuide();

  static Map<MeasureSpot, String> get steps => {
    MeasureSpot.neck: tr('Juste sous la pomme d\'Adam, ruban légèrement incliné vers l\'avant. Regarde droit devant, épaules relâchées.'),
    MeasureSpot.chest: tr('Au niveau des mamelons, bras le long du corps, après une expiration normale.'),
    MeasureSpot.waist: tr('Au niveau du nombril, ventre relâché : ne le rentre pas. Mesure à la fin d\'une expiration normale.'),
    MeasureSpot.hips: tr('À l\'endroit le plus large des fesses, pieds joints.'),
    MeasureSpot.arm: tr('À mi-chemin entre l\'épaule et le coude, bras relâché le long du corps. Toujours le même bras.'),
    MeasureSpot.thigh: tr('À mi-hauteur entre le pli de l\'aine et le genou, jambe relâchée. Toujours la même jambe.'),
  };

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        _Hero(
          title: tr('Prendre ses mensurations'),
          text: tr('Une fois par semaine, le même jour, le matin. Le ruban est bien à plat, ajusté sans serrer : la peau ne doit pas plisser.'),
          art: Icon(Icons.straighten, color: electric, size: 72),
        ),
        _Tip(Icons.repeat, tr('Mesure deux fois'), tr('Si les deux mesures diffèrent de plus de 0,5 cm, mesure une troisième fois et garde la moyenne.')),
        _Tip(Icons.calculate, tr('% de masse grasse'), tr('Cou + taille (+ hanches pour les femmes) suffisent pour calculer ton pourcentage de gras (méthode US Navy).')),
        const SizedBox(height: 8),
        for (final e in steps.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                BodyFigure(spot: e.key, height: 150),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Pill(e.key.label, icon: Icons.straighten, color: stepsColor),
                    const SizedBox(height: 8),
                    Text(e.value),
                  ]),
                ),
              ]),
            ),
          ),
      ]);
}

class _PhotoGuide extends StatelessWidget {
  const _PhotoGuide();
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        _Hero(
          title: tr('Photos de la semaine'),
          text: tr('4 photos à chaque bilan : face, dos, côté gauche et côté droit. Elles montrent ce que la balance ne voit pas.'),
          art: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final v in BodyView.values) BodyFigure(view: v, height: 70, color: Colors.white.withValues(alpha: 0.85)),
          ]),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final v in BodyView.values)
                Column(children: [
                  BodyFigure(view: v, height: 110),
                  const SizedBox(height: 6),
                  Text(v.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                ]),
            ]),
          ),
        ),
        _Tip(Icons.light_mode, tr('Même lumière'), tr('Face à une fenêtre en journée, ou toujours le même éclairage. Pas de lumière forte au-dessus de la tête.')),
        _Tip(Icons.crop_portrait, tr('Même cadrage'), tr('Téléphone à hauteur de la taille, à 2 ou 3 mètres, en vertical. Corps entier, de la tête aux pieds.')),
        _Tip(Icons.timer, tr('Minuterie ou trépied'), tr('Pose le téléphone (trépied, étagère) et utilise la minuterie de 10 secondes, ou demande à quelqu\'un.')),
        _Tip(Icons.checkroom, tr('Tenue près du corps'), tr('Short et brassière ou t-shirt ajusté, toujours la même tenue. Fond neutre (mur clair).')),
        _Tip(Icons.accessibility_new, tr('Posture naturelle'), tr('Debout, détendu, ne contracte pas. De face et de dos : bras légèrement écartés. De côté : bras le long du corps.')),
        _Tip(Icons.lock, tr('Privé'), tr('Tes photos restent privées : seuls toi et ton Coach IA les voyez.'), color: waterColor),
      ]);
}

class _EquipmentGuide extends StatelessWidget {
  const _EquipmentGuide({this.profile});
  final Profile? profile;

  @override
  Widget build(BuildContext context) {
    final mine = profile?.equipment.toSet() ?? {};
    Widget item(IconData icon, String name, String text, {Equipment? eq, bool needed = false}) => Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBadge(icon, color: needed ? stepsColor : waterColor, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (needed) Pill(tr('Indispensable'), color: stepsColor),
                    if (eq != null && mine.contains(eq)) Pill(tr('Dans ton profil'), icon: Icons.check, color: waterColor),
                  ]),
                  const SizedBox(height: 4),
                  Text(text),
                ]),
              ),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      SectionTitle(tr('Pour le suivi')),
      item(Icons.monitor_weight, tr('Pèse-personne numérique'), tr('Précis à 0,1 kg. Garde toujours le même, posé sur un sol dur.'), needed: true),
      item(Icons.straighten, tr('Mètre ruban souple'), tr('Ruban de couturière de 150 cm, non élastique, pour la taille, le cou, les hanches, les bras et les cuisses.'), needed: true),
      item(Icons.scale, tr('Balance de cuisine'), tr('Tes repas sont donnés en grammes : pèse les aliments crus les premières semaines pour apprendre les portions.'), needed: true),
      item(Icons.phone_android, tr('Support ou trépied pour téléphone'), tr('Pour des photos de la semaine toujours cadrées pareil. Une étagère et la minuterie suffisent aussi.')),
      item(Icons.water_drop, tr('Gourde graduée'), tr('Pour suivre facilement ton eau de la journée (1 verre = 250 ml).')),
      SectionTitle(tr('Pour l\'entraînement')),
      item(Icons.self_improvement, tr('Tapis de sol'), tr('Pour les exercices au sol, les abdos et les étirements. Utile à la maison comme en salle.')),
      item(Icons.fitness_center, tr('Haltères'), tr('Idéalement réglables (de 2 à 20 kg) : un seul achat pour tout le corps.'), eq: Equipment.halteres),
      item(Icons.linear_scale, tr('Élastiques'), tr('Légers, moyens et forts. Parfaits pour l\'échauffement, le dos et les fessiers, et pour voyager.'), eq: Equipment.elastiques),
      item(Icons.horizontal_rule, tr('Barre de traction'), tr('À fixer dans un encadrement de porte. Pour le dos et les bras ; avec un élastique pour t\'aider au début.'), eq: Equipment.barreTraction),
      item(Icons.weekend, tr('Banc'), tr('Plat ou inclinable : développé couché, rowing, step-ups, dips.'), eq: Equipment.banc),
      item(Icons.sports_handball, tr('Kettlebell'), tr('8 à 16 kg pour commencer : swings, squats gobelet, fentes.'), eq: Equipment.kettlebell),
      item(Icons.store, tr('Salle complète'), tr('Barres, machines et poulies : ton programme en profite pleinement.'), eq: Equipment.salleComplete),
      item(Icons.directions_run, tr('Chaussures de sport'), tr('Stables pour la musculation, amorties pour la marche et la course.')),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Photos de la semaine : 4 vues obligatoires pour le bilan
// ---------------------------------------------------------------------------

DateTime startOfWeek(DateTime d) => DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));

/// Photos de la semaine en cours, par vue.
Map<BodyView, Map<String, dynamic>> photosThisWeek(ClientData client) {
  final from = isoDate(startOfWeek(DateTime.now()));
  final out = <BodyView, Map<String, dynamic>>{};
  for (final p in client.photos) {
    if ((p['date'] as String).compareTo(from) < 0) continue;
    final v = BodyView.fromPose((p['data'] as Map)['pose'] as String?);
    if (v != null) out[v] = p;
  }
  return out;
}

class WeeklyPhotosScreen extends StatefulWidget {
  const WeeklyPhotosScreen({super.key, required this.client});
  final ClientData client;
  @override
  State<WeeklyPhotosScreen> createState() => _WeeklyPhotosScreenState();
}

class _WeeklyPhotosScreenState extends State<WeeklyPhotosScreen> {
  BodyView? busy;

  Future<void> _take(BodyView v) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text(tr('Photo : ${v.label}'), style: const TextStyle(fontWeight: FontWeight.w800))),
          ListTile(leading: const IconBadge(Icons.photo_camera), title: Text(tr('Prendre la photo')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const IconBadge(Icons.photo_library), title: Text(tr('Choisir dans la galerie')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1080, maxHeight: 1440, imageQuality: 75);
    if (file == null || !mounted) return;
    setState(() => busy = v);
    await guard(context, () async {
      final c = widget.client;
      final r = await c.api.uploadPhoto(c.uid, await file.readAsBytes(), file.name, isoDate(DateTime.now()), v.id);
      c.photos.add(r);
    }, success: tr('${v.label} : photo envoyée'));
    if (mounted) setState(() => busy = null);
  }

  Future<void> _delete(Map<String, dynamic> photo) async {
    if (await deleteProgressPhoto(context, widget.client, photo) && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final done = photosThisWeek(widget.client);
    final n = done.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Photos de la semaine')),
        actions: [
          IconButton(
            tooltip: tr('Guide photo'),
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuidesScreen(initialTab: 2))),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          RingProgress(value: n / 4, size: 56, stroke: 6, color: stepsColor, child: Text('$n/4', style: const TextStyle(fontWeight: FontWeight.w800))),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              n == 4 ? tr('C\'est complet : tu peux envoyer ton bilan.') : tr('Prends les 4 vues : face, dos, côté gauche et côté droit. Même lumière, même tenue que la semaine dernière.'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
          children: [
            for (final v in BodyView.values)
              _PhotoSlot(
                view: v,
                photo: done[v],
                busy: busy == v,
                onTap: busy == null ? () => _take(v) : null,
                onDelete: busy == null && done[v] != null ? () => _delete(done[v]!) : null,
              ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, n == 4),
          icon: Icon(n == 4 ? Icons.check : Icons.arrow_back),
          label: Text(n == 4 ? tr('Continuer mon bilan') : tr('Plus tard')),
        ),
      ]),
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({required this.view, required this.photo, required this.busy, this.onTap, this.onDelete});
  final BodyView view;
  final Map<String, dynamic>? photo;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final url = (photo?['data'] as Map?)?['url'] as String?;
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(fit: StackFit.expand, children: [
          if (url != null)
            Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => Center(child: BodyFigure(view: view, height: 150)))
          else
            Center(child: Padding(padding: const EdgeInsets.only(bottom: 30), child: BodyFigure(view: view, height: 150))),
          if (url != null && onDelete != null) Positioned(top: 6, right: 6, child: PhotoDeleteButton(onPressed: onDelete!)),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: (url != null ? Colors.black : cs.surface).withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Expanded(child: Text(view.label, style: TextStyle(fontWeight: FontWeight.w800, color: url != null ? Colors.white : null))),
                if (busy)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Icon(url != null ? Icons.check_circle : Icons.add_a_photo, color: url != null ? electric : cs.primary, size: 20),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}


// ---------------------------------------------------------------------------
// Suppression des photos de progression
// ---------------------------------------------------------------------------

/// Petit bouton « corbeille » posé sur une photo.
class PhotoDeleteButton extends StatelessWidget {
  const PhotoDeleteButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withValues(alpha: 0.55),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tr('Supprimer la photo'),
          visualDensity: VisualDensity.compact,
          iconSize: 20,
          icon: const Icon(Icons.delete_outline, color: Colors.white),
          onPressed: onPressed,
        ),
      );
}

/// Demande confirmation puis supprime la photo (serveur + téléphone). Renvoie true si elle a été supprimée.
Future<bool> deleteProgressPhoto(BuildContext context, ClientData client, Map<String, dynamic> photo) async {
  final data = photo['data'] as Map;
  final url = data['url'] as String?;
  final view = BodyView.fromPose(data['pose'] as String?);
  final date = DateTime.tryParse(photo['date'] as String? ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Supprimer cette photo ?')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (url != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 160,
              child: AspectRatio(aspectRatio: 3 / 4, child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image)))),
            ),
          ),
        const SizedBox(height: 8),
        Text([if (view != null) view.label, if (date != null) frDate(date, weekday: false)].join(' · '), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(tr('Elle est effacée définitivement de ton compte et ton coach ne la verra plus. Tes autres photos, ton poids et tes bilans ne changent pas.')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler'))),
        FilledButton(key: const Key('photo-delete-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Supprimer'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  var done = false;
  await guard(context, () async {
    await client.deletePhoto(photo['id'] as String);
    done = true;
  }, success: tr('Photo supprimée'));
  return done;
}

/// Toutes les photos de progression du client, de la plus récente à la plus ancienne, chacune supprimable.
class MyPhotosScreen extends StatelessWidget {
  const MyPhotosScreen({super.key, required this.client});
  final ClientData client;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: client,
        builder: (context, _) {
          final byDate = <String, List<Map<String, dynamic>>>{};
          for (final p in client.photos) {
            byDate.putIfAbsent(p['date'] as String, () => []).add(p);
          }
          final dates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));
          return Scaffold(
            appBar: AppBar(title: Text(tr('Mes photos'))),
            body: dates.isEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('Aucune photo pour le moment.'), textAlign: TextAlign.center)))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Text(tr('Touche la corbeille pour supprimer une photo.'), style: Theme.of(context).textTheme.bodySmall),
                    for (final d in dates) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 8),
                        child: Text(frDate(DateTime.parse(d)), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      GridView.count(
                        crossAxisCount: 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3 / 4,
                        children: [
                          for (final p in byDate[d]!)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(fit: StackFit.expand, children: [
                                Image.network((p['data'] as Map)['url'] as String? ?? '', fit: BoxFit.cover, errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image))),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    color: Colors.black54,
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Text(BodyView.fromPose((p['data'] as Map)['pose'] as String?)?.label ?? '',
                                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
                                  ),
                                ),
                                Positioned(top: 2, right: 2, child: PhotoDeleteButton(onPressed: () => deleteProgressPhoto(context, client, p))),
                              ]),
                            ),
                        ],
                      ),
                    ],
                  ]),
          );
        },
      );
}
