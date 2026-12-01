// Recettes pas à pas des plats de départ : temps de préparation et étapes courtes.
// Les quantités viennent du plan (grammages ajustés au client), pas de la recette.
import 'package:coach212/l10n/l10n.dart';

import 'dishes.dart';

class Recipe {
  const Recipe(this.minutes, this.stepsFr);
  final int minutes;
  final List<String> stepsFr;
  List<String> get steps => [for (final s in stepsFr) tr(s)];
}

const _recipes = <String, Recipe>{
  'bf_omelette_pain': Recipe(10, [
    'Bats les œufs et les blancs avec les herbes hachées, une pincée de sel et de cumin.',
    'Chauffe l\'huile dans une poêle, verse et laisse cuire 3 à 4 min à feu moyen, puis plie l\'omelette.',
    'Sers avec le pain complet et la tomate en tranches.',
  ]),
  'bf_avoine_lben': Recipe(5, [
    'Verse les flocons d\'avoine dans un bol et couvre de lben.',
    'Laisse gonfler 5 min (ou toute la nuit au frigo).',
    'Ajoute la banane en rondelles et les amandes concassées.',
  ]),
  'bf_avoine_lait_sl': Recipe(8, [
    'Fais chauffer le lait et l\'avoine dans une casserole 4 à 5 min en remuant.',
    'Verse dans un bol et laisse tiédir.',
    'Ajoute les fraises coupées et les noix.',
  ]),
  'bf_jben_pain': Recipe(5, [
    'Coupe le concombre en rondelles.',
    'Tartine le pain d\'orge de jben et arrose d\'un filet d\'huile d\'olive.',
    'Sers avec les olives et le concombre.',
  ]),
  'bf_msemen_light': Recipe(12, [
    'Fais cuire les œufs 9 min dans l\'eau bouillante, puis passe-les sous l\'eau froide.',
    'Réchauffe le msemen à la poêle sans matière grasse.',
    'Sers avec le thé à la menthe sans sucre.',
  ]),
  'bf_baghrir': Recipe(5, [
    'Réchauffe les baghrir 1 min à la poêle.',
    'Mélange le fromage frais 0 % avec le miel.',
    'Tartine les baghrir ou trempe-les dans le mélange.',
  ]),
  'bf_bissara': Recipe(45, [
    'Rince les fèves et fais-les cuire 35 à 40 min dans l\'eau avec l\'ail et le cumin, jusqu\'à ce qu\'elles s\'écrasent.',
    'Mixe en soupe épaisse, ajuste avec un peu d\'eau chaude et le sel.',
    'Sers avec un filet d\'huile d\'olive, du cumin, du paprika et le pain d\'orge.',
  ]),
  'bf_skyr_fruits': Recipe(5, [
    'Verse le yaourt dans un bol.',
    'Ajoute le kiwi en morceaux, les flocons d\'avoine et les noix.',
  ]),
  'bf_patate_oeufs': Recipe(20, [
    'Coupe la patate douce en cubes et fais-la cuire 12 min à la vapeur ou à l\'eau.',
    'Fais revenir les épinards 2 min dans l\'huile.',
    'Ajoute les œufs battus et remue jusqu\'à ce qu\'ils soient pris. Sers avec la patate douce.',
  ]),
  'tajine_poulet_citron': Recipe(50, [
    'Fais revenir l\'oignon émincé dans l\'huile avec le gingembre, le curcuma et un peu de safran.',
    'Ajoute le poulet, un verre d\'eau, couvre et laisse mijoter 35 min à feu doux.',
    'Ajoute les olives et le citron confit en lamelles, laisse réduire 10 min.',
    'Sers avec le pain complet.',
  ]),
  'tajine_kefta': Recipe(35, [
    'Mélange la viande hachée avec le cumin, le paprika, le persil et forme des petites boulettes.',
    'Fais cuire les tomates râpées et l\'oignon 10 min avec l\'huile et les épices.',
    'Ajoute les boulettes, couvre et laisse cuire 15 min.',
    'Casse l\'œuf au centre, couvre 4 min jusqu\'à ce que le blanc soit pris. Sers avec le pain.',
  ]),
  'tajine_poisson': Recipe(45, [
    'Mixe la coriandre, le persil, l\'ail, le cumin, le paprika et le jus de citron : c\'est la chermoula.',
    'Fais mariner le merlan 15 min dans la moitié de la chermoula.',
    'Dispose les pommes de terre, les carottes, les tomates et le poivron dans le tajine, puis le poisson, et verse le reste de chermoula avec un demi-verre d\'eau.',
    'Couvre et cuis 30 min à feu doux.',
  ]),
  'tajine_legumes_boeuf': Recipe(75, [
    'Fais revenir le bœuf en morceaux avec l\'huile, le gingembre, le poivre et le curcuma.',
    'Couvre d\'eau et laisse mijoter 45 min.',
    'Ajoute les carottes, le navet, la pomme de terre puis la courgette, et cuis encore 20 min.',
  ]),
  'couscous_poulet': Recipe(70, [
    'Fais revenir le poulet avec l\'oignon, les épices et l\'huile, couvre d\'eau et laisse cuire 20 min.',
    'Ajoute les carottes, le navet et le chou, puis 15 min plus tard la courgette, le potiron et les pois chiches.',
    'Pendant ce temps, mouille la semoule d\'eau salée, égraine-la et passe-la 2 fois à la vapeur (couscoussier) 15 min.',
    'Dispose la semoule, la viande au centre, les légumes autour et arrose d\'un peu de bouillon.',
  ]),
  'couscous_orge_boeuf': Recipe(80, [
    'Fais revenir le bœuf avec les épices et l\'huile, couvre d\'eau et laisse cuire 40 min.',
    'Ajoute les carottes, puis la courgette et le potiron, et cuis 20 min.',
    'Mouille le couscous d\'orge, puis cuis-le 2 fois 15 min à la vapeur au-dessus du bouillon.',
    'Sers le couscous avec la viande, les légumes et un peu de bouillon.',
  ]),
  'loubia': Recipe(70, [
    'Fais tremper les haricots la veille, puis rince-les.',
    'Mets-les dans une cocotte avec la tomate râpée, l\'oignon, le concentré, l\'huile, le cumin, le paprika, l\'ail et couvre d\'eau.',
    'Laisse mijoter 1 h jusqu\'à ce que les haricots soient tendres et la sauce épaisse. Sale en fin de cuisson.',
    'Sers avec le pain d\'orge.',
  ]),
  'adas': Recipe(40, [
    'Rince les lentilles.',
    'Mets-les dans une casserole avec les carottes en dés, la tomate râpée, l\'oignon, l\'huile, le cumin et le paprika, couvre d\'eau.',
    'Laisse cuire 30 min à feu moyen. Pendant ce temps, cuis l\'œuf 9 min.',
    'Sale en fin de cuisson et sers avec l\'œuf dur.',
  ]),
  'poulet_riz_salade': Recipe(30, [
    'Fais cuire le riz 12 à 15 min dans l\'eau bouillante, puis égoutte.',
    'Assaisonne le poulet (cumin, paprika, ail) et fais-le griller 6 à 7 min de chaque côté.',
    'Coupe la tomate, le concombre et l\'oignon en petits dés, ajoute les herbes et l\'huile d\'olive : c\'est la salade marocaine.',
  ]),
  'poulet_patate': Recipe(40, [
    'Fais mariner le poulet dans la chermoula (herbes, ail, cumin, paprika, citron).',
    'Coupe la patate douce en quartiers et fais-la rôtir 25 min au four à 200 °C avec un peu d\'huile.',
    'Fais cuire le poulet au four ou à la poêle 15 min, et les haricots verts 10 min à la vapeur.',
  ]),
  'dinde_quinoa': Recipe(30, [
    'Rince le quinoa et fais-le cuire 12 min dans deux fois son volume d\'eau.',
    'Coupe la dinde en cubes, assaisonne et monte les brochettes.',
    'Fais griller les brochettes, la courgette et le poivron en tranches 10 à 12 min.',
  ]),
  'sardines_pdt': Recipe(30, [
    'Fais cuire les pommes de terre 20 min à l\'eau.',
    'Frotte les sardines avec un peu de chermoula et fais-les griller 3 à 4 min de chaque côté.',
    'Sers avec la salade, la tomate et un filet d\'huile d\'olive.',
  ]),
  'dorade_riz': Recipe(40, [
    'Fais cuire le riz complet 25 min dans l\'eau.',
    'Pose la dorade sur les carottes et la courgette en rondelles, ajoute les herbes, le citron et l\'huile.',
    'Enfourne 25 min à 200 °C.',
  ]),
  'thon_salade': Recipe(25, [
    'Fais cuire les pommes de terre 20 min et l\'œuf 9 min.',
    'Coupe la tomate, le concombre et les pommes de terre en dés.',
    'Ajoute le thon égoutté, l\'œuf en quartiers, les olives et l\'huile d\'olive.',
  ]),
  'zaalouk_poulet': Recipe(40, [
    'Fais cuire l\'aubergine en dés à la vapeur 15 min (ou grille-la).',
    'Écrase-la dans une poêle avec la tomate râpée, l\'ail, le cumin, le paprika et l\'huile, et laisse compoter 15 min.',
    'Fais griller le poulet assaisonné 12 min et sers avec le zaalouk et le pain d\'orge.',
  ]),
  'taktouka_kefta': Recipe(40, [
    'Fais griller les poivrons, retire la peau et coupe-les en lanières.',
    'Fais-les cuire 15 min avec la tomate râpée, l\'ail, le cumin, le paprika et l\'huile.',
    'Façonne la kefta en boudins et fais-la griller 8 à 10 min. Sers avec le pain complet.',
  ]),
  'pates_poulet': Recipe(25, [
    'Fais cuire les pâtes 10 min dans l\'eau bouillante salée.',
    'Fais dorer le poulet en dés dans l\'huile, ajoute la courgette, puis le concentré dilué dans un peu d\'eau.',
    'Laisse mijoter 5 min et mélange avec les pâtes.',
  ]),
  'boeuf_riz_lowfodmap': Recipe(30, [
    'Fais cuire le riz 12 à 15 min.',
    'Fais sauter le bœuf en lanières 3 min à feu vif dans l\'huile, puis retire-le.',
    'Fais sauter les carottes et la courgette 6 min, remets le bœuf et ajoute les herbes (sans ail ni oignon).',
  ]),
  'poulet_pdt_doux': Recipe(30, [
    'Fais cuire le poulet, les pommes de terre et les haricots verts à la vapeur 20 à 25 min.',
    'Arrose d\'un filet d\'huile d\'olive et ajoute les herbes. Pas d\'épices fortes.',
  ]),
  'foie_chermoula': Recipe(20, [
    'Coupe le foie en lamelles et fais-le mariner 10 min dans la chermoula (herbes, ail, cumin, paprika).',
    'Fais-le sauter 3 à 4 min à feu vif : il doit rester tendre.',
    'Sers avec la salade, la tomate et le pain.',
  ]),
  'ftour_harira': Recipe(60, [
    'Fais revenir la viande avec l\'oignon, les herbes et les épices, ajoute les lentilles, les pois chiches et la tomate mixée, couvre d\'eau.',
    'Laisse cuire 40 min.',
    'Ajoute les vermicelles et 2 cuillères de farine délayée dans l\'eau pour épaissir, cuis encore 10 min en remuant.',
    'Sers avec les dattes et l\'œuf dur.',
  ]),
  'ftour_chorba': Recipe(45, [
    'Fais cuire le poulet en dés avec les carottes, la courgette et les herbes dans l\'eau 30 min.',
    'Ajoute les vermicelles et cuis 8 min.',
    'Sers avec les dattes et le verre de lben.',
  ]),
  'ftour_doux': Recipe(40, [
    'Fais cuire le potiron et la carotte 25 min dans l\'eau, puis mixe en velouté.',
    'Fais cuire le riz 15 min et le poulet à la vapeur.',
    'Sers la soupe, puis le poulet et le riz, avec les dattes.',
  ]),
};

const _quick = Recipe(3, ['Prépare et sers : rien à cuire.']);

/// Recette d'un plat. Un snack sans recette se prépare en 3 min ; un plat ajouté sans recette
/// reçoit des étapes génériques.
Recipe recipeFor(Dish d) =>
    _recipes[d.id] ??
    (d.id.startsWith('sn_')
        ? _quick
        : const Recipe(30, [
            'Prépare et pèse les ingrédients aux quantités indiquées.',
            'Fais cuire les protéines (grillées, au four ou à la vapeur) et les féculents à part.',
            'Ajoute les légumes et l\'huile en fin de cuisson, assaisonne avec herbes et épices plutôt que du sel.',
          ]));
