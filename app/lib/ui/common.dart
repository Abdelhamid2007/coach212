// Thème, accès à la session et petits composants réutilisés.
import 'package:coach212/l10n/l10n.dart';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dishes.dart';
import '../services/api.dart';
import '../services/session.dart';
import '../services/sounds.dart';

export '../core/models.dart' show isoDate;

class AppScope extends InheritedNotifier<AppSession> {
  const AppScope({super.key, required AppSession session, required super.child}) : super(notifier: session);
  static AppSession of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

// Identité Coach212 « Noir & Citron » (source : tool/brand/brand.mjs) :
// noir profond pour le sérieux, jaune citron pour l'énergie, cartes crème et puces pastel.
const lime = Color(0xFFD4FF00); // logo, boutons, anneaux, « 212 »
const ink = Color(0xFF0A0A0A); // textes, en-têtes, fond de l'icône
const inkDeep = Color(0xFF050505); // fonds sombres, écran de démarrage
const sand = Color(0xFFF3F1EC); // fond clair (crème)
const saffron = Color(0xFFF59E0B); // alertes, dépassements
const mint = Color(0xFF22A861); // réussite

// Puces pastel des macros (comme les étiquettes du plan repas).
const proteinColor = Color(0xFFFFB27A); // orange
const carbsColor = Color(0xFF7FD8F0); // cyan
const fatColor = Color(0xFFC3A6FF); // violet
const fiberColor = Color(0xFFA8E6A1); // vert

// Anciens noms, gardés pour tout le code existant : ils suivent la nouvelle identité.
const brandRed = lime;
const brandRedDeep = lime;
const brandRedBright = lime;
const electric = lime; // accent principal (anneaux, boutons)
const _electric = electric;
const navy = ink;
const navyDeep = inkDeep;
const brand = electric;
const accent = saffron; // alertes et calories dépassées
const waterColor = Color(0xFF2F80ED);
const stepsColor = mint;
const sleepColor = Color(0xFF7B61FF);

/// Dégradé noir, utilisé pour les en-têtes et les cartes « héros ».
const brandGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E1E1E), ink, inkDeep]);

/// Logo Coach212 (bras contracté et « 212 »), le même que l'icône de l'app et le favicon.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset('assets/brand/logo.png', width: size, height: size, filterQuality: FilterQuality.medium, semanticLabel: 'Coach212');
}

/// Logotype « COACH212 » : « COACH » dans la couleur du texte, « 212 » en citron
/// (sur fond clair : « 212 » noir surligné de citron, pour rester lisible).
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.size = 22, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(text: 'COACH'),
        Theme.of(context).brightness == Brightness.dark || color == Colors.white
            ? const TextSpan(text: '212', style: TextStyle(color: lime))
            : TextSpan(text: '212', style: TextStyle(color: ink, background: Paint()..color = lime)),
      ],
    ),
    style: TextStyle(fontFamily: 'Anton', fontSize: size, height: 1.1, letterSpacing: 0.6, color: color ?? Theme.of(context).colorScheme.onSurface),
  );
}

/// Logo et logotype côte à côte.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.size = 36, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandLogo(size: size),
      SizedBox(width: size * 0.3),
      BrandWordmark(size: size * 0.62, color: color),
    ],
  );
}

