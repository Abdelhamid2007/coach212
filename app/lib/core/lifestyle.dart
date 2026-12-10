// Hygiène de vie (questionnaire d'accueil, étape « Ton quotidien ») : sommeil, énergie, stress,
// travail, eau et signes d'un manque possible. Sert à donner des conseils dès le premier jour et
// à régler le niveau d'activité et le sommeil visé. Conseils généraux : jamais un diagnostic.
import 'package:coach212/l10n/l10n.dart';

import 'models.dart';

/// Type de travail : il fixe le niveau d'activité de base du profil.
enum WorkType {
  assis('Assis', '🪑'),
  debout('Debout, je marche', '🚶'),
  physique('Physique', '🏗️'),
  sansEmploi('Pas de travail en ce moment', '🏠');

  const WorkType(this.labelFr, this.emoji);
  final String labelFr;
  final String emoji;
  String get label => tr(labelFr);
}

/// Signes d'un manque possible ou d'habitudes à surveiller (choix multiple).
enum LifeSign {
  crampes('Crampes, paupière qui saute', '⚡'),
  cheveux('Cheveux ou ongles fragiles', '💅'),
  essouffle('Pâleur, vite essoufflé(e)', '🫁'),
  soleil('Peu de soleil', '🌥️'),
  peuViande('Peu de viande rouge ou de lentilles', '🥩'),
  peuLaitages('Peu de laitages', '🥛'),
  peuFruits('Peu de fruits et légumes', '🥦'),
  sucre('Envies de sucre', '🍫'),
  ecrans('Écrans tard le soir', '📱'),
  cafe('Plus de 3 cafés ou thés par jour', '☕');

  const LifeSign(this.labelFr, this.emoji);
  final String labelFr;
  final String emoji;
  String get label => tr(labelFr);
}

/// Fatigue dans la journée.
const fatigueLabels = ['Jamais', 'Parfois', 'Souvent', 'Tout le temps'];
const fatigueEmojis = ['⚡', '🙂', '🥱', '😵'];

/// Stress (1 à 5) et qualité du sommeil (1 à 5).
const stressEmojis = ['😌', '🙂', '😐', '😟', '😫'];
const stressLabels = ['Zen', 'Calme', 'Ça va', 'Tendu(e)', 'Débordé(e)'];
const sleepEmojis = ['😫', '😕', '😐', '🙂', '😴'];
const sleepLabels = ['Très mal', 'Mal', 'Moyen', 'Bien', 'Très bien'];

class Lifestyle {
  Lifestyle({
    this.sleepActual = 7,
    this.sleepQuality = 3,
    this.fatigue = 1,
    this.stress = 3,
    this.workHours = 8,
    this.workType = WorkType.assis,
    this.waterGlasses = 6,
    List<LifeSign>? signs,
  }) : signs = signs ?? [];

  /// Heures de sommeil réelles d'une nuit habituelle.
  double sleepActual;
  /// Ressenti au réveil (1 = très mal … 5 = très bien).
  int sleepQuality;
  /// Fatigue dans la journée (0 = jamais … 3 = tout le temps).
  int fatigue;
  /// Stress (1 = zen … 5 = débordé).
  int stress;
  /// Heures de travail par jour (trajets compris).
  double workHours;
  WorkType workType;
  /// Verres d'eau (250 ml) par jour aujourd'hui.
  int waterGlasses;
  List<LifeSign> signs;

  bool has(LifeSign s) => signs.contains(s);

  Map<String, dynamic> toJson() => {
        'sleepActual': sleepActual,
        'sleepQuality': sleepQuality,
        'fatigue': fatigue,
        'stress': stress,
        'workHours': workHours,
        'workType': workType.name,
        'waterGlasses': waterGlasses,
        'signs': signs.map((s) => s.name).toList(),
      };

  factory Lifestyle.fromJson(Map<String, dynamic> j) => Lifestyle(
        sleepActual: (j['sleepActual'] as num?)?.toDouble() ?? 7,
        sleepQuality: ((j['sleepQuality'] as num?)?.toInt() ?? 3).clamp(1, 5),
        fatigue: ((j['fatigue'] as num?)?.toInt() ?? 1).clamp(0, 3),
        stress: ((j['stress'] as num?)?.toInt() ?? 3).clamp(1, 5),
        workHours: (j['workHours'] as num?)?.toDouble() ?? 8,
        workType: WorkType.values.firstWhere((w) => w.name == j['workType'], orElse: () => WorkType.assis),
        waterGlasses: (j['waterGlasses'] as num?)?.toInt() ?? 6,
        signs: [
          for (final n in (j['signs'] as List? ?? []))
            for (final s in LifeSign.values)
              if (s.name == n) s,
        ],
      );
}

/// Niveau d'activité de base selon le travail et le nombre de séances prévues.
ActivityLevel activityFor(Lifestyle l, int trainingDays) {
  final base = switch (l.workType) {
    WorkType.assis || WorkType.sansEmploi => 0,
    WorkType.debout => 1,
    WorkType.physique => 2,
  };
  final sport = trainingDays >= 6 ? 2 : (trainingDays >= 3 ? 1 : 0);
  return ActivityLevel.values[(base + sport).clamp(0, ActivityLevel.values.length - 1)];
}

/// Sommeil visé (6 à 9,5 h, par demi-heure) : au moins 7 h 30, ou un peu plus si la fatigue est là.
double sleepGoalFor(Lifestyle l) {
  final want = l.sleepActual < 7 || l.fatigue >= 2 || l.sleepQuality <= 2 ? 8.0 : 7.5;
  return (want.clamp(6.0, 9.5) * 2).round() / 2;
}

enum InsightKind { sommeil, energie, stress, travail, eau, nutrition, medecin }

