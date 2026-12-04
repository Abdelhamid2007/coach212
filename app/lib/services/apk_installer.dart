// Téléchargement et installation de l'APK (Android seulement ; le web n'a rien à installer).
export 'apk_installer_stub.dart' if (dart.library.io) 'apk_installer_io.dart';
