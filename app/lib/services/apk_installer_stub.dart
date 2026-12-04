import 'package:http/http.dart' as http;

import '../core/app_update.dart';

/// Version web : pas d'APK à installer.
Future<String> downloadApk(http.Client client, AppRelease release, void Function(double progress) onProgress) =>
    throw UnsupportedError('Mise à jour Android uniquement');

Future<String> installApk(String path) async => 'unsupported';
