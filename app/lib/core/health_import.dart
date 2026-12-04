// « Mes analyses » : analyses de sang, scan DEXA, test InBody et plis cutanés.
// L'IA (API) recopie les valeurs du document et les convertit dans une unité unique ; ici, des
// règles fixes décident de ce qui est hors normes (avec renvoi vers le médecin) et de ce qu'on
// PROPOSE de changer dans le profil. Rien ne change sans l'accord du client, ligne par ligne.
//
// Fiabilité des mesures de masse grasse : DEXA = référence (±1-2 %), plis cutanés bien faits ±3-4 %,
// InBody et autres balances ±4-5 % (eau, repas, sport) : on y regarde surtout la tendance.
import 'dart:math' as math;

import 'package:coach212/l10n/l10n.dart';

import 'models.dart';
import 'nutrition.dart';

/// Méthodes : analyses, dexa, inbody, plis (plis cutanés saisis dans l'app).
const docKinds = ['analyses', 'dexa', 'inbody', 'plis'];

String docKindLabel(String k) => switch (k) {
      'analyses' => tr('Analyses de sang'),
      'dexa' => tr('Scan DEXA'),
      'inbody' => tr('InBody / balance'),
      'plis' => tr('Plis cutanés'),
      _ => tr('Document'),
    };

/// Précision de la masse grasse selon la méthode.
String reliabilityLabel(String k) => switch (k) {
      'dexa' => tr('Référence (±1 à 2 %)'),
      'plis' => tr('Bonne précision (±3 à 4 %)'),
      'inbody' => tr('Estimation (±4 à 5 %) : suis la tendance'),
      _ => '',
    };

class LabValue {
  LabValue({required this.key, required this.name, required this.value, required this.unit, this.ref = '', this.flag = '', this.std, this.stdUnit = ''});
  final String key;
  final String name;
  final double value;
  final String unit;
  final String ref;
  /// bas, haut, ou '' : ce que marque le document.
  final String flag;
  /// Valeur dans l'unité de référence (g/L, %, mUI/L…), null si l'unité n'est pas reconnue.
  final double? std;
  final String stdUnit;

  static LabValue fromJson(Map j) => LabValue(
        key: j['key'] as String? ?? 'autre',
        name: j['name'] as String? ?? '',
        value: (j['value'] as num?)?.toDouble() ?? 0,
        unit: j['unit'] as String? ?? '',
        ref: j['ref'] as String? ?? '',
        flag: j['flag'] as String? ?? '',
        std: (j['std'] as num?)?.toDouble(),
        stdUnit: j['stdUnit'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'key': key, 'name': name, 'value': value, 'unit': unit,
        if (ref.isNotEmpty) 'ref': ref,
        if (flag.isNotEmpty) 'flag': flag,
        if (std != null) 'std': std,
        if (stdUnit.isNotEmpty) 'stdUnit': stdUnit,
      };
}

/// Composition corporelle : clés de l'API, libellé, unité.
const bodyFields = <String, (String, String)>{
  'weightKg': ('Poids', 'kg'),
  'heightCm': ('Taille', 'cm'),
  'bodyFatPct': ('Masse grasse', '%'),
  'fatMassKg': ('Masse grasse totale', 'kg'),
  'muscleKg': ('Muscle squelettique', 'kg'),
  'leanMassKg': ('Masse maigre', 'kg'),
  'waterL': ('Eau corporelle', 'L'),
  'visceralFat': ('Graisse viscérale (niveau)', ''),
  'vatG': ('Graisse viscérale', 'g'),
  'bmrKcal': ('Métabolisme de base', 'kcal'),
  'bmi': ('IMC', ''),
  'score': ('Score InBody', '/100'),
  'boneTScore': ('Densité osseuse (T-score)', ''),
};

class HealthDoc {
  HealthDoc({required this.kind, required this.date, this.source = '', Map<String, double>? body, List<LabValue>? labs, this.note = '', this.readable = true})
      : body = body ?? {},
        labs = labs ?? [];

  String kind;
  /// Date du test (AAAA-MM-JJ). Vide si le document n'en a pas : l'app propose aujourd'hui.
  String date;
  final String source;
  /// Valeurs présentes seulement (les 0 et le T-score 99 de l'API sont retirés).
  final Map<String, double> body;
  final List<LabValue> labs;
  final String note;
  final bool readable;

  double? operator [](String k) => body[k];

