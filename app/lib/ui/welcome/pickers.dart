// Contrôles interactifs du questionnaire d'accueil : règle graduée qu'on fait glisser, grand
// chiffre, cartes à choisir, échelle d'émojis, verres d'eau, jauge d'IMC.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../common.dart';

/// Couleur d'accent lisible sur le fond : citron en sombre, noir en clair.
Color accentOn(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? lime : ink;

/// Règle graduée qu'on fait défiler du doigt : la valeur est sous le trait central.
/// En vertical, les grandes valeurs sont en haut (comme une toise).
class RulerPicker extends StatefulWidget {
  const RulerPicker({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.majorEvery = 10,
    this.gap = 12,
    this.axis = Axis.horizontal,
    this.extent = 86,
    this.label,
  });
  final double value;
  final double min;
  final double max;
  final double step;
  /// Une grande graduation (avec son nombre) toutes les [majorEvery] graduations.
  final int majorEvery;
  /// Écart entre deux graduations (pixels).
  final double gap;
  final Axis axis;
  /// Hauteur de la règle (largeur en vertical).
  final double extent;
  final String Function(double)? label;
  final ValueChanged<double> onChanged;

  @override
  State<RulerPicker> createState() => _RulerPickerState();
}

class _RulerPickerState extends State<RulerPicker> {
  late final ScrollController c = ScrollController(initialScrollOffset: _index(widget.value) * widget.gap);
  late int last = _index(widget.value);
  bool _snapping = false;

  int get count => ((widget.max - widget.min) / widget.step).round() + 1;
  int _index(double v) => ((v.clamp(widget.min, widget.max) - widget.min) / widget.step).round();
  double _valueAt(int i) {
    final v = widget.min + i * widget.step;
    return double.parse(v.toStringAsFixed(2));
  }

  @override
  void initState() {
    super.initState();
    c.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(RulerPicker old) {
    super.didUpdateWidget(old);
    // Valeur changée de l'extérieur (boutons − et +) : la règle suit.
    final i = _index(widget.value);
    if (i != last && c.hasClients) {
      last = i;
      c.animateTo(i * widget.gap, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
    }
  }

  void _onScroll() {
    final i = (c.offset / widget.gap).round().clamp(0, count - 1);
    if (i == last) return;
    last = i;
    HapticFeedback.selectionClick();
    widget.onChanged(_valueAt(i));
  }

  bool _onEnd(ScrollEndNotification n) {
    if (_snapping) return false;
    final target = (c.offset / widget.gap).round().clamp(0, count - 1) * widget.gap;
    if ((c.offset - target).abs() > 0.5) {
      _snapping = true;
      Future.microtask(() async {
        if (c.hasClients) await c.animateTo(target, duration: const Duration(milliseconds: 140), curve: Curves.easeOut);
        _snapping = false;
      });
    }
    return false;
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final horizontal = widget.axis == Axis.horizontal;
    final tickColor = cs.onSurface.withValues(alpha: dark ? 0.45 : 0.35);
    final fade = Theme.of(context).scaffoldBackgroundColor;
    Widget tick(BuildContext context, int i) {
      // Graduations calées sur les valeurs rondes (20, 25, 30… et pas 14, 19, 24…).
      final k = i + (widget.min / widget.step).round();
      final major = k % widget.majorEvery == 0;
      final mid = widget.majorEvery.isEven && k % (widget.majorEvery ~/ 2) == 0;
      final len = widget.extent * (major ? 0.46 : (mid ? 0.32 : 0.2));
      final line = Container(
        width: horizontal ? (major ? 3 : 2) : len,
        height: horizontal ? len : (major ? 3 : 2),
        decoration: BoxDecoration(color: major ? cs.onSurface.withValues(alpha: 0.8) : tickColor, borderRadius: BorderRadius.circular(2)),
      );
      final text = major
          ? OverflowBox(
              maxWidth: 80,
              maxHeight: 40,
              child: Text(widget.label?.call(_valueAt(i)) ?? _valueAt(i).toStringAsFixed(0),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.onSurface.withValues(alpha: 0.75))),
            )
          : null;
      return horizontal
          ? Column(mainAxisAlignment: MainAxisAlignment.start, children: [
              line,
              const SizedBox(height: 8),
              SizedBox(height: 18, child: text),
            ])
          : Row(mainAxisAlignment: MainAxisAlignment.start, children: [
              line,
              const SizedBox(width: 8),
              SizedBox(width: 34, child: text),
            ]);
    }

    return LayoutBuilder(builder: (context, box) {
      final side = (horizontal ? box.maxWidth : box.maxHeight) / 2 - widget.gap / 2;
      final list = NotificationListener<ScrollEndNotification>(
        onNotification: _onEnd,
        child: ListView.builder(
          controller: c,
          scrollDirection: widget.axis,
          reverse: !horizontal,
          physics: const BouncingScrollPhysics(),
          padding: horizontal ? EdgeInsets.symmetric(horizontal: side) : EdgeInsets.symmetric(vertical: side),
          itemExtent: widget.gap,
          itemCount: count,
          itemBuilder: tick,
        ),
      );
      final indicator = IgnorePointer(
        child: Align(
          alignment: horizontal ? Alignment.topCenter : Alignment.centerLeft,
          child: Container(
            width: horizontal ? 4 : widget.extent * 0.52,
            height: horizontal ? widget.extent * 0.52 : 4,
            decoration: BoxDecoration(
              color: accentOn(context),
              borderRadius: BorderRadius.circular(4),
              boxShadow: [BoxShadow(color: lime.withValues(alpha: 0.6), blurRadius: 12)],
            ),
          ),
        ),
      );
      // Bords estompés pour donner de la profondeur.
      final edges = IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
              end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
              colors: [fade, fade.withValues(alpha: 0), fade.withValues(alpha: 0), fade],
              stops: const [0, 0.22, 0.78, 1],
            ),
          ),
        ),
      );
      return SizedBox(
        height: horizontal ? widget.extent : null,
        width: horizontal ? null : widget.extent,
        child: Stack(fit: StackFit.expand, children: [list, edges, indicator]),
      );
    });
  }
}

