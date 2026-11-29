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

const brand = Color(0xFF0F7B6C); // vert menthe
const accent = Color(0xFFE07A2E); // orange épice

ThemeData buildTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b, secondary: accent);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    cardTheme: CardThemeData(elevation: 0, color: scheme.surfaceContainerLow, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
  );
}

void toast(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));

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
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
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
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: ratio.clamp(0.0, 1.0), minHeight: 8, color: c, backgroundColor: c.withValues(alpha: 0.15)),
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