/// Thème de l'app. [accentColor] : couleur d'accent choisie par le coach (sinon le rouge Coach212).
ThemeData buildTheme(Brightness b, {int? accentColor}) {
  final dark = b == Brightness.dark;
  final custom = accentColor != null;
  // Citron sur les deux fonds, avec du texte noir dessus.
  final electric = custom ? Color(accentColor) : lime;
  // Teinte des éléments sélectionnés (menu du bas, puces, segments).
  final tint = electric.withValues(alpha: dark ? 0.25 : (custom ? 0.35 : 0.55));
  final onAccent = ThemeData.estimateBrightnessForColor(electric) == Brightness.dark ? Colors.white : navyDeep;
  final scheme = dark
      ? ColorScheme.fromSeed(
          seedColor: _electric,
          brightness: b,
          primary: electric,
          onPrimary: onAccent,
          secondary: electric,
          onSecondary: onAccent,
          secondaryContainer: Color.alphaBlend(electric.withValues(alpha: 0.2), inkDeep),
          onSecondaryContainer: electric,
          tertiary: accent,
          surface: inkDeep,
        )
      : ColorScheme.fromSeed(
          seedColor: _electric,
          brightness: b,
          primary: ink,
          onPrimary: Colors.white,
          secondary: electric,
          onSecondary: onAccent,
          secondaryContainer: Color.alphaBlend(electric.withValues(alpha: custom ? 0.25 : 0.35), Colors.white),
          onSecondaryContainer: navy,
          tertiary: accent,
          surface: sand,
        );
  final cardColor = dark ? const Color(0xFF151515) : Colors.white;
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final t = base.textTheme;
  final radius14 = BorderRadius.circular(14);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: t.copyWith(
      // Grands titres en Anton (police du logotype), comme les titres en capitales du site.
      headlineLarge: t.headlineLarge?.copyWith(fontFamily: 'Anton', fontWeight: FontWeight.w400, letterSpacing: 0.4),
      headlineMedium: t.headlineMedium?.copyWith(fontFamily: 'Anton', fontWeight: FontWeight.w400, letterSpacing: 0.4),
      headlineSmall: t.headlineSmall?.copyWith(fontFamily: 'Anton', fontWeight: FontWeight.w400, letterSpacing: 0.3),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.25 : 0.45)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1F1F1F) : const Color(0xFFEAE6DD),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: UnderlineInputBorder(borderRadius: radius14, borderSide: BorderSide.none),
      enabledBorder: UnderlineInputBorder(borderRadius: radius14, borderSide: BorderSide.none),
      focusedBorder: UnderlineInputBorder(borderRadius: radius14, borderSide: BorderSide(color: scheme.primary, width: 2)),
      errorBorder: UnderlineInputBorder(borderRadius: radius14, borderSide: BorderSide(color: scheme.error, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: electric,
        foregroundColor: onAccent,
        shape: RoundedRectangleBorder(borderRadius: radius14),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), shape: RoundedRectangleBorder(borderRadius: radius14)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 66,
      backgroundColor: cardColor,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tint,
      labelTextStyle: WidgetStatePropertyAll(t.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      selectedColor: tint,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? tint : null),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: dark ? electric : navy),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: radius14)),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.4)),
  );
}

/// Anneau de progression animé, avec un contenu au centre.
class RingProgress extends StatelessWidget {
  const RingProgress({super.key, required this.value, this.size = 72, this.stroke = 8, this.color, this.track, this.child});
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.isFinite ? value.clamp(0.0, 1.0) : 0),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(
          painter: _RingPainter(v, stroke, c, track ?? c.withValues(alpha: 0.15)),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.color, this.track);
  final double value;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) & Size(size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 6.2832, false, p..color = track);
    if (value > 0) canvas.drawArc(rect, -1.5708, 6.2832 * value, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color || old.track != track;
}

/// Photo de profil ronde ; à défaut, les initiales sur un dégradé.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.url, this.size = 44, this.ring = false});
  final String name;
  final String? url;
  final double size;
  final bool ring;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: brandGradient),
      child: Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
    );
    final img = url == null
        ? fallback
        : ClipOval(
            child: Image.network(url!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
          );
    if (!ring) return img;
    return Container(
      padding: EdgeInsets.all(size * 0.05),
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: brandGradient),
      child: Container(
        padding: EdgeInsets.all(size * 0.03),
        decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.surface),
        child: img,
      ),
    );
  }
}

/// Logo du coach (ou ses initiales sur sa couleur), affiché à ses clients.
class BrandBadge extends StatelessWidget {
  const BrandBadge({super.key, required this.brand, this.size = 36});
  final CoachBrand brand;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = brand.color == null ? navy : Color(brand.color!);
    final parts = brand.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts[1][0] : '')).toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.28)),
      child: Text(initials,
          style: TextStyle(
            color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : navyDeep,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.38,
          )),
    );
    if (brand.logoUrl == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: Image.network(brand.logoUrl!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
    );
  }
}

