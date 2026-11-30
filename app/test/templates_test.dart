import 'package:coach212/core/dishes.dart';
import 'package:coach212/core/models.dart';
import 'package:coach212/core/nutrition.dart';
import 'package:coach212/core/planner.dart';
import 'package:coach212/core/templates.dart';
import 'package:coach212/core/training.dart';
import 'package:flutter_test/flutter_test.dart';

Profile homme() => Profile(sex: Sex.homme, age: 30, heightCm: 180, weightKg: 85, activity: ActivityLevel.modere, goal: Goal.maintien);

void main() {
  test('modèles de départ : exercices et plats existants', () {
    for (final t in starterProgramTemplates) {
      for (final w in t.program.workouts) {
        expect(w.exercises, isNotEmpty, reason: t.name);
        for (final e in w.exercises) {
          expect(exerciseById.containsKey(e.exerciseId), isTrue, reason: '${t.name} ${e.exerciseId}');
        }
      }
    }
    final ids = {for (final d in starterDishes) d.id};
    for (final t in starterNutritionTemplates) {
      for (final l in t.pinned.values) {
        for (final id in l) {
          expect(ids.contains(id), isTrue, reason: '${t.name} $id');
        }
      }
    }
  });

  test('plan repas ajusté aux calories et macros du client', () {
    final t = starterNutritionTemplates.firstWhere((t) => t.id == 'starter_perte_gras');
    final p = homme();
    final a = applyNutritionTemplate(t, p);
    expect(a.overrides.kcal, closeTo(tdee(p) * 0.8, 1));
    expect(a.overrides.proteinG, 170); // 2 g/kg
    expect(a.overrides.mealStructure, MealStructure.troisPlusSnack);
    final sum = a.targets.proteinG * 4 + a.targets.fatG * 9 + a.targets.carbsG * 4;
    expect(sum, closeTo(a.targets.kcal, 15));
    // Un client plus léger reçoit moins de calories avec le même modèle.
    final f = Profile(sex: Sex.femme, age: 28, heightCm: 162, weightKg: 58, activity: ActivityLevel.leger);
    expect(applyNutritionTemplate(t, f).overrides.kcal!, lessThan(a.overrides.kcal!));
    // Les grammages des plats suivent les calories du client.
    final plan = buildDayPlan(profile: p, targets: a.targets, day: DayContext(mode: DayMode.bureau), dishes: starterDishes,
        forcedStructure: a.overrides.mealStructure, pinned: a.pinned);
    expect(plan.total.kcal, closeTo(a.targets.kcal, a.targets.kcal * 0.12));
  });

  test('plan repas : objectif du client gardé, réglages eau/pas conservés, alertes santé', () {
    final t = starterNutritionTemplates.firstWhere((t) => t.id == 'starter_ramadan');
    expect(t.followsGoal, isTrue);
    final p = homme()..allergies = [Allergen.lactose];
    final a = applyNutritionTemplate(t, p, current: TargetOverrides(kcal: 1800, steps: 9000));
    expect(a.overrides.kcal, isNull);
    expect(a.overrides.steps, 9000);
    expect(a.warnings.any((w) => w.contains('Lben') || w.contains('lben')), isTrue);
  });

  test('enregistrer un plan client comme modèle puis le réappliquer', () {
    final p = homme();
    final auto = computeTargets(p);
    final t = NutritionTemplate.fromClient(id: 'x', name: 'Mon plan', profile: p,
        overrides: TargetOverrides(kcal: auto.tdee - 500, proteinG: 180), pinned: {Slot.diner: ['adas']}, notes: 'Note');
    final back = NutritionTemplate.fromJson({...t.toJson(), 'id': 'x'});
    expect(back.kcalAdjust, closeTo(-500 / tdee(p), 0.01));
    expect(back.pinned[Slot.diner], ['adas']);
    final a = applyNutritionTemplate(back, p);
    expect(a.overrides.kcal, closeTo(auto.tdee - 500, 25));
    expect(a.overrides.proteinG, closeTo(180, 5));
  });

  test('programme adapté au matériel du client', () {
    final t = starterProgramTemplates.firstWhere((t) => t.id == 'starter_salle_ppl');
    final maison = homme()..place = TrainingPlace.maison..equipment = [Equipment.aucun]..trainingDaysPerWeek = 2;
    final a = applyProgramTemplate(t, maison);
    expect(a.changes, isNotEmpty);
    for (final w in a.program.workouts) {
      for (final e in w.exercises) {
        expect(e.exercise.availableWith(clientEquipment(maison)), isTrue, reason: e.exerciseId);
      }
      expect(w.exercises.map((e) => e.exerciseId).toSet().length, w.exercises.length);
    }
    expect(a.warnings.first, contains('3 séances'));
    // Le modèle d'origine n'est pas modifié.
    expect(t.program.workouts.first.exercises.first.exerciseId, 'dc_barre');
    // En salle, rien n'est remplacé.
    expect(applyProgramTemplate(t, homme()..place = TrainingPlace.salle).changes, isEmpty);
    final json = ProgramTemplate.fromJson({...t.toJson(), 'id': 'y'});
    expect(json.program.workouts.length, 3);
  });
}