  static HealthDoc fromJson(Map j) {
    final body = <String, double>{};
    for (final e in ((j['body'] as Map?) ?? const {}).entries) {
      final v = e.value;
      if (v is! num || !bodyFields.containsKey(e.key)) continue;
      if (e.key == 'boneTScore' ? v == 99 : v <= 0) continue;
      body[e.key as String] = v.toDouble();
    }
    return HealthDoc(
      kind: j['kind'] as String? ?? 'autre',
      date: j['date'] as String? ?? '',
      source: j['source'] as String? ?? '',
      body: body,
      labs: [for (final l in (j['labs'] as List? ?? const [])) if (l is Map) LabValue.fromJson(l)],
      note: j['note'] as String? ?? '',
      readable: j['readable'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'date': date,
        if (source.isNotEmpty) 'source': source,
        if (body.isNotEmpty) 'body': body,
        if (labs.isNotEmpty) 'labs': [for (final l in labs) l.toJson()],
      };
}

// ---------------------------------------------------------------------------
// Lecture des analyses : seuils usuels chez l'adulte (à confirmer par le médecin).

enum LabLevel { ok, info, attention, alerte }

class LabStatus {
  const LabStatus(this.level, this.message);
  final LabLevel level;
  final String message;
  bool get seeDoctor => level == LabLevel.attention || level == LabLevel.alerte;
}

const _ok = LabStatus(LabLevel.ok, '');

/// Interprétation d'une valeur : seuils fixes sur la valeur convertie, sinon marque du document.
LabStatus labStatus(LabValue l, Sex sex) {
  final v = l.std;
  final man = sex == Sex.homme;
  LabStatus fromFlag() => l.flag == 'haut'
      ? LabStatus(LabLevel.attention, tr('Au-dessus des valeurs de référence du laboratoire.'))
      : l.flag == 'bas'
          ? LabStatus(LabLevel.attention, tr('En dessous des valeurs de référence du laboratoire.'))
          : _ok;
  if (v == null) return fromFlag();
  switch (l.key) {
    case 'glucose':
      if (v >= 1.26) return LabStatus(LabLevel.alerte, tr('Glycémie à jeun élevée : à revoir vite avec ton médecin.'));
      if (v >= 1.10) return LabStatus(LabLevel.attention, tr('Glycémie à jeun un peu haute (zone de prédiabète).'));
      if (v < 0.70) return LabStatus(LabLevel.attention, tr('Glycémie basse.'));
      return _ok;
    case 'hba1c':
      if (v >= 6.5) return LabStatus(LabLevel.alerte, tr('HbA1c élevée : à revoir vite avec ton médecin.'));
      if (v >= 5.7) return LabStatus(LabLevel.attention, tr('HbA1c dans la zone de prédiabète.'));
      return _ok;
    case 'cholesterol':
      if (v >= 2.4) return LabStatus(LabLevel.attention, tr('Cholestérol total élevé.'));
      if (v >= 2.0) return LabStatus(LabLevel.info, tr('Cholestérol total limite.'));
      return _ok;
    case 'ldl':
      if (v >= 1.9) return LabStatus(LabLevel.alerte, tr('LDL (mauvais cholestérol) très élevé.'));
      if (v >= 1.6) return LabStatus(LabLevel.attention, tr('LDL (mauvais cholestérol) élevé.'));
      if (v >= 1.3) return LabStatus(LabLevel.info, tr('LDL un peu haut.'));
      return _ok;
    case 'hdl':
      if (v < (man ? 0.40 : 0.50)) return LabStatus(LabLevel.info, tr('HDL (bon cholestérol) bas : le sport l\'aide à remonter.'));
      return _ok;
    case 'triglycerides':
      if (v >= 5) return LabStatus(LabLevel.alerte, tr('Triglycérides très élevés.'));
      if (v >= 1.5) return LabStatus(LabLevel.attention, tr('Triglycérides élevés (sucre, alcool, excès de glucides).'));
      return _ok;
    case 'tsh':
      if (v > 10) return LabStatus(LabLevel.alerte, tr('TSH très haute (thyroïde lente).'));
      if (v > 4.5) return LabStatus(LabLevel.attention, tr('TSH haute (thyroïde peut-être lente).'));
      if (v < 0.3) return LabStatus(LabLevel.attention, tr('TSH basse (thyroïde peut-être trop active).'));
      return _ok;
    case 'vitaminD':
      if (v < 10) return LabStatus(LabLevel.alerte, tr('Carence sévère en vitamine D.'));
      if (v < 20) return LabStatus(LabLevel.attention, tr('Carence en vitamine D.'));
      if (v < 30) return LabStatus(LabLevel.info, tr('Vitamine D un peu basse.'));
      return _ok;
    case 'ferritin':
      if (v < (man ? 30 : 15)) return LabStatus(LabLevel.attention, tr('Réserves de fer basses.'));
      if (v > (man ? 400 : 300)) return LabStatus(LabLevel.attention, tr('Ferritine haute.'));
      return _ok;
    case 'hemoglobin':
      if (v < 10) return LabStatus(LabLevel.alerte, tr('Hémoglobine basse (anémie).'));
      if (v < (man ? 13 : 12)) return LabStatus(LabLevel.attention, tr('Hémoglobine un peu basse (anémie légère).'));
      return _ok;
    case 'egfr':
      if (v < 60) return LabStatus(LabLevel.alerte, tr('Fonction des reins diminuée.'));
      return _ok;
    case 'creatinine':
      return fromFlag();
    case 'uricAcid':
      if (v > (man ? 70 : 60)) return LabStatus(LabLevel.attention, tr('Acide urique élevé.'));
      return _ok;
    case 'alt':
    case 'ast':
      if (v > 120) return LabStatus(LabLevel.alerte, tr('Enzymes du foie très hautes.'));
      if (v > 40) return LabStatus(LabLevel.attention, tr('Enzymes du foie un peu hautes.'));
      return _ok;
    case 'crp':
      if (v > 10) return LabStatus(LabLevel.attention, tr('Inflammation (CRP élevée).'));
      return _ok;
    case 'vitaminB12':
      if (v < 200) return LabStatus(LabLevel.attention, tr('Vitamine B12 basse.'));
      return _ok;
    case 'insulin':
      if (v > 15) return LabStatus(LabLevel.attention, tr('Insuline à jeun haute (résistance à l\'insuline possible).'));
      return _ok;
  }
  return fromFlag();
}

/// Conseils repas pour chaque valeur à surveiller (le plan applique déjà les filtres santé du profil).
String labFoodTip(String key) => switch (key) {
      'glucose' || 'hba1c' || 'insulin' => tr('Moins de sucre et de pain blanc, glucides complets à chaque repas avec des protéines, marche de 10 min après le repas.'),
      'cholesterol' || 'ldl' => tr('Huile d\'olive plutôt que beurre et friture, poisson 2 fois par semaine, avoine, légumineuses, moins de charcuterie et de viennoiseries.'),
      'hdl' => tr('Sport régulier, huile d\'olive, amandes et noix.'),
      'triglycerides' => tr('Moins de sucre, jus, sodas et pâtisseries, poisson gras, sport régulier.'),
      'vitaminD' => tr('Soleil 15 min par jour bras découverts, sardines, œufs ; un complément se discute avec le médecin.'),
      'ferritin' || 'hemoglobin' => tr('Viande rouge, foie, lentilles et pois chiches avec un fruit riche en vitamine C ; thé et café à distance des repas.'),
      'vitaminB12' => tr('Viande, poisson, œufs, produits laitiers.'),
      'uricAcid' => tr('Moins d\'abats, de sardines et de boissons sucrées, bien boire.'),
      'alt' || 'ast' => tr('Moins de sucre et de friture ; perdre un peu de gras aide le foie.'),
      'tsh' => tr('Le traitement éventuel se règle avec le médecin ; garde un apport suffisant en iode (sel iodé, poisson).'),
      _ => '',
    };

// ---------------------------------------------------------------------------
// Propositions de mise à jour du profil.

/// weighIn : pesée ancienne ajoutée à la courbe ; composition : courbes de masse grasse et de muscle.
enum ChangeKind { weight, height, bodyFat, condition, otherNote, weighIn, composition }

class ProfileChange {
  ProfileChange({required this.kind, required this.label, required this.current, required this.proposed, this.why = '', this.condition, this.note, this.selected = true});
  final ChangeKind kind;
  final String label;
  /// Valeur actuelle et nouvelle, déjà mises en forme.
  final String current;
  final String proposed;
  /// Pourquoi on le propose (seuil, méthode).
  final String why;
  final Condition? condition;
  final String? note;
  /// Coché par défaut pour les mesures ; jamais pour une maladie (le client décide).
  bool selected;
}

String _n(double v, [int digits = 1]) {
  final s = v.toStringAsFixed(digits);
  return (s.contains('.') ? s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '') : s).replaceAll('.', ',');
}

/// Ce que le document peut changer dans le profil. [lastWeightDate] : dernière pesée connue
/// (un document plus ancien ne remplace pas le poids actuel). [today] : AAAA-MM-JJ.
List<ProfileChange> proposeChanges(Profile p, HealthDoc d, {String? lastWeightDate, required String today}) {
  final out = <ProfileChange>[];
  final date = d.date.isEmpty ? today : d.date;
  final recent = lastWeightDate == null || date.compareTo(lastWeightDate) >= 0;

  final w = d['weightKg'];
  if (w != null) {
    if (recent && (w - p.weightKg).abs() >= 0.1) {
      out.add(ProfileChange(kind: ChangeKind.weight, label: tr('Poids du profil'), current: '${_n(p.weightKg)} kg', proposed: '${_n(w)} kg',
          why: tr('Pesée du ${frShortDate(date)}, ajoutée aussi à ta courbe de poids.')));
    } else if (!recent) {
      out.add(ProfileChange(kind: ChangeKind.weighIn, label: tr('Pesée du ${frShortDate(date)}'), current: '—', proposed: '${_n(w)} kg',
          why: tr('Ajoutée à ta courbe de poids. Ton poids actuel ne change pas (pesée plus récente déjà notée).')));
    }
  }
  final h = d['heightCm'];
  if (h != null && (h - p.heightCm).abs() >= 1) {
    out.add(ProfileChange(kind: ChangeKind.height, label: tr('Taille'), current: '${_n(p.heightCm, 0)} cm', proposed: '${_n(h, 0)} cm',
        why: tr('Mesurée lors du test.'), selected: d.kind == 'dexa'));
  }
  final bf = d['bodyFatPct'];
  if (bf != null && d.kind != 'analyses') {
    final cur = p.bodyFat;
    // Une mesure plus fiable déjà notée n'est pas remplacée par défaut par une moins fiable.
    const rank = {'dexa': 3, 'plis': 2, 'inbody': 1};
    final better = cur != null && (rank[cur.source] ?? 0) > (rank[d.kind] ?? 0) && measuredBodyFat(p) != null;
    out.add(ProfileChange(
      kind: ChangeKind.bodyFat,
      label: tr('Masse grasse pour tes calories'),
      current: cur == null ? tr('Non mesurée (calcul selon poids, taille et âge)') : '${_n(cur.pct)} % (${docKindLabel(cur.source)})',
      proposed: '${_n(bf)} % (${docKindLabel(d.kind)})',
      why: '${reliabilityLabel(d.kind)}. ${tr('Tes calories partiront de ta masse maigre (${_n((w ?? p.weightKg) * (1 - bf / 100))} kg).')}',
      selected: d.kind != 'inbody' && !better,
    ));
  }
  if (d.body.keys.any((k) => const ['bodyFatPct', 'muscleKg', 'leanMassKg', 'visceralFat', 'vatG'].contains(k))) {
    out.add(ProfileChange(kind: ChangeKind.composition, label: tr('Courbes de composition corporelle'), current: '—',
        proposed: [
          if (bf != null) tr('${_n(bf)} % MG'),
          if (d['muscleKg'] != null) tr('${_n(d['muscleKg']!)} kg de muscle'),
          if (d['leanMassKg'] != null) tr('${_n(d['leanMassKg']!)} kg de masse maigre'),
        ].join(' · '),
        why: tr('Ajouté à l\'onglet Progrès pour suivre l\'évolution d\'un test à l\'autre.')));
  }

  // Analyses : maladies du profil (jamais cochées d'avance) et notes santé.
  double? v(String k) => d.labs.where((l) => l.key == k && l.std != null).map((l) => l.std!).firstOrNull;
  void condition(Condition c, bool when, String why) {
    if (!when || p.has(c)) return;
    out.add(ProfileChange(kind: ChangeKind.condition, label: tr('Ajouter : ${c.label}'), current: tr('Non'), proposed: tr('Oui'),
        why: why, condition: c, selected: false));
  }
  final glucose = v('glucose'), hba1c = v('hba1c'), insulin = v('insulin');
  condition(Condition.diabete, (hba1c != null && hba1c >= 5.7) || (glucose != null && glucose >= 1.10) || (insulin != null && insulin > 15),
      tr('Glycémie, HbA1c ou insuline au-dessus des seuils : le plan limitera les sucres rapides et les glucides à 40 % des calories.'));
  final ldl = v('ldl'), chol = v('cholesterol');
  condition(Condition.cholesterol, (ldl != null && ldl >= 1.6) || (chol != null && chol >= 2.4),
      tr('Cholestérol élevé : le plan évitera les plats gras et la charcuterie.'));
  final tsh = v('tsh');
  condition(Condition.thyroide, tsh != null && tsh > 4.5, tr('TSH haute : à confirmer par ton médecin.'));
  final egfr = v('egfr');
  condition(Condition.renal, egfr != null && egfr < 60, tr('Fonction rénale diminuée : protéines et sel modérés.'));

  final notes = <String>[];
  final man = p.sex == Sex.homme;
  final vitD = v('vitaminD'), ferritin = v('ferritin'), hb = v('hemoglobin'), tg = v('triglycerides'), ua = v('uricAcid');
  if (vitD != null && vitD < 20) notes.add(tr('Carence en vitamine D'));
  if (ferritin != null && ferritin < (man ? 30 : 15)) notes.add(tr('Réserves de fer basses'));
  if (hb != null && hb < (man ? 13 : 12)) notes.add(tr('Anémie'));
  if (tg != null && tg >= 1.5) notes.add(tr('Triglycérides élevés'));
  if (ua != null && ua > (man ? 70 : 60)) notes.add(tr('Acide urique élevé'));
  for (final n in notes) {
    if (p.otherConditions.toLowerCase().contains(n.toLowerCase())) continue;
    out.add(ProfileChange(kind: ChangeKind.otherNote, label: tr('Noter dans ma santé : $n'), current: p.otherConditions.isEmpty ? '—' : p.otherConditions,
        proposed: n, why: tr('Le Coach IA et ton coach en tiendront compte.'), note: n, selected: false));
  }
  return out;
}

class ApplyResult {
  ApplyResult(this.profile, this.measurement);
  final Profile profile;
  /// Champs à ajouter aux mesures du jour du test (vide si rien).
  final Map<String, dynamic> measurement;
}

/// Applique les changements cochés : nouveau profil et mesures du jour du test.
ApplyResult applyChanges(Profile current, HealthDoc d, List<ProfileChange> changes, {required String today}) {
  final p = Profile.fromJson(current.toJson());
  final m = <String, dynamic>{};
  final date = d.date.isEmpty ? today : d.date;
  for (final c in changes.where((c) => c.selected)) {
    switch (c.kind) {
      case ChangeKind.weight:
        p.weightKg = d['weightKg']!;
        m['weight'] = d['weightKg'];
      case ChangeKind.height:
        p.heightCm = d['heightCm']!;
      case ChangeKind.bodyFat:
        p.bodyFat = MeasuredBodyFat(pct: d['bodyFatPct']!, source: d.kind, date: date);
      case ChangeKind.condition:
        if (c.condition != null && !p.conditions.contains(c.condition)) p.conditions = [...p.conditions, c.condition!];
      case ChangeKind.otherNote:
        p.otherConditions = [if (p.otherConditions.trim().isNotEmpty) p.otherConditions.trim(), c.note!].join(', ');
      case ChangeKind.weighIn:
        m['weight'] = d['weightKg'];
      case ChangeKind.composition:
        if (d['bodyFatPct'] != null) m['bodyFat_${d.kind}'] = d['bodyFatPct'];
        if (d['muscleKg'] != null) m['muscleKg'] = d['muscleKg'];
        if (d['leanMassKg'] != null) m['leanMassKg'] = d['leanMassKg'];
    }
  }
  if (m.isNotEmpty) m['source'] = d.kind;
  return ApplyResult(p, m);
}

// ---------------------------------------------------------------------------
// Plis cutanés (Jackson & Pollock, densité → % de masse grasse par Siri).

enum Skinfold {
  pectoral('Pectoral', 'Pli en diagonale, à mi-chemin entre l\'aisselle et le mamelon (homme) ; au tiers pour une femme.'),
  abdominal('Abdominal', 'Pli vertical, 2 cm à droite du nombril.'),
  cuisse('Cuisse', 'Pli vertical sur le devant de la cuisse, à mi-chemin entre le pli de l\'aine et le haut du genou. Jambe détendue.'),
  triceps('Triceps', 'Pli vertical à l\'arrière du bras, à mi-chemin entre l\'épaule et le coude. Bras relâché le long du corps.'),
  suprailiaque('Supra-iliaque', 'Pli en diagonale juste au-dessus de l\'os de la hanche, sur la ligne de l\'aisselle.'),
  axillaire('Axillaire', 'Pli vertical sur le côté du torse, à la hauteur du bas du sternum, sur la ligne de l\'aisselle.'),
  sousScapulaire('Sous-scapulaire', 'Pli en diagonale (45°) juste sous la pointe de l\'omoplate.');