/// Fond et couleur du contenu d'un élément teinté : une couleur claire (citron, pastel) devient
/// un fond plein avec du noir dessus, sinon fond léger et contenu dans la couleur.
(Color, Color) tinted(BuildContext context, Color c, {double alpha = 0.13}) {
  if (c.computeLuminance() > 0.55) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? (c.withValues(alpha: 0.16), c) : (c, ink);
  }
  return (c.withValues(alpha: alpha), c);
}

/// Petite pastille colorée (statut, tag).
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tinted(context, color ?? Theme.of(context).colorScheme.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Icône dans un carré arrondi coloré, pour les listes.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color, this.size = 40});
  final IconData icon;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tinted(context, color ?? Theme.of(context).colorScheme.primary);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.32)),
      child: Icon(icon, color: fg, size: size * 0.55),
    );
  }
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

/// Lance l'action ; affiche le message (et joue le son) de réussite ou l'erreur.
Future<void> guard(BuildContext context, Future<void> Function() action, {String? success, Sfx? sound}) async {
  try {
    await action();
    final s = sound ?? (success != null ? Sfx.success : null);
    if (s != null) Sounds.play(s);
    if (success != null && context.mounted) toast(context, success);
  } catch (e) {
    Sounds.play(Sfx.error);
    if (context.mounted) toast(context, e is ApiException ? e.message : tr('Erreur : $e'));
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Row(children: [
          // Titres de section en capitales, comme le site.
          Expanded(child: Text(text.toUpperCase(), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 0.8))),
          ?trailing,
        ]),
      );
}

/// Jauge horizontale « valeur / objectif ».
class GoalBar extends StatelessWidget {
  const GoalBar({super.key, required this.label, required this.value, required this.goal, this.unit = '', this.icon, this.isMax = false, this.color});
  final String label;
  final double value;
  final double goal;
  final String unit;
  final IconData? icon;
  /// true si l'objectif est un maximum à ne pas dépasser (sel).
  final bool isMax;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ratio = goal <= 0 ? 0.0 : value / goal;
    final over = isMax && ratio > 1;
    final c = over ? Colors.red : (color ?? Theme.of(context).colorScheme.primary);
    String fmt(double v) => v >= 100 ? v.round().toString() : v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: 6)],
          Expanded(child: Text(label)),
          Text('${fmt(value)} / ${fmt(goal)} $unit', style: TextStyle(color: over ? Colors.red : null, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 10, color: c, backgroundColor: c.withValues(alpha: 0.15)),
        ),
      ]),
    );
  }
}

class InfoChip extends StatelessWidget {
  const InfoChip(this.icon, this.text, {super.key, this.color});
  final IconData icon;
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Chip(
        avatar: Icon(icon, size: 16, color: color),
        label: Text(text),
        visualDensity: VisualDensity.compact,
      );
}

/// Petite pastille pleine, couleur pastel et texte noir (macros, étiquettes).
class SolidPill extends StatelessWidget {
  const SolidPill(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: const TextStyle(color: ink, fontSize: 11.5, fontWeight: FontWeight.w800)),
      );
}

/// Calories et macros d'un repas en pastilles pastel : protéines orange, glucides cyan, lipides violet.
class MacroPills extends StatelessWidget {
  const MacroPills({super.key, required this.kcal, required this.protein, required this.carbs, required this.fat});
  final double kcal, protein, carbs, fat;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 5, runSpacing: 4, children: [
        SolidPill(tr('${kcal.round()} kcal'), color: lime),
        SolidPill(tr('P ${protein.round()} g'), color: proteinColor),
        SolidPill(tr('G ${carbs.round()} g'), color: carbsColor),
        SolidPill(tr('L ${fat.round()} g'), color: fatColor),
      ]);
}

/// Photo d'un plat. Pour les plats de départ sans photo, on cherche une image libre de droits
/// une seule fois et on la garde en cache sur l'appareil.
class DishPhoto extends StatefulWidget {
  const DishPhoto({super.key, required this.dish, this.size = 64});
  final Dish dish;
  final double size;
  @override
  State<DishPhoto> createState() => _DishPhotoState();
}

