// Thème, accès à la session et petits composants réutilisés.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dishes.dart';
import '../services/api.dart';
import '../services/session.dart';

export '../core/models.dart' show isoDate;

class AppScope extends InheritedNotifier<AppSession> {
  const AppScope({super.key, required AppSession session, required super.child}) : super(notifier: session);
  static AppSession of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

// Couleurs : vert électrique (énergie) et bleu marine (sérieux), look sportif.
const electric = Color(0xFF1FE27A);
const _electric = electric;
const navy = Color(0xFF0B1E3F);
const navyDeep = Color(0xFF050E22);
const brand = electric;
const accent = Color(0xFFFF8A3D); // orange, pour les alertes et les calories
const waterColor = Color(0xFF2F80ED);
const stepsColor = Color(0xFF12C96A);
const sleepColor = Color(0xFF7B61FF);

/// Dégradé marine, utilisé pour les en-têtes et les cartes « héros ».
const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF16386E), navy, navyDeep],
);

/// Thème de l'app. [accentColor] : couleur d'accent choisie par le coach (sinon le vert Coach212).
ThemeData buildTheme(Brightness b, {int? accentColor}) {
  final dark = b == Brightness.dark;
  final custom = accentColor != null;
  final electric = custom ? Color(accentColor) : _electric;
  final onAccent = ThemeData.estimateBrightnessForColor(electric) == Brightness.dark ? Colors.white : navyDeep;
  final scheme = dark
      ? ColorScheme.fromSeed(
          seedColor: navy,
          brightness: b,
          primary: electric,
          onPrimary: onAccent,
          secondary: electric,
          onSecondary: onAccent,
          secondaryContainer: custom ? Color.alphaBlend(electric.withValues(alpha: 0.2), const Color(0xFF070F1E)) : const Color(0xFF123A2A),
          onSecondaryContainer: electric,
          tertiary: accent,
          surface: const Color(0xFF070F1E),
        )
      : ColorScheme.fromSeed(
          seedColor: navy,
          brightness: b,
          primary: navy,
          onPrimary: Colors.white,
          secondary: custom ? electric : const Color(0xFF0FA65A),
          onSecondary: custom ? onAccent : Colors.white,
          secondaryContainer: custom ? Color.alphaBlend(electric.withValues(alpha: 0.25), Colors.white) : const Color(0xFFC9F7DC),
          onSecondaryContainer: navy,
          tertiary: accent,
          surface: const Color(0xFFF2F5FA),
        );
  final cardColor = dark ? const Color(0xFF0F1B2F) : Colors.white;
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final t = base.textTheme;
  final radius14 = BorderRadius.circular(14);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: t.copyWith(
      headlineLarge: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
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
      fillColor: dark ? const Color(0xFF15233A) : const Color(0xFFEAEFF6),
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
      indicatorColor: electric.withValues(alpha: dark ? 0.25 : 0.35),
      labelTextStyle: WidgetStatePropertyAll(t.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      selectedColor: electric.withValues(alpha: dark ? 0.25 : 0.35),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? electric.withValues(alpha: dark ? 0.25 : 0.35) : null),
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

/// Petite pastille colorée (statut, tag).
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color, this.icon});
  final String text;
  final Color? color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: c), const SizedBox(width: 4)],
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700))),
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
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(size * 0.32)),
      child: Icon(icon, color: c, size: size * 0.55),
    );
  }
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

Future<void> guard(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) toast(context, success);
  } catch (e) {
    if (context.mounted) toast(context, e is ApiException ? e.message : 'Erreur : $e');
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
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2))),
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
      final query = widget.dish.name.split(RegExp(r'[,(:]')).first.replaceAll('Ftour', '').trim();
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
    final placeholder = Container(
      width: s, height: s,
      decoration: BoxDecoration(color: brand.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Icon(Icons.restaurant, color: brand, size: s * 0.45),
    );
    if (url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(url!, width: s, height: s, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder),
    );
  }
}

String prettyJson(Object o) => const JsonEncoder.withIndent('  ').convert(o);

const weekdaysFr = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const monthsFr = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
String frDate(DateTime d, {bool weekday = true}) => '${weekday ? '${weekdaysFr[d.weekday - 1]} ' : ''}${d.day} ${monthsFr[d.month - 1]}';
String hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
