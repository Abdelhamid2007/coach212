import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/app_update.dart';

const _channel = MethodChannel('coach212/app_update');

/// Télécharge l'APK dans le cache de l'app (dossier « updates », partagé avec l'installeur
/// par UpdateFileProvider) et renvoie son chemin. [onProgress] reçoit 0 → 1 (ou -1 si la taille est inconnue).
Future<String> downloadApk(http.Client client, AppRelease release, void Function(double progress) onProgress) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  if (dir.existsSync()) dir.deleteSync(recursive: true); // anciens APK : place libérée
  dir.createSync(recursive: true);
  final file = File('${dir.path}/Coach212-${release.build}.apk');
  final res = await client.send(http.Request('GET', Uri.parse(release.url)));
  if (res.statusCode != 200) throw HttpException('Téléchargement impossible (${res.statusCode})');
  final total = res.contentLength ?? release.size;
  final sink = file.openWrite();
  var received = 0;
  try {
    await for (final chunk in res.stream) {
      sink.add(chunk);
      received += chunk.length;
      onProgress(total > 0 ? (received / total).clamp(0, 1).toDouble() : -1);
    }
  } finally {
    await sink.close();
  }
  if (total > 0 && received < total) throw const HttpException('Téléchargement interrompu');
  return file.path;
}

/// Ouvre l'installeur Android. "started", ou "permission" si l'utilisateur doit d'abord autoriser
/// Coach212 à installer des applis (l'écran des réglages est alors ouvert).
Future<String> installApk(String path) async => await _channel.invokeMethod<String>('install', {'path': path}) ?? 'started';