/// Grand chiffre (police du logo) avec son unité sur une pastille citron.
class BigValue extends StatelessWidget {
  const BigValue(this.value, this.unit, {super.key, this.size = 76});
  final String value;
  final String unit;
  final double size;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(value, style: TextStyle(fontFamily: 'Anton', fontSize: size, height: 1, color: Theme.of(context).colorScheme.onSurface)),
          const SizedBox(width: 8),
          Container(
            margin: EdgeInsets.only(bottom: size * 0.1),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: lime, borderRadius: BorderRadius.circular(10)),
            child: Text(unit, style: const TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ],
      );
}

/// Bouton rond − ou + pour régler finement une valeur.
class StepButton extends StatelessWidget {
  const StepButton(this.icon, this.onTap, {super.key});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.onSurface.withValues(alpha: 0.07),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(padding: const EdgeInsets.all(12), child: Icon(icon, size: 22)),
      ),
    );
  }
}

/// Carte à choisir (émoji ou icône, titre, sous-titre), qui s'illumine une fois choisie.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.selected, required this.onTap, required this.title, this.emoji, this.icon, this.subtitle, this.big = false});
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String? emoji;
  final IconData? icon;
  final String? subtitle;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final card = dark ? const Color(0xFF151515) : Colors.white;
    final fg = selected ? ink : cs.onSurface;
    return AnimatedScale(
      scale: selected ? 1.0 : 0.97,
      duration: const Duration(milliseconds: 180),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? lime : card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? lime : cs.outlineVariant.withValues(alpha: dark ? 0.3 : 0.5), width: 1.5),
          boxShadow: selected ? [BoxShadow(color: lime.withValues(alpha: dark ? 0.35 : 0.5), blurRadius: 18, offset: const Offset(0, 6))] : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: big ? 22 : 14),
              child: big
                  ? Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (emoji != null) Text(emoji!, style: const TextStyle(fontSize: 44)),
                      if (icon != null) Icon(icon, size: 56, color: fg),
                      const SizedBox(height: 10),
                      Text(title, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: fg)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: fg.withValues(alpha: 0.7))),
                      ],
                    ])
                  : Row(children: [
                      if (emoji != null) Text(emoji!, style: const TextStyle(fontSize: 26)),
                      if (icon != null) Icon(icon, size: 26, color: fg),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: fg)),
                          if (subtitle != null)
                            Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: fg.withValues(alpha: 0.7))),
                        ]),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: selected
                            ? const Icon(Icons.check_circle, key: ValueKey(1), color: ink)
                            : Icon(Icons.circle_outlined, key: const ValueKey(0), color: cs.outlineVariant),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Échelle d'émojis (ressenti, stress, fatigue) : l'émoji choisi grossit, son nom s'affiche dessous.
class EmojiScale extends StatelessWidget {
  const EmojiScale({super.key, required this.emojis, required this.labels, required this.selected, required this.onChanged, this.keyPrefix});
  final List<String> emojis;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final String? keyPrefix;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        for (var i = 0; i < emojis.length; i++)
          GestureDetector(
            key: keyPrefix == null ? null : ValueKey('$keyPrefix-$i'),
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: i == selected ? 64 : 50,
              height: i == selected ? 64 : 50,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == selected ? lime : cs.onSurface.withValues(alpha: 0.06),
                boxShadow: i == selected ? [BoxShadow(color: lime.withValues(alpha: 0.5), blurRadius: 16)] : null,
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(fontSize: i == selected ? 32 : 24),
                child: Text(emojis[i]),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: Text(labels[selected], key: ValueKey(selected), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: cs.onSurface)),
      ),
    ]);
  }
}

/// Verres d'eau à toucher (1 verre = 250 ml).
class WaterGlasses extends StatelessWidget {
  const WaterGlasses({super.key, required this.count, required this.onChanged, this.max = 12});
  final int count;
  final int max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
      for (var i = 0; i < max; i++)
        GestureDetector(
          key: ValueKey('glass-$i'),
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(i + 1 == count ? i : i + 1);
          },
          child: AnimatedContainer(
            duration: Duration(milliseconds: 120 + 25 * i),
            width: 42,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12), top: Radius.circular(4)),
              border: Border.all(color: i < count ? waterColor : cs.outlineVariant, width: 2),
              gradient: i < count
                  ? LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [waterColor, waterColor.withValues(alpha: 0.55)], stops: const [0.2, 0.9])
                  : null,
            ),
            child: Icon(Icons.water_drop, size: 18, color: i < count ? Colors.white : cs.outlineVariant),
          ),
        ),
    ]);
  }
}

/// Jauge d'IMC colorée avec un curseur qui glisse.
class BmiGauge extends StatelessWidget {
  const BmiGauge({super.key, required this.bmi, required this.label});
  final double bmi;
  final String label;
  @override
  Widget build(BuildContext context) {
    final x = ((bmi - 15) / (40 - 15)).clamp(0.0, 1.0) * 2 - 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 30,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: const LinearGradient(colors: [waterColor, mint, mint, saffron, Color(0xFFE5484D)], stops: [0.1, 0.18, 0.4, 0.6, 0.85]),
            ),
          ),
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment(x, 0),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: ink, width: 3),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
    ]);
  }
}
