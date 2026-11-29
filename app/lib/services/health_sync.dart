// Synchronisation avec Health Connect (Samsung Health, Google Fit…) : Android uniquement.
export 'health_sync_stub.dart' if (dart.library.io) 'health_sync_android.dart';
