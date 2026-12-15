import 'health_sync_types.dart';
export 'health_sync_types.dart';

/// Version web : le navigateur ne peut pas lire les données santé du téléphone.
class HealthSync {
  bool get supported => false;
  Future<bool> connect() async => false;
  Future<int?> stepsBetween(DateTime start, DateTime end) async => null;
  Future<int?> readSteps(DateTime day) async => null;
  Future<double?> readDistanceKm(DateTime day) async => null;
  Future<({double? active, double? total})> readKcal(DateTime day) async => (active: null, total: null);
  Future<HealthDay?> readDay(DateTime day) async => null;
}
