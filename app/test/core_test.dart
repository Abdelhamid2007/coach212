import 'package:flutter_test/flutter_test.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/season.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/foods.dart';
import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/planner.dart';
import 'package:coach212/core/daily.dart';
import 'package:coach212/core/training.dart';
import 'package:coach212/core/scan.dart';
import 'package:coach212/core/risk.dart';

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 85, activity: ActivityLevel.modere, goal: Goal.perteGras);

void main() {
  group('Nutrition', () {
    test('Mifflin-St Jeor', () {
      expect(bmr(homme()), closeTo(10 * 85 + 6.25 * 180 - 150 + 5, 0.01));
      final f = Profile(sex: Sex.femme, age: 25, heightCm: 165, weightKg: 60);
      expect(bmr(f), closeTo(600 + 1031.25 - 125 - 161, 0.01));
    });
    test('déficit perte de gras et macros cohérentes', () {
      final p = homme();
      final t = computeTargets(p);
      expect(t.kcal, closeTo(tdee(p) * 0.8, 1));
      expect(t.proteinG, 170);
      final sum = t.proteinG * 4 + t.fatG * 9 + t.carbsG * 4;
      expect(sum, closeTo(t.kcal, 15));
    });
    test('plancher de calories', () {
      final p = Profile(sex: Sex.femme, age: 60, heightCm: 150, weightKg: 45, activity: ActivityLevel.sedentaire, goal: Goal.seche);
      expect(computeTargets(p).kcal, 1200);
    });
    test('diabète : glucides limités à 40 %', () {
      final p = homme()..conditions = [Condition.diabete]..goal = Goal.maintien;
      final t = computeTargets(p);
      expect(t.carbsG * 4 / t.kcal, lessThanOrEqualTo(0.41));
    });
    test('eau, sel, pas selon le jour', () {
      final p = homme()..conditions = [Condition.hypertension];
      final train = computeTargets(p, day: DayContext(mode: DayMode.teletravail, place: TrainingPlace.maison));
      final rest = computeTargets(p, day: DayContext(mode: DayMode.bureau));
      expect(train.waterMl - rest.waterMl, 500);
      expect(train.saltG, 3.75);
      expect(train.steps, 12000);
      expect(rest.steps, 10000);
      final fast = computeTargets(p, day: DayContext(mode: DayMode.jeune, fasting: true));
      expect(fast.steps, 8000);
    });
    test('ajustements du coach', () {
      final t = computeTargets(homme(), overrides: TargetOverrides(kcal: 2000, steps: 7000));
      expect(t.kcal, 2000);
      expect(t.steps, 7000);
      expect(t.proteinG * 4 + t.fatG * 9 + t.carbsG * 4, closeTo(2000, 10));
    });
    test('US Navy', () {
      final bf = navyBodyFat(sex: Sex.homme, heightCm: 180, waistCm: 90, neckCm: 38);
      expect(bf, closeTo(19.0, 1.5));
      final bfF = navyBodyFat(sex: Sex.femme, heightCm: 165, waistCm: 75, neckCm: 33, hipCm: 100);
      expect(bfF, closeTo(29.5, 2));
      expect(navyBodyFat(sex: Sex.homme, heightCm: 180, waistCm: 30, neckCm: 38), isNull);
    });
    test('structure des repas', () {
      final p = homme();
      expect(suggestMealStructure(p, DayContext(mode: DayMode.jeune, fasting: true)).structure, MealStructure.deuxPlusSnack);
      expect(suggestMealStructure(p..conditions = [Condition.reflux], null).structure, MealStructure.cinqPetits);
      for (final s in MealStructure.values) {
        for (final f in [false, true]) {
          final total = slotsFor(s, fasting: f).fold(0.0, (a, b) => a + b.$2);
          expect(total, closeTo(1, 0.001), reason: '$s $f');
        }
      }
    });
    test('le nombre de repas choisi par le client est respecté', () {
      final p = homme()
        ..mealStructure = MealStructure.trois
        ..conditions = [Condition.diabete];
      // Santé : un conseil, plus une obligation.
      final advice = suggestMealStructure(p, null);
      expect(advice.structure, MealStructure.trois);
      expect(advice.reason, contains('Conseil santé'));
      // Jeûne : la structure du Ramadan reste prioritaire.
      expect(suggestMealStructure(p, DayContext(mode: DayMode.jeune, fasting: true)).structure, MealStructure.deuxPlusSnack);
      // Coach IA : son choix ne remplace pas celui du client (anciens réglages compris).
      final ai = TargetOverrides(mealStructure: MealStructure.troisPlusDeuxSnacks, mealStructureBy: 'ai');
      expect(forcedMealStructure(ai, p), isNull);
      expect(forcedMealStructure(TargetOverrides(mealStructure: MealStructure.troisPlusDeuxSnacks), p, legacyAi: true), isNull);
      expect(forcedMealStructure(ai, homme())?.$1, MealStructure.troisPlusDeuxSnacks);
      // Coach humain : son choix reste prioritaire.
      final coach = TargetOverrides(mealStructure: MealStructure.troisPlusDeuxSnacks, mealStructureBy: 'coach');
      expect(forcedMealStructure(coach, p)?.$1, MealStructure.troisPlusDeuxSnacks);
      expect(forcedMealStructure(TargetOverrides(mealStructure: MealStructure.troisPlusDeuxSnacks), p)?.$1, MealStructure.troisPlusDeuxSnacks);
      final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.repos), dishes: starterDishes,
          forcedStructure: forcedMealStructure(ai, p)?.$1);
      expect(plan.structure, MealStructure.trois);
      expect(plan.meals.length, 3);
      expect(TargetOverrides.fromJson(coach.toJson()).mealStructureBy, 'coach');
    });
  });

  group('Aliments et plats', () {
    test('tous les ingrédients existent et les plats ont des calories raisonnables', () {
      final ids = <String>{};
      for (final d in starterDishes) {
        expect(ids.add(d.id), isTrue, reason: 'id dupliqué ${d.id}');
        for (final i in d.ingredients) {
          expect(foodById.containsKey(i.foodId), isTrue, reason: '${d.id}: ${i.foodId}');
        }
        final k = d.macros.kcal;
        if (d.slots.contains(Slot.snack)) {
          expect(k, inInclusiveRange(80, 450), reason: d.name);
        } else {
          expect(k, inInclusiveRange(250, 900), reason: '${d.name} = $k');
        }
      }
    });
    test('macros des aliments cohérentes avec les calories', () {
      for (final f in foods) {
        if (f.kcal < 30) continue;
        final est = f.protein * 4 + f.carbs * 4 + f.fat * 9;
        expect((est - f.kcal).abs() / f.kcal, lessThan(0.25), reason: '${f.name}: $est vs ${f.kcal}');
      }
    });
  });

  group('Planificateur', () {
    test('respecte allergies et maladies', () {
      final p = homme()
        ..allergies = [Allergen.lactose, Allergen.fruitsCoque]
        ..conditions = [Condition.sii, Condition.reflux];
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: computeTargets(p), day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        for (final m in plan.meals) {
          expect(m.dish.allergens.intersection({Allergen.lactose, Allergen.fruitsCoque}), isEmpty);
          expect(m.dish.highFodmap, isFalse, reason: m.dish.name);
          expect(m.dish.refluxTrigger, isFalse, reason: m.dish.name);
        }
      }
    });
    test('calories du plan proches de l\'objectif', () {
      final p = homme();
      final t = computeTargets(p);
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: t, day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        expect(plan.meals.length, 4);
        expect(plan.total.kcal, closeTo(t.kcal, t.kcal * 0.08), reason: 'jour $day');
      }
    });
    test('snacks raisonnables, total conservé', () {
      final p = homme()..conditions = [Condition.reflux];
      final t = computeTargets(p);
      for (var day = 0; day < 7; day++) {
        final plan = buildDayPlan(profile: p, targets: t, day: DayContext(mode: DayMode.bureau), dishes: starterDishes, dayIndex: day);
        for (final m in plan.meals.where((m) => m.slot == Slot.snack)) {
          expect(m.macros.kcal, lessThanOrEqualTo(m.dish.macros.kcal * 1.65), reason: m.dish.name);
        }
        expect(plan.total.kcal, closeTo(t.kcal, t.kcal * 0.1));
      }
    });
    test('jeûne : ftour, snack, shour', () {
      final p = homme();
      final day = DayContext(mode: DayMode.jeune, fasting: true);
      final plan = buildDayPlan(profile: p, targets: computeTargets(p, day: day), day: day, dishes: starterDishes);
      expect(plan.meals.map((m) => m.slot), [Slot.ftour, Slot.snack, Slot.shour]);
    });
    test('aliment refusé exclu', () {
      final p = homme()..refusedFoods = ['sardine'];
      expect(isCompatible(starterDishes.firstWhere((d) => d.id == 'sardines_pdt'), p), isFalse);
    });
  });

  group('Journée', () {
    test('heure de coucher', () {
      expect(bedtime('07:00', 7.5), '23:15');
      expect(bedtime('08:00', 7), '00:45');
    });
    test('horaires du jeûne à Casablanca (ordre de grandeur)', () {
      final t = fastingTimes(DateTime(2027, 2, 15), 'Casablanca')!;
      final fajrUtc = t.fajr.toUtc();
      final maghribUtc = t.maghrib.toUtc();
      // Mi-février à Casablanca : fajr ≈ 06:00 UTC, maghrib ≈ 18:30 UTC
      expect(fajrUtc.hour * 60 + fajrUtc.minute, closeTo(6 * 60, 25));
      expect(maghribUtc.hour * 60 + maghribUtc.minute, closeTo(18 * 60 + 30, 25));
    });
    test('rappels d\'eau répartis et séance', () {
      final p = homme();
      final r = remindersForDay(p, DayContext(mode: DayMode.bureau, place: TrainingPlace.salle), 3000);
      expect(r.where((e) => e.kind == 'eau').length, 12);
      expect(r.where((e) => e.kind == 'seance').length, 2);
      expect(r.firstWhere((e) => e.kind == 'seance').time, '17:00');
    });
    test('rappels d\'eau : le reste est réparti sur les heures qui restent', () {
      // 3 L, 1,5 L déjà bus d'un coup : 6 verres de 250 ml entre 13 h 45 et 22 h 30, pas avant.
      final r = waterReminders(3000, start: 7 * 60 + 30, end: 22 * 60 + 30, drunkMl: 1500, fromMinutes: 13 * 60 + 45);
      expect(r.length, 6);
      expect(r.first.time, '13:45');
      expect(r.last.time, '22:30');
      expect(r.first.body, contains('Encore 1.5 L'));
      // Objectif atteint ou fin de journée passée : plus de rappels.
      expect(waterReminders(3000, start: 450, end: 1350, drunkMl: 3000), isEmpty);
      expect(waterReminders(3000, start: 450, end: 1350, drunkMl: 500, fromMinutes: 1380), isEmpty);
      // Beaucoup à boire en peu de temps : un rappel toutes les 30 min au plus, plusieurs verres à la fois.
      final late = waterReminders(3000, start: 450, end: 1350, drunkMl: 0, fromMinutes: 1290);
      expect(late.length, 3);
      expect(late.first.title, contains('verres'));
    });
    test('saison : plus d\'eau et des rappels plus rapprochés en été, plus espacés en hiver', () {
      final p = homme();
      expect(seasonOf(DateTime(2026, 7, 15)), Season.ete);
      expect(seasonOf(DateTime(2026, 1, 15)), Season.hiver);
      expect(seasonOf(DateTime(2026, 4, 15)), Season.printemps);
      final summer = computeTargets(p, date: DateTime(2026, 7, 15)).waterMl;
      final winter = computeTargets(p, date: DateTime(2026, 1, 15)).waterMl;
      expect(summer, winter + 500);
      final ctx = DayContext(mode: DayMode.bureau);
      int count(DateTime d) => remindersForDay(p, ctx, 3000, date: d).where((e) => e.kind == 'eau').length;
      expect(count(DateTime(2026, 7, 15)), 15); // 200 ml
      expect(count(DateTime(2026, 4, 15)), 12); // 250 ml
      expect(count(DateTime(2026, 1, 15)), 10); // 300 ml
      // Objectif fixé par le coach : pas de bonus d'été.
      expect(computeTargets(p, date: DateTime(2026, 7, 15), overrides: TargetOverrides(waterMl: 2000)).waterMl, 2000);
    });
    test('rappels placés sur plusieurs jours, sans les passés ni les coupés', () {
      final p = homme();
      final ctx = DayContext(mode: DayMode.bureau, place: TrainingPlace.salle);
      final d1 = DateTime(2026, 11, 30), d2 = DateTime(2026, 12, 1);
      final r = [Reminder('07:10', 'Pesée', '', 'pesee'), Reminder('12:00', 'Eau', '', 'eau'), Reminder('00:30', 'Coucher', '', 'coucher')];
      final t = timedReminders([(d1, r), (d2, r)], now: DateTime(2026, 11, 30, 10), wakeTime: '07:00');
      expect(t.map((e) => e.at).toList(), [
        DateTime(2026, 11, 30, 12),
        DateTime(2026, 12, 1, 0, 30), // après minuit : le lendemain
        DateTime(2026, 12, 1, 7, 10),
        DateTime(2026, 12, 1, 12),
        DateTime(2026, 12, 2, 0, 30),
      ]);
      final off = timedReminders([(d1, r), (d2, r)], now: DateTime(2026, 11, 30, 10), wakeTime: '07:00', disabledKinds: {'coucher'}, waterDoneDays: {d1});
      expect(off.map((e) => e.reminder.kind).toList(), ['pesee', 'eau']);
      // Les rappels réels d'une journée tombent tous dans le futur sur 7 jours.
      final week = timedReminders([for (var i = 0; i < 7; i++) (DateTime(2026, 12, 1 + i), remindersForDay(p, ctx, 3000))], now: DateTime(2026, 11, 30, 23), wakeTime: p.wakeTime);
      expect(week.length, 7 * remindersForDay(p, ctx, 3000).length);
    });
    test('mode du jour par défaut', () {
      final p = homme()..officeDays = [1, 2, 3]..trainingDaysPerWeek = 3;
      expect(defaultDayContext(p, DateTime(2026, 11, 30)).mode, DayMode.bureau); // lundi
      expect(defaultDayContext(p, DateTime(2026, 12, 3)).mode, DayMode.teletravail); // jeudi
      expect(defaultDayContext(p, DateTime(2026, 12, 5)).mode, DayMode.repos); // samedi
      expect(defaultDayContext(p, DateTime(2026, 11, 30), ramadan: true).fasting, isTrue);
    });
    test('ajustement automatique en cas de plateau', () {
      final start = DateTime(2026, 11, 1);
      final flat = [for (var i = 0; i < 18; i++) WeightPoint(start.add(Duration(days: i)), 80 + (i.isEven ? 0.2 : -0.2))];
      final adj = adaptiveAdjustment(Goal.perteGras, flat, 2000);
      expect(adj?.deltaKcal, -100);
      final losing = [for (var i = 0; i < 18; i++) WeightPoint(start.add(Duration(days: i)), 80 - i * 0.07)];
      expect(adaptiveAdjustment(Goal.perteGras, losing, 2000), isNull);
    });
    test('prédiction de la date d\'objectif', () {
      final start = DateTime(2026, 11, 1);
      final pts = [for (var i = 0; i < 21; i++) WeightPoint(start.add(Duration(days: i)), 80 - i * 0.1)];
      final d = predictGoalDate(pts, 75)!;
      expect(d.difference(start.add(const Duration(days: 20))).inDays, closeTo(30, 5));
      expect(predictGoalDate(pts, 85), isNull);
    });
    test('série de jours', () {
      final today = DateTime(2026, 11, 28);
      expect(streak({'2026-11-28', '2026-11-27', '2026-11-26', '2026-11-24'}, today), 3);
      expect(streak({'2026-11-27', '2026-11-26'}, today), 2);
    });
  });

  group('Entraînement', () {
    test('programme maison sans matériel', () {
      final p = homme()..place = TrainingPlace.maison..equipment = [Equipment.aucun]..trainingDaysPerWeek = 3;
      final prog = generateProgram(p);
      expect(prog.workouts.length, 3);
      for (final w in prog.workouts) {
        expect(w.exercises, isNotEmpty);
        for (final e in w.exercises) {
          expect(e.exercise.equipment, isEmpty, reason: e.exercise.name);
        }
      }
    });
    test('programme salle 4 jours, force', () {
      final p = homme()..place = TrainingPlace.salle..trainingDaysPerWeek = 4..goal = Goal.force;
      final prog = generateProgram(p);
      expect(prog.workouts.length, 4);
      // Après les 2 exercices de posture du début de séance.
      final strength = prog.workouts.first.exercises.where((e) => e.exercise.muscle != Muscle.posture);
      expect(strength.first.reps, '3-5');
    });
    test('séance adaptée au jeûne', () {
      final p = homme()..place = TrainingPlace.salle..goal = Goal.force;
      final w = generateProgram(p).workouts.first;
      final a = adaptWorkoutForDay(w, DayContext(mode: DayMode.jeune, fasting: true));
      final i = w.exercises.indexWhere((e) => e.exercise.muscle != Muscle.posture);
      expect(a.exercises[i].sets, w.exercises[i].sets - 1);
      expect(a.exercises[i].reps, '6-8');
    });
    test('1RM', () => expect(estimated1RM(100, 5), closeTo(116.7, 0.1)));
  });

  group('Produits scannés', () {
    final p = {
      'code': '1', 'kind': 'food', 'quantity': '33 cl',
      'nutrition_100g': {'energy_kcal': 42, 'proteins': null, 'carbohydrates': 10.6, 'sugars': 10.6, 'fat': 0, 'fiber': 0, 'salt': 0.25},
    };
    test('macros pour la portion, sel converti en sodium', () {
      final m = scanMacros(p, 330);
      expect(m.kcal, closeTo(138.6, 0.01));
      expect(m.protein, 0);
      expect(m.sodiumMg, closeTo(330, 0.01));
    });
    test('portion par défaut', () {
      expect(defaultGrams(p), 100);
      expect(defaultGrams({'quantity': '20 cl'}), 100);
      expect(defaultGrams({'quantity': '6 cl'}), 60);
      expect(defaultGrams({'quantity': '45 g'}), 45);
      expect(defaultGrams({'quantity': '1 kg'}), 100);
      expect(defaultGrams({}), 100);
    });
    test('journal possible seulement pour un aliment avec calories', () {
      expect(canLog(p), isTrue);
      expect(canLog({'kind': 'cosmetic', 'nutrition_100g': null}), isFalse);
      expect(canLog({'kind': 'food', 'nutrition_100g': {'energy_kcal': null}}), isFalse);
    });
    test('alerte', () {
      expect(ScanAlert.of('rouge'), ScanAlert.rouge);
      expect(ScanAlert.of(null), ScanAlert.ok);
    });
  });

  group('Grossesse et rein', () {
    test('pas de déficit pendant la grossesse', () {
      final p = Profile()..goal = Goal.perteGras..conditions = [Condition.grossesse];
      final base = Profile()..goal = Goal.perteGras;
      expect(computeTargets(p).kcal, greaterThan(computeTargets(base).kcal));
      expect(computeTargets(p).notes.join(), contains('Grossesse'));
    });
    test('maladie rénale : sel limité', () {
      expect(computeTargets(Profile()..conditions = [Condition.renal]).saltG, 3.75);
    });
  });

  group('Vidéos des exercices', () {
    test('recherche YouTube par défaut', () {
      final u = ProgramExercise('pompes', 3, '10', 60).videoUri;
      expect(u.host, 'www.youtube.com');
      expect(u.path, '/results');
      expect(u.queryParameters['search_query'], contains('Pompes'));
    });
    test('vidéo choisie par le coach, conservée en JSON et en jeûne', () {
      final e = ProgramExercise('squat', 3, '12', 60, videoUrl: 'https://youtu.be/abc123');
      expect(e.videoUri.toString(), 'https://youtu.be/abc123');
      final back = ProgramExercise.fromJson(e.toJson());
      expect(back.videoUrl, 'https://youtu.be/abc123');
      expect(ProgramExercise.fromJson(ProgramExercise('squat', 3, '12', 60).toJson()).videoUrl, '');
      final fasted = adaptWorkoutForDay(Workout('A', [e]), DayContext(mode: DayMode.jeune, fasting: true));
      expect(fasted.exercises.single.videoUrl, 'https://youtu.be/abc123');
    });
    test('liens acceptés ou refusés', () {
      expect(parseVideoUrl('youtube.com/watch?v=x').toString(), 'https://youtube.com/watch?v=x');
      expect(parseVideoUrl(''), isNull);
      expect(parseVideoUrl('pas un lien'), isNull);
      expect(parseVideoUrl('javascript:alert(1)'), isNull);
      // Lien invalide enregistré : retombe sur la recherche.
      expect(ProgramExercise('squat', 3, '12', 60, videoUrl: 'nimporte').videoUri.path, '/results');
    });
  });
  test('identifiant de vidéo YouTube', () {
    for (final l in [
      'https://youtu.be/dQw4w9WgXcQ?si=abc',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=30s',
      'm.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://youtube.com/shorts/dQw4w9WgXcQ',
      'https://www.youtube.com/embed/dQw4w9WgXcQ',
    ]) {
      expect(youtubeVideoId(l), 'dQw4w9WgXcQ', reason: l);
    }
    expect(youtubeVideoId('https://www.youtube.com/results?search_query=squat'), isNull);
    expect(youtubeVideoId('https://vimeo.com/123456'), isNull);
    expect(youtubeVideoId('https://youtu.be/trop-court'), isNull);
  });
  test('chaque exercice a une vidéo de démonstration par défaut (vidéo ou Short anatomique)', () {
    for (final e in exercises) {
      if (exercisesAwaitingVideo.contains(e.id)) {
        // En attente : recherche YouTube de l'exercice, jusqu'à ce qu'une vidéo soit trouvée.
        expect(exerciseShorts[e.id] ?? exerciseVideos[e.id], isNull, reason: '${e.id} a une vidéo : le retirer de exercisesAwaitingVideo');
        expect(ProgramExercise(e.id, 3, '10', 60).videoUri.host, 'www.youtube.com');
        continue;
      }
      expect(exerciseShorts[e.id] ?? exerciseVideos[e.id], matches(RegExp(r'^[A-Za-z0-9_-]{11}$')), reason: e.id);
    }
    expect(exercises.map((e) => e.id).toSet(), containsAll(exerciseVideos.keys));
    expect(ProgramExercise('pompes', 3, '10', 60).youtubeId, exerciseShorts['pompes'] ?? exerciseVideos['pompes']);
    expect(ProgramExercise('pompes', 3, '10', 60, videoUrl: 'https://youtu.be/dQw4w9WgXcQ').youtubeId, 'dQw4w9WgXcQ');
  });
  test('Shorts anatomiques : prioritaires, lus en vertical, la vidéo du coach reste prioritaire', () {
    final ids = exercises.map((e) => e.id).toSet();
    for (final entry in exerciseShorts.entries) {
      expect(ids, contains(entry.key));
      expect(entry.value, matches(RegExp(r'^[A-Za-z0-9_-]{11}$')), reason: entry.key);
      final p = ProgramExercise(entry.key, 3, '10', 60);
      expect(p.youtubeId, entry.value);
      expect(p.isShortVideo, isTrue);
    }
    for (final e in exercises.where((e) => !exerciseShorts.containsKey(e.id))) {
      expect(ProgramExercise(e.id, 3, '10', 60).isShortVideo, isFalse, reason: e.id);
    }
    final coachShort = ProgramExercise('pompes', 3, '10', 60, videoUrl: 'https://youtube.com/shorts/dQw4w9WgXcQ');
    expect(coachShort.youtubeId, 'dQw4w9WgXcQ');
    expect(coachShort.isShortVideo, isTrue);
    final coachLong = ProgramExercise('pompes', 3, '10', 60, videoUrl: 'https://youtu.be/dQw4w9WgXcQ');
    expect(coachLong.isShortVideo, isFalse);
    expect(isYoutubeShortUrl('youtube.com/shorts/dQw4w9WgXcQ'), isTrue);
    expect(isYoutubeShortUrl('https://www.youtube.com/watch?v=dQw4w9WgXcQ'), isFalse);
  });

  group('risque de décrochage', () {
    final now = DateTime(2026, 11, 30, 10);
    String ago(int d) => isoDate(now.subtract(Duration(days: d)));
    Map<String, dynamic> client({Goal goal = Goal.perteGras, String? lastLog, String? lastCheckin, Object? profile = true, int age = 60}) => {
          'id': 'c1', 'name': 'Sara Alami', 'createdAt': ago(age),
          'profile': profile == true ? (Profile()..goal = goal..trainingDaysPerWeek = 3).toJson() : null,
          'lastLog': lastLog, 'lastCheckin': lastCheckin,
        };
    List<Map<String, dynamic>> weights(List<(int, double)> pts) => [for (final (d, kg) in pts) {'date': ago(d), 'weight': kg}];

    test('client assidu : risque faible', () {
      final r = assessRisk(client(lastLog: ago(0), lastCheckin: ago(3)),
          {'logDays7': 7, 'sessions14': 6, 'lastWeighIn': ago(1), 'weights': weights([(21, 80), (14, 79.4), (7, 78.9), (1, 78.3)])}, now: now);
      expect(r.factors, isEmpty);
      expect(r.level, RiskLevel.faible);
    });

    test('ne logue plus et saute ses séances : risque élevé', () {
      final r = assessRisk(client(lastLog: ago(9), lastCheckin: ago(10)), {'logDays7': 0, 'sessions14': 0, 'lastWeighIn': ago(9), 'weights': []}, now: now);
      expect(r.level, RiskLevel.eleve);
      expect(r.main!.reason, RiskReason.journal);
      expect(r.main!.label, 'Ne logue plus depuis 9 j');
      expect(r.has(RiskReason.seances), isTrue);
      expect(r.has(RiskReason.bilan), isTrue);
      expect(r.score, lessThanOrEqualTo(100));
    });

    test('séances sautées en partie', () {
      final r = assessRisk(client(lastLog: ago(0), lastCheckin: ago(2)), {'logDays7': 6, 'sessions14': 2, 'lastWeighIn': ago(2)}, now: now);
      expect(r.factors.single.reason, RiskReason.seances);
      expect(r.factors.single.label, 'Séances sautées (2 sur 6 prévues)');
      expect(r.level, RiskLevel.moyen);
    });

    test('poids qui stagne selon l\'objectif', () {
      final flat = [(20, 80.0), (13, 80.1), (6, 79.9), (1, 80.0)];
      final stalled = assessRisk(client(lastLog: ago(0), lastCheckin: ago(2)), {'logDays7': 7, 'sessions14': 6, 'lastWeighIn': ago(1), 'weights': weights(flat)}, now: now);
      expect(stalled.factors.single.reason, RiskReason.stagnation);
      expect(stalled.factors.single.label, startsWith('Poids qui stagne'));
      // Le même poids stable n'est pas un problème en maintien.
      final ok = assessRisk(client(goal: Goal.maintien, lastLog: ago(0), lastCheckin: ago(2)), {'logDays7': 7, 'sessions14': 6, 'lastWeighIn': ago(1), 'weights': weights(flat)}, now: now);
      expect(ok.factors, isEmpty);
      final dates = [for (final (d, kg) in [(20, 70.0), (10, 70.2), (0, 70.6)]) (date: now.subtract(Duration(days: d)), kg: kg)];
      expect(weightStall(Goal.perteGras, dates), startsWith('Poids en hausse (+0.6 kg'));
      expect(weightStall(Goal.priseMuscle, dates), isNull);
    });

    test('nouveau client et formulaire d\'accueil', () {
      expect(assessRisk(client(profile: null, age: 1), {}, now: now).factors, isEmpty);
      final r = assessRisk(client(profile: null, age: 5), {}, now: now);
      expect(r.main!.reason, RiskReason.accueil);
      expect(riskQuickReplies('Sara', r).first, contains('formulaire d\'accueil'));
    });
  });
}
