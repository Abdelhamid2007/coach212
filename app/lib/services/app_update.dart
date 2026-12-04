// Vérification des mises à jour de l'app Android (mécanisme temporaire, voir core/app_update.dart).
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_update.dart';
import 'api.dart';
import 'apk_installer.dart' as apk;

class AppUpdates extends ChangeNotifier {
  AppUpdates._();
  static final instance = AppUpdates._();

  // Réglages pour les tests (un test n'est ni un APK ni Android).
  @visibleForTesting
  static bool? debugSupported;
  @visibleForTesting
  static int? debugInstalledBuild;
  @visibleForTesting
  static Future<String> Function(AppRelease r, void Function(double) onProgress)? debugDownload;
  @visibleForTesting
  static Future<String> Function(String path)? debugInstall;

  @visibleForTesting
  void debugReset() {
    available = null;
    _lastCheck = null;
  }

  static const _snoozeBuildKey = 'coach212_update_snooze_build';
  static const _snoozeAtKey = 'coach212_update_snooze_at';

  bool get supported => debugSupported ?? (selfUpdateFlag && appBuild > 0 && !kIsWeb && defaultTargetPlatform == TargetPlatform.android);
  int get installedBuild => debugInstalledBuild ?? appBuild;

  /// Dernière version connue, si elle est plus récente que l'app installée.
  AppRelease? available;
  DateTime? _lastCheck;

  /// Interroge l'API. Renvoie la version plus récente, ou null (à jour, coupé, pas de réseau).
  Future<AppRelease?> check(Api api, {bool force = false}) async {
    if (!supported) return null;
    final now = DateTime.now();
    if (!force && _lastCheck != null && now.difference(_lastCheck!) < updateCheckEvery) return available;
    _lastCheck = now;
    try {
      final r = AppRelease.fromJson(await api.get('/app/android/latest'));
      available = r != null && isNewerBuild(r, installedBuild) ? r : null;
    } catch (_) {
      // Pas de réseau : on réessaiera plus tard.
      _lastCheck = null;
      if (force) rethrow;
    }
    notifyListeners();
    return available;
  }

  /// À proposer d'office (pas refusée avec « Plus tard » dans les dernières 24 h).
  Future<bool> shouldOffer(AppRelease r) async {
    final p = await SharedPreferences.getInstance();
    final at = p.getString(_snoozeAtKey);
    return shouldOfferUpdate(r,
        installed: installedBuild, snoozedBuild: p.getInt(_snoozeBuildKey), snoozedAt: at == null ? null : DateTime.tryParse(at), now: DateTime.now());
  }

  Future<void> snooze(AppRelease r) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_snoozeBuildKey, r.build);
    await p.setString(_snoozeAtKey, DateTime.now().toIso8601String());
  }

  Future<String> download(AppRelease r, void Function(double) onProgress) async {
    if (debugDownload != null) return debugDownload!(r, onProgress);
    final client = http.Client();
    try {
      return await apk.downloadApk(client, r, onProgress);
    } finally {
      client.close();
    }
  }

  Future<String> install(String path) => (debugInstall ?? apk.installApk)(path);
}
