// Pont avec le widget d'écran d'accueil Android (CoachWidgetProvider.kt).
//
// - L'app envoie la journée du client (séance, eau, repas) à chaque changement.
// - Le bouton « +1 verre » du widget note l'eau sur le téléphone, même app fermée ;
//   l'app récupère ces verres à l'ouverture (ou tout de suite si elle est ouverte) et les enregistre.
// - Toucher une ligne du widget ouvre l'app sur l'onglet correspondant.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/home_widget.dart';
import '../l10n/l10n.dart';

class HomeWidgetBridge {
  HomeWidgetBridge._() {
    if (supported) _channel.setMethodCallHandler(_onCall);
  }
  static final instance = HomeWidgetBridge._();

  static const _channel = MethodChannel('ma.coach212/home_widget');

  /// Seulement dans l'app Android.
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Onglet à ouvrir, demandé en touchant le widget (0 = Jour, 1 = Repas, 2 = Séance).
  final openTab = ValueNotifier<int?>(null);

  /// Appelé quand le bouton « +1 verre » a été touché alors que l'app est ouverte.
  VoidCallback? onPendingWater;

  String? _lastSent;

  Future<dynamic> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'openTab':
        openTab.value = call.arguments as int?;
      case 'pendingWater':
        onPendingWater?.call();
    }
    return null;
  }

  /// Onglet demandé par le widget au lancement de l'app (null s'il n'y en a pas).
  Future<int?> takeLaunchTab() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<int>('takeLaunchTab');
    } catch (_) {
      return null;
    }
  }

  /// Met à jour le widget (rien n'est envoyé si rien n'a changé).
  Future<void> update(WidgetSnapshot s) => _send(s.toMap());

  /// Personne de connecté (ou un coach) : le widget invite à se connecter et son bouton ne note rien.
  Future<void> signOut() => _send({'signedIn': false, ...widgetLabels()});

  Future<void> _send(Map<String, Object> data) async {
    if (!supported) return;
    final key = data.toString();
    if (key == _lastSent) return;
    try {
      await _channel.invokeMethod('update', data);
      _lastSent = key;
    } catch (e) {
      debugPrint(tr('Widget non mis à jour : $e'));
    }
  }

  /// Verres notés depuis le widget et pas encore enregistrés : jour (AAAA-MM-JJ) → ml.
  Future<Map<String, int>> peekPendingWater() async {
    if (!supported) return {};
    try {
      return await _channel.invokeMapMethod<String, int>('peekPendingWater') ?? {};
    } catch (_) {
      return {};
    }
  }

  /// Retire du téléphone les verres enregistrés (ceux touchés entre-temps restent).
  Future<void> ackPendingWater(Map<String, int> saved) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('ackPendingWater', saved);
    } catch (_) {}
  }
}
