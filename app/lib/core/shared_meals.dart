// Plat partagé (tajine en famille, couscous du vendredi…) et repas dehors (snack, restaurant) :
// estimations par portion « moyenne » pour noter un repas qu'on ne pèse pas.
// Valeurs moyennes de recettes marocaines courantes : ce sont des ESTIMATIONS, l'app le dit.
import 'package:coach212/l10n/l10n.dart';

import 'dishes.dart';

enum MealOutKind { shared, outside }

class SharedMeal {
  const SharedMeal(this.id, this.nameFr, this.kind, this.portion, this.macros, {this.withBread = false});
  final String id;
  final String nameFr;
  String get name => tr(nameFr);
  final MealOutKind kind;
  /// Ce que représente une portion moyenne (affiché au client).
  final String portion;
  /// Macros d'une portion moyenne, sans pain.
  final Macros macros;
  /// Plat qu'on mange d'habitude avec du pain (tajine, loubia…) : le nombre de morceaux est demandé.
  final bool withBread;
}

/// Un morceau de pain (1/4 de khobz rond, environ 60 g).
const breadPiece = Macros(160, 5, 32, 1, 1.5, 300);

const sharedMeals = <SharedMeal>[
  SharedMeal('tajine_poulet', 'Tajine de poulet (citron, olives)', MealOutKind.shared, '1 cuisse ou 2 morceaux + sauce et légumes', Macros(430, 32, 14, 27, 4, 900), withBread: true),
  SharedMeal('tajine_viande', 'Tajine de viande (pruneaux ou légumes)', MealOutKind.shared, '150 g de viande + sauce et légumes', Macros(520, 34, 22, 32, 5, 850), withBread: true),
  SharedMeal('tajine_kefta', 'Tajine de kefta aux œufs', MealOutKind.shared, '6 boulettes + 1 œuf + sauce tomate', Macros(480, 30, 10, 35, 3, 950), withBread: true),
  SharedMeal('tajine_poisson', 'Tajine de poisson', MealOutKind.shared, '200 g de poisson + légumes', Macros(360, 35, 18, 16, 5, 900), withBread: true),
  SharedMeal('couscous', 'Couscous aux sept légumes', MealOutKind.shared, '1 assiette (semoule, légumes, viande)', Macros(700, 32, 95, 20, 9, 1100)),
  SharedMeal('rfissa', 'Rfissa', MealOutKind.shared, '1 assiette (msemen, poulet, lentilles)', Macros(780, 38, 80, 32, 7, 1200)),
  SharedMeal('loubia', 'Loubia (haricots blancs)', MealOutKind.shared, '1 bol', Macros(330, 16, 45, 9, 12, 800), withBread: true),
  SharedMeal('adass', 'Adass (lentilles)', MealOutKind.shared, '1 bol', Macros(300, 17, 42, 7, 10, 750), withBread: true),
  SharedMeal('harira', 'Harira', MealOutKind.shared, '1 bol', Macros(250, 12, 35, 6, 6, 900)),
  SharedMeal('pastilla', 'Pastilla au poulet', MealOutKind.shared, '1 part (1/8)', Macros(450, 22, 38, 23, 2, 600)),
  SharedMeal('seffa', 'Seffa (vermicelles sucrés)', MealOutKind.shared, '1 assiette', Macros(620, 18, 95, 18, 3, 300)),
  SharedMeal('panini_poulet', 'Panini au poulet', MealOutKind.outside, '1 panini', Macros(620, 32, 62, 25, 3, 1300)),
  SharedMeal('tacos', 'Tacos poulet-frites', MealOutKind.outside, '1 tacos (taille M)', Macros(980, 40, 95, 48, 5, 2200)),
  SharedMeal('shawarma', 'Sandwich shawarma', MealOutKind.outside, '1 sandwich', Macros(650, 35, 55, 30, 3, 1400)),
  SharedMeal('sandwich_thon', 'Sandwich au thon', MealOutKind.outside, '1/2 baguette', Macros(520, 26, 60, 18, 3, 1100)),
  SharedMeal('pizza', 'Pizza (2 parts)', MealOutKind.outside, '2 parts d\'une pizza moyenne', Macros(560, 24, 66, 21, 3, 1300)),
  SharedMeal('burger', 'Burger et frites', MealOutKind.outside, '1 burger + petite frite', Macros(850, 32, 80, 43, 5, 1500)),
  SharedMeal('brochettes', 'Brochettes grillées', MealOutKind.outside, '3 brochettes + salade, sans pain', Macros(380, 40, 6, 22, 2, 800)),
  SharedMeal('poulet_roti', 'Poulet rôti et frites', MealOutKind.outside, '1/4 de poulet + frites', Macros(820, 45, 55, 46, 5, 1200)),
  SharedMeal('salade_composee', 'Salade composée', MealOutKind.outside, '1 grande assiette', Macros(420, 22, 25, 25, 6, 900)),
  SharedMeal('msemen_farci', 'Msemen farci (khlii ou kefta)', MealOutKind.outside, '1 msemen', Macros(480, 15, 48, 25, 2, 800)),
  SharedMeal('jus_avocat', 'Jus d\'avocat (panaché)', MealOutKind.outside, '1 grand verre', Macros(420, 7, 50, 22, 6, 100)),
];

/// Taille de la portion : petite, moyenne, grande.
enum PortionSize {
  small('Petite', 0.7),
  medium('Moyenne', 1.0),
  large('Grande', 1.4);

  const PortionSize(this.labelFr, this.factor);
  final String labelFr;
  String get label => tr(labelFr);
  final double factor;
}

/// Macros du repas noté : la portion choisie, plus le pain trempé dans la sauce.
Macros sharedMealMacros(SharedMeal m, PortionSize size, int breadPieces) => m.macros.scale(size.factor) + breadPiece.scale(breadPieces.toDouble());
