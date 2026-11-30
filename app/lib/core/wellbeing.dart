import 'package:coach212/l10n/l10n.dart';
// État de forme du jour : symptômes signalés par le client et recommandations automatiques.
// Conseils d'hygiène de vie généraux : ils ne remplacent pas l'avis d'un médecin.

enum Symptom {
  fievre('Fièvre', '🤒'),
  fatigue('Fatigue', '🥱'),
  rhume('Rhume / toux', '🤧'),
  mauxTete('Maux de tête', '🤕'),
  digestif('Troubles digestifs', '🤢'),
  courbatures('Courbatures fortes', '💢'),
  douleur('Douleur / blessure', '🩹'),
  malDormi('Mal dormi', '😴'),
  stress('Stress / moral bas', '😟'),
  regles('Règles douloureuses', '🩸'),
  fringales('Fringales', '🍫');

  const Symptom(this.labelFr, this.emoji);
  final String labelFr;
  String get label => tr(labelFr);
  final String emoji;
}

enum Intensity {
  legere('Léger'),
  forte('Fort');

  const Intensity(this.labelFr);
  final String labelFr;
  String get label => tr(labelFr);
}

enum AdviceKind { repos, entrainement, nutrition, hydratation, medecin }

class Advice {
  const Advice(this.kind, this.title, this.text);
  final AdviceKind kind;
  final String title;
  final String text;
}

class Wellbeing {
  Wellbeing({this.symptoms = const {}, this.intensity = Intensity.legere, this.note = '', this.at});
  final Set<Symptom> symptoms;
  final Intensity intensity;
  final String note;
  final DateTime? at;

  bool get feelsFine => symptoms.isEmpty;

  /// Le coach doit intervenir rapidement (pas seulement être informé).
  bool get urgent =>
      symptoms.contains(Symptom.fievre) || symptoms.contains(Symptom.douleur) || (intensity == Intensity.forte && symptoms.isNotEmpty);

  /// La séance du jour doit être remplacée par du repos.
  bool get skipTraining =>
      symptoms.contains(Symptom.fievre) ||
      symptoms.contains(Symptom.douleur) ||
      (intensity == Intensity.forte && symptoms.any(_heavy.contains));

  static const _heavy = {Symptom.fatigue, Symptom.rhume, Symptom.digestif, Symptom.courbatures, Symptom.mauxTete, Symptom.regles};

  String get summary => [
        for (final s in Symptom.values)
          if (symptoms.contains(s)) s.label,
      ].join(', ') +
      (symptoms.isEmpty ? '' : ' (${intensity.label.toLowerCase()})');

  Map<String, dynamic> toJson() => {
        'symptoms': [for (final s in symptoms) s.name],
        'intensity': intensity.name,
        'note': note,
        'at': (at ?? DateTime.now()).toIso8601String(),
      };

  static Wellbeing? fromJson(Object? j) {
    if (j is! Map) return null;
    return Wellbeing(
      symptoms: {
        for (final n in (j['symptoms'] as List? ?? const []))
          if (Symptom.values.any((s) => s.name == n)) Symptom.values.byName(n as String),
      },
      intensity: j['intensity'] == 'forte' ? Intensity.forte : Intensity.legere,
      note: j['note'] as String? ?? '',
      at: DateTime.tryParse(j['at'] as String? ?? ''),
    );
  }
}