  const Skinfold(this.labelFr, this.howFr);
  final String labelFr;
  final String howFr;
  String get label => tr(labelFr);
  String get how => tr(howFr);
}

/// Sites mesurés : 3 plis (selon le sexe) ou 7 plis.
List<Skinfold> skinfoldSites(Sex sex, int count) {
  if (count == 7) return Skinfold.values;
  return sex == Sex.homme
      ? const [Skinfold.pectoral, Skinfold.abdominal, Skinfold.cuisse]
      : const [Skinfold.triceps, Skinfold.suprailiaque, Skinfold.cuisse];
}

/// % de masse grasse à partir de la somme des plis (mm), ou null si les données sont incohérentes.
double? skinfoldBodyFat({required Sex sex, required int age, required List<double> foldsMm}) {
  if (foldsMm.length != 3 && foldsMm.length != 7) return null;
  if (foldsMm.any((f) => f < 2 || f > 80)) return null;
  final s = foldsMm.fold<double>(0, (a, b) => a + b);
  final double density;
  if (foldsMm.length == 3) {
    density = sex == Sex.homme
        ? 1.10938 - 0.0008267 * s + 0.0000016 * s * s - 0.0002574 * age
        : 1.0994921 - 0.0009929 * s + 0.0000023 * s * s - 0.0001392 * age;
  } else {
    density = sex == Sex.homme
        ? 1.112 - 0.00043499 * s + 0.00000055 * s * s - 0.00028826 * age
        : 1.097 - 0.00046971 * s + 0.00000056 * s * s - 0.00012828 * age;
  }
  final bf = 495 / density - 450;
  if (bf.isNaN || bf < 2 || bf > 60) return null;
  return double.parse(bf.toStringAsFixed(1));
}

/// Médiane de 2 ou 3 prises sur un même site (la méthode demande au moins 2 prises).
double medianOf(List<double> xs) {
  final s = [...xs]..sort();
  if (s.isEmpty) return 0;
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

// ---------------------------------------------------------------------------
// Repères simples.

/// Rapport tour de taille / taille : < 0,5 = bon repère santé, ≥ 0,6 = risque élevé.
double waistToHeight(double waistCm, double heightCm) => waistCm / heightCm;

(LabLevel, String) waistToHeightLabel(double r) {
  if (r < 0.4) return (LabLevel.info, tr('Très fin'));
  if (r < 0.5) return (LabLevel.ok, tr('Bon repère santé'));
  if (r < 0.6) return (LabLevel.attention, tr('À surveiller : vise moins de 0,5'));
  return (LabLevel.alerte, tr('Risque élevé : vise moins de 0,5'));
}

/// Fourchette de masse grasse (adulte) pour situer un résultat.
String bodyFatCategory(Sex sex, double pct) {
  final man = sex == Sex.homme;
  if (pct < (man ? 8 : 15)) return tr('Très bas');
  if (pct < (man ? 15 : 23)) return tr('Athlétique');
  if (pct < (man ? 20 : 30)) return tr('Correct');
  if (pct < (man ? 25 : 35)) return tr('Un peu élevé');
  return tr('Élevé');
}

/// Écart entre deux tests de même méthode, pour les valeurs communes.
Map<String, double> bodyDelta(HealthDoc previous, HealthDoc current) => {
      for (final k in current.body.keys)
        if (previous.body[k] != null && k != 'heightCm') k: current.body[k]! - previous.body[k]!,
    };

/// Délai conseillé entre deux tests de même méthode pour voir un vrai changement.
int retestWeeks(String kind) => switch (kind) {
      'dexa' => 12,
      'inbody' || 'plis' => 4,
      _ => 26,
    };

/// Date courte « 20 nov. 2026 » (sans dépendre de la locale).
String frShortDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  const m = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  return '${d.day} ${tr(m[d.month - 1])} ${d.year}';
}

/// Arrondi d'affichage d'une valeur d'analyse (virgule française).
String fmtValue(double v) => _n(v, v.abs() >= 100 ? 0 : (v.abs() >= 10 ? 1 : 2));

double clampPct(double v) => math.max(0, math.min(100, v));
