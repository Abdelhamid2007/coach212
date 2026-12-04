// Mise à jour de l'app Android hors Play Store (mécanisme temporaire).
//
// L'APK est publié dans une release GitHub par le workflow « Déploiement » ; l'API dit quelle
// est la dernière version (GET /app/android/latest) et l'app propose « Mettre à jour ».
//
// Pour le couper (passage au Play Store / App Store) : construire avec
// --dart-define=SELF_UPDATE=false, ou mettre APP_SELF_UPDATE = "off" côté API.
// Pour le retirer : voir README, « Mises à jour de l'app Android ».

/// Drapeau général : false = l'app ne cherche jamais de mise à jour.
const selfUpdateFlag = bool.fromEnvironment('SELF_UPDATE', defaultValue: true);

/// Numéro de build de l'APK installé (versionCode, = numéro du workflow). 0 = build local.
const appBuild = int.fromEnvironment('APP_BUILD');

/// Version affichée (ex. 0.1.97).
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: appBuild > 0 ? '0.1.$appBuild' : 'dev');

/// Délai avant de reproposer une version refusée avec « Plus tard ».
const updateSnooze = Duration(hours: 24);

/// Intervalle minimal entre deux vérifications automatiques (ouverture de l'app, retour dans l'app).
const updateCheckEvery = Duration(hours: 3);

class AppRelease {
  const AppRelease({required this.version, required this.build, required this.url, this.notes = '', this.size = 0});
  final String version;
  final int build;
  final String url;
  final String notes;
  /// Taille de l'APK en octets (0 si inconnue).
  final int size;

  static AppRelease? fromJson(Object? j) {
    if (j is! Map || j['enabled'] != true) return null;
    final build = (j['build'] as num?)?.toInt();
    final url = j['url'];
    if (build == null || url is! String || url.isEmpty) return null;
    return AppRelease(
      version: j['version'] as String? ?? '$build',
      build: build,
      url: url,
      notes: j['notes'] as String? ?? '',
      size: (j['size'] as num?)?.toInt() ?? 0,
    );
  }

  /// « 92 Mo ».
  String get sizeLabel => size <= 0 ? '' : '${(size / (1024 * 1024)).round()} Mo';
}

/// La release est plus récente que l'app installée (un build local, 0, n'est jamais mis à jour).
bool isNewerBuild(AppRelease r, int installed) => installed > 0 && r.build > installed;

/// Proposer la mise à jour automatiquement : plus récente et pas refusée récemment pour ce build.
bool shouldOfferUpdate(AppRelease r, {required int installed, int? snoozedBuild, DateTime? snoozedAt, required DateTime now}) {
  if (!isNewerBuild(r, installed)) return false;
  if (snoozedBuild == r.build && snoozedAt != null && now.difference(snoozedAt) < updateSnooze) return false;
  return true;
}