/// Recommandations affichées au client dès qu'il signale son état.
List<Advice> wellbeingAdvice(Wellbeing w, {bool trainingPlanned = false}) {
  if (w.feelsFine) return const [];
  final s = w.symptoms;
  final strong = w.intensity == Intensity.forte;
  final out = <Advice>[];

  // ----- Entraînement -----
  if (s.contains(Symptom.fievre)) {
    out.add(Advice(AdviceKind.repos, tr('Pas d\'entraînement aujourd\'hui'),
        tr('Avec de la fièvre, le sport augmente le risque de complications. Reprends seulement après 24 h sans fièvre, par une séance légère.')));
  } else if (s.contains(Symptom.douleur)) {
    out.add(Advice(AdviceKind.repos, tr('Ménage la zone douloureuse'),
        tr('Pas d\'exercice qui sollicite la zone qui fait mal. Glace 15 min, 3 fois par jour. Ton coach va adapter ta séance.')));
  } else if (w.skipTraining) {
    out.add(Advice(AdviceKind.repos, tr('Journée de récupération'),
        tr('Ton corps a besoin de récupérer : remplace la séance par 20 à 30 min de marche tranquille ou des étirements doux.')));
  } else if (trainingPlanned && (s.contains(Symptom.fatigue) || s.contains(Symptom.malDormi) || s.contains(Symptom.rhume) || s.contains(Symptom.regles))) {
    out.add(Advice(AdviceKind.entrainement, tr('Séance allégée'),
        tr('Garde ta séance mais baisse les charges de 20 à 30 % et fais 1 série de moins par exercice. Arrête si tu te sens mal.')));
  }
  if (s.contains(Symptom.courbatures) && !w.skipTraining) {
    out.add(Advice(AdviceKind.entrainement, tr('Récupération active'),
        tr('Travaille d\'autres groupes musculaires, ajoute 10 min d\'étirements et une marche légère pour faire circuler le sang.')));
  }

  // ----- Hydratation -----
  if (s.contains(Symptom.fievre) || s.contains(Symptom.digestif) || s.contains(Symptom.rhume)) {
    out.add(Advice(AdviceKind.hydratation, tr('Bois plus que d\'habitude'),
        tr('Ajoute environ ${s.contains(Symptom.fievre) ? '500 ml à 1 L' : '500 ml'} d\'eau à ton objectif, par petites gorgées. Bouillons et tisanes comptent.'
        '${s.contains(Symptom.digestif) ? ' En cas de diarrhée, une solution de réhydratation (pharmacie) est idéale.' : ''}')));
  } else if (s.contains(Symptom.mauxTete) || s.contains(Symptom.fatigue)) {
    out.add(Advice(AdviceKind.hydratation, tr('Vérifie ton hydratation'),
        tr('La déshydratation donne souvent fatigue et maux de tête : bois un grand verre d\'eau maintenant, puis régulièrement.')));
  }

  // ----- Nutrition -----
  if (s.contains(Symptom.fievre) || s.contains(Symptom.rhume)) {
    out.add(Advice(AdviceKind.nutrition, tr('Repas simples et nourrissants'),
        tr('Soupes, légumes cuits, œufs, poisson, riz. Ne saute pas de repas : ce n\'est pas le jour pour un gros déficit calorique.')));
  }
  if (s.contains(Symptom.digestif)) {
    out.add(Advice(AdviceKind.nutrition, tr('Ménage ton estomac'),
        tr('Petits repas fades : riz blanc, banane, compote, pain grillé, poulet vapeur. Évite friture, épices, café et crudités aujourd\'hui.')));
  }
  if (s.contains(Symptom.fatigue) || s.contains(Symptom.malDormi)) {
    out.add(Advice(AdviceKind.nutrition, tr('Énergie stable'),
        tr('Protéines à chaque repas et glucides complets (avoine, pain complet). Limite le café après 14 h pour mieux dormir ce soir.')));
  }
  if (s.contains(Symptom.fringales)) {
    out.add(Advice(AdviceKind.nutrition, tr('Calme les fringales'),
        tr('Prends un en-cas protéiné (yaourt, œuf, poignée d\'amandes) et un grand verre d\'eau. Les fringales viennent souvent d\'un repas trop léger ou d\'un manque de sommeil.')));
  }
  if (s.contains(Symptom.regles)) {
    out.add(Advice(AdviceKind.nutrition, tr('Pendant les règles'),
        tr('Aliments riches en fer et magnésium (lentilles, épinards, chocolat noir, amandes), une bouillotte, et une marche douce si tu peux.')));
  }

  // ----- Repos -----
  if (s.contains(Symptom.malDormi) || s.contains(Symptom.fatigue) || s.contains(Symptom.fievre)) {
    out.add(Advice(AdviceKind.repos, tr('Couche-toi plus tôt ce soir'),
        tr('Vise 30 à 60 min de sommeil en plus : écrans éteints 1 h avant, chambre fraîche et sombre. Une sieste de 20 min est permise.')));
  }
  if (s.contains(Symptom.stress)) {
    out.add(Advice(AdviceKind.repos, tr('Prends 10 minutes pour toi'),
        tr('Respiration 4-6 (inspire 4 s, expire 6 s) pendant 5 min, puis une marche dehors. Ton coach est là si tu veux en parler.')));
  }

  // ----- Quand consulter -----
  if (s.contains(Symptom.fievre)) {
    out.add(Advice(AdviceKind.medecin, tr('Quand consulter un médecin'),
        tr('Si la fièvre dépasse 39 °C, dure plus de 3 jours, ou s\'accompagne de difficultés à respirer, douleur dans la poitrine ou raideur de la nuque : consulte sans attendre.')));
  } else if (s.contains(Symptom.douleur) && strong) {
    out.add(Advice(AdviceKind.medecin, tr('Fais vérifier cette douleur'),
        tr('Une douleur forte, un gonflement ou une articulation qui bloque doivent être vus par un médecin ou un kiné.')));
  } else if (s.contains(Symptom.digestif) && strong) {
    out.add(Advice(AdviceKind.medecin, tr('Quand consulter un médecin'),
        tr('Si les troubles durent plus de 48 h, s\'il y a du sang, ou si tu n\'arrives pas à boire : consulte un médecin.')));
  }
  return out;
}