class _DishPhotoState extends State<DishPhoto> {
  static final Map<String, String?> _memory = {};
  String? url;

  @override
  void initState() {
    super.initState();
    url = widget.dish.photoUrl;
    if (url == null) _lookup();
  }

  Future<void> _lookup() async {
    final id = widget.dish.id;
    if (_memory.containsKey(id)) {
      setState(() => url = _memory[id]);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('dish_photo_$id');
    if (cached != null) {
      _memory[id] = cached.isEmpty ? null : cached;
      if (mounted) setState(() => url = _memory[id]);
      return;
    }
    _memory[id] = null;
    if (!mounted) return;
    try {
      final api = AppScope.of(context).api;
      final query = widget.dish.nameFr.split(RegExp(r'[,(:]')).first.replaceAll('Ftour', '').trim();
      final results = await api.searchImages('$query maroc');
      final fallback = results.isEmpty ? await api.searchImages(query) : results;
      final found = fallback.isEmpty ? '' : fallback.first['thumb'] as String;
      await prefs.setString('dish_photo_$id', found);
      _memory[id] = found.isEmpty ? null : found;
      if (mounted) setState(() => url = _memory[id]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final placeholder = Container(
      width: s, height: s,
      decoration: BoxDecoration(color: dark ? const Color(0xFF1F1F1F) : ink, borderRadius: BorderRadius.circular(12)),
      child: Icon(Icons.restaurant, color: lime, size: s * 0.45),
    );
    if (url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(url!, width: s, height: s, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder),
    );
  }
}

String prettyJson(Object o) => const JsonEncoder.withIndent('  ').convert(o);

List<String> get weekdaysFr => const ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'].map(tr).toList();
List<String> get monthsFr => const ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'].map(tr).toList();
String frDate(DateTime d, {bool weekday = true}) => '${weekday ? '${weekdaysFr[d.weekday - 1]} ' : ''}${d.day} ${monthsFr[d.month - 1]}';
String hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Choix de la langue de l'app (Mon compte, écran de connexion).
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key, this.compact = false});
  /// Version courte (FR · ع · EN) pour l'écran de connexion.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return SegmentedButton<AppLang>(
      showSelectedIcon: !compact,
      segments: [
        for (final l in AppLang.values)
          ButtonSegment(value: l, label: Text(compact ? l.short : l.nativeName, key: ValueKey('lang_${l.name}'))),
      ],
      selected: {appLang},
      onSelectionChanged: (v) => s.setLang(v.first),
    );
  }
}

/// Raccourci de l'en-tête : bascule entre affichage sombre et clair (le réglage Auto reste dans Mon compte).
class ThemeShortcut extends StatelessWidget {
  const ThemeShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      key: const ValueKey('theme_shortcut'),
      tooltip: dark ? tr('Affichage clair') : tr('Affichage sombre'),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: () {
        Sounds.play(Sfx.toggle);
        s.setThemeMode(dark ? ThemeMode.light : ThemeMode.dark);
      },
    );
  }
}

/// Raccourci de l'en-tête : langue de l'app (FR · ع · EN).
class LangShortcut extends StatelessWidget {
  const LangShortcut({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PopupMenuButton<AppLang>(
      key: const ValueKey('lang_shortcut'),
      tooltip: tr('Langue'),
      initialValue: appLang,
      onSelected: s.setLang,
      itemBuilder: (_) => [
        for (final l in AppLang.values)
          CheckedPopupMenuItem(value: l, checked: l == appLang, key: ValueKey('lang_menu_${l.name}'), child: Text(l.nativeName)),
      ],
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        child: Text(appLang.short, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      ),
    );
  }
}

/// Politique de confidentialité (loi 09-08, CNDP), publiée sur le site.
const privacyPolicyUrl = 'https://coach212.pages.dev/confidentialite/';
Future<void> openPrivacyPolicy() => launchUrl(Uri.parse(privacyPolicyUrl), mode: LaunchMode.externalApplication);
