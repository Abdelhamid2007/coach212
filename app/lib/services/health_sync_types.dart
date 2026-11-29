class HealthDay {
  HealthDay({this.steps, this.activeKcal, this.totalKcal, this.sleepHours, this.weightKg, this.workoutMinutes});
  final int? steps;
  final double? activeKcal;
  final double? totalKcal;
  final double? sleepHours;
  final double? weightKg;
  final int? workoutMinutes;

  Map<String, dynamic> toJson() => {
        if (steps != null) 'steps': steps,
        if (activeKcal != null) 'activeKcal': activeKcal!.round(),
        if (totalKcal != null) 'totalKcal': totalKcal!.round(),
        if (sleepHours != null) 'sleepHours': double.parse(sleepHours!.toStringAsFixed(1)),
        if (weightKg != null) 'syncedWeightKg': weightKg,
        if (workoutMinutes != null) 'workoutMinutes': workoutMinutes,
      };
}