class Insight {
  const Insight(this.kind, this.emoji, this.title, this.text);
  final InsightKind kind;
  final String emoji;
  final String title;
  final String text;
}

/// Score d'hygiène de vie (0 à 100) : sommeil, énergie, stress, eau et signes cochés.
int lifestyleScore(Lifestyle l) {
  var s = 100.0;
  if (l.sleepActual < 7) s -= (7 - l.sleepActual) * 8;
  s -= (5 - l.sleepQuality) * 4;
  s -= l.fatigue * 7;
  s -= (l.stress - 1) * 5;
  if (l.waterGlasses < 8) s -= (8 - l.waterGlasses) * 2;
  if (l.workHours > 9) s -= (l.workHours - 9) * 3;
  s -= l.signs.length * 3;
  return s.round().clamp(0, 100);
}

/// Conseils personnalisés tirés du questionnaire (les plus importants d'abord).
List<Insight> lifestyleInsights(Lifestyle l, Profile p) {
  final out = <Insight>[];
  if (l.sleepActual < 7 || l.sleepQuality <= 2) {
    out.add(Insight(InsightKind.sommeil, '😴', tr('Ton sommeil d\'abord'),
        tr('Vise ${_h(sleepGoalFor(l))} par nuit : coucher à heure fixe, pas d\'écran 30 min avant. Un manque de sommeil augmente la faim et freine les progrès.')));
  }
  if (l.fatigue >= 2) {
    out.add(Insight(InsightKind.energie, '🔋', tr('Fatigue fréquente'),
        tr('Petit-déjeuner avec des protéines, 10 min de marche au soleil et de l\'eau régulièrement. Si la fatigue dure plus de 3 semaines, fais une prise de sang (fer, vitamine D, thyroïde).')));
  }
  if (l.stress >= 4) {
    out.add(Insight(InsightKind.stress, '🧘', tr('Stress élevé'),
        tr('2 minutes de cohérence cardiaque matin et soir (tuile « Respirer & se concentrer »). Tes séances restent modérées les jours chargés.')));
  }
  if (l.workHours >= 10) {
    out.add(Insight(InsightKind.travail, '💼', tr('Grosses journées'),
        tr('Séances courtes de 45 min, repas préparés à l\'avance et des pauses debout toutes les heures.')));
  } else if (l.workType == WorkType.assis) {
    out.add(Insight(InsightKind.travail, '🪑', tr('Travail assis'),
        tr('Lève-toi 3 minutes chaque heure : tes pas comptent autant que ta séance pour brûler des calories.')));
  }
  if (l.waterGlasses < 6) {
    out.add(Insight(InsightKind.eau, '💧', tr('Bois plus d\'eau'),
        tr('Tu bois environ ${(l.waterGlasses * 0.25).toStringAsFixed(1)} L. Les rappels t\'aideront à monter petit à petit vers ton objectif.')));
  }
  if (l.has(LifeSign.crampes)) {
    out.add(Insight(InsightKind.nutrition, '⚡', tr('Magnésium'),
        tr('Crampes : amandes, chocolat noir, épinards, pois chiches et eau minérale riche en magnésium.')));
  }
  if (l.has(LifeSign.essouffle) || l.has(LifeSign.cheveux) || (l.has(LifeSign.peuViande) && p.sex == Sex.femme)) {
    out.add(Insight(InsightKind.nutrition, '🩸', tr('Fer'),
        tr('Lentilles, viande rouge, foie, sardines, avec un agrume pour mieux l\'absorber. Le thé juste après le repas freine le fer.')));
  }
  if (l.has(LifeSign.soleil)) {
    out.add(Insight(InsightKind.nutrition, '☀️', tr('Vitamine D'),
        tr('15 min de soleil sur les bras par jour, sardines et œufs. Un manque est fréquent : un simple dosage suffit à le savoir.')));
  }
  if (l.has(LifeSign.peuLaitages)) {
    out.add(Insight(InsightKind.nutrition, '🦴', tr('Calcium'),
        tr('Lben, raïbi, fromage blanc, amandes ou sardines avec les arêtes.')));
  }
  if (l.has(LifeSign.peuFruits)) {
    out.add(Insight(InsightKind.nutrition, '🥦', tr('Fibres et vitamines'),
        tr('Une poignée de légumes à chaque repas et 2 fruits par jour : ton plan de repas les ajoute.')));
  }
  if (l.has(LifeSign.sucre)) {
    out.add(Insight(InsightKind.nutrition, '🍫', tr('Envies de sucre'),
        tr('Des protéines à chaque repas et un snack prévu l\'après-midi calment les fringales.')));
  }
  if (l.has(LifeSign.cafe)) {
    out.add(Insight(InsightKind.sommeil, '☕', tr('Caféine'),
        tr('Dernier café ou thé avant 15 h pour mieux dormir.')));
  }
  if (l.has(LifeSign.ecrans)) {
    out.add(Insight(InsightKind.sommeil, '📱', tr('Écrans le soir'),
        tr('Mode nuit et téléphone posé 30 min avant de dormir.')));
  }
  final signsCount = [LifeSign.crampes, LifeSign.cheveux, LifeSign.essouffle].where(l.has).length;
  if (signsCount >= 2 || (l.fatigue == 3 && signsCount >= 1)) {
    out.add(Insight(InsightKind.medecin, '🩺', tr('Parles-en à ton médecin'),
        tr('Plusieurs signes ensemble peuvent venir d\'un manque. Une prise de sang le dira ; tu pourras l\'importer dans « Mes analyses ».')));
  }
  return out;
}

String _h(double h) => h == h.roundToDouble() ? '${h.toInt()} h' : '${h.floor()} h 30';
