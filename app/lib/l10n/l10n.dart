// Langues de l'app : français (langue de référence, écrite dans le code), arabe et anglais.
//
// Chaque texte affiché passe par `tr('…')` avec sa version française. Les traductions sont
// dans ar.dart et en.dart, rangées par texte français. Un texte avec des valeurs
// (`tr('$n séances')`) se traduit par un modèle où `{}` remplace chaque valeur :
// « {} séances » → « {0} حصص ». Dans la traduction, {0}, {1}… reprennent les valeurs dans
// l'ordre du texte français (une valeur peut être omise, ex. un « s » de pluriel).
// Un texte sans traduction reste en français.
import 'ar.dart';
import 'en.dart';

enum AppLang {
  fr('Français', 'FR'),
  ar('العربية', 'ع'),
  en('English', 'EN');

  const AppLang(this.nativeName, this.short);
  final String nativeName;
  final String short;

  bool get rtl => this == AppLang.ar;

  static AppLang parse(String? code) => AppLang.values.firstWhere((l) => l.name == code, orElse: () => AppLang.fr);
}

AppLang _lang = AppLang.fr;

/// Langue en cours (réglée par la session au démarrage et depuis Mon compte).
AppLang get appLang => _lang;

set appLang(AppLang l) {
  if (l == _lang) return;
  _lang = l;
  _cache.clear();
}

final Map<String, String> _cache = {};
final Map<AppLang, List<_Template>> _templates = {};

Map<String, String>? _dict(AppLang l) => switch (l) {
      AppLang.fr => null,
      AppLang.ar => arStrings,
      AppLang.en => enStrings,
    };

/// Traduit un texte français dans la langue de l'app.
String tr(String fr) {
  final dict = _dict(_lang);
  if (dict == null || fr.isEmpty) return fr;
  final hit = dict[fr];
  if (hit != null) return hit;
  return _cache[fr] ??= _translateDynamic(fr, dict);
}

String _translateDynamic(String fr, Map<String, String> dict) {
  // Espaces autour : on traduit le cœur et on garde les espaces.
  final trimmed = fr.trim();
  if (trimmed != fr && trimmed.isNotEmpty) {
    final inner = tr(trimmed);
    if (inner != trimmed) return fr.replaceFirst(trimmed, inner);
  }
  for (final t in _templates[_lang] ??= _compile(dict)) {
    final m = t.re.firstMatch(fr);
    if (m == null) continue;
    return t.out.replaceAllMapped(_slot, (s) {
      final i = int.parse(s.group(1)!);
      if (i >= m.groupCount) return '';
      final v = m.group(i + 1) ?? '';
      // Une valeur qui est elle-même un texte connu (« Bureau », « Poussée A »…) est traduite aussi.
      return v.trim().isEmpty ? v : tr(v);
    });
  }
  return fr;
}

final _slot = RegExp(r'\{(\d+)\}');

class _Template {
  _Template(this.re, this.out, this.fixed);
  final RegExp re;
  final String out;
  /// Nombre de caractères fixes : les modèles les plus précis sont essayés d'abord.
  final int fixed;
}

List<_Template> _compile(Map<String, String> dict) {
  final out = <_Template>[];
  dict.forEach((k, v) {
    if (!k.contains('{}')) return;
    final parts = k.split('{}');
    final pattern = parts.map(RegExp.escape).join('(.*?)');
    out.add(_Template(RegExp('^$pattern\$', dotAll: true), v, parts.fold(0, (n, p) => n + p.length)));
  });
  out.sort((a, b) => b.fixed.compareTo(a.fixed));
  return out;
}

/// Texte de plusieurs lignes (notes d'un programme…) : chaque ligne est traduite.
String trLines(String s) => s.contains('\n') ? s.split('\n').map(tr).join('\n') : tr(s);
