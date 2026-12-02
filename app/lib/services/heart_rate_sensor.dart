// Capteur cardio Bluetooth (ceinture, montre ou brassard qui parle le profil standard « Heart Rate »).
// Android : scan, connexion, lecture des services (diagnostic) et BPM en direct.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

import '../core/heart_rate.dart';

/// Bluetooth utilisable ici (pas sur le site web : scan non pris en charge par les navigateurs).
bool get heartRateSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// État de la liaison avec le capteur.
enum HrLink { none, connecting, live, lost }

/// Capteur cardio branché sur la séance : BPM en direct et statistiques.
class HeartRateMonitor extends ChangeNotifier {
  HeartRateMonitor({HeartRateStats? stats}) : stats = stats ?? HeartRateStats();

  final HeartRateStats stats;
  HrLink link = HrLink.none;
  String? deviceId;
  String? deviceName;
  /// Dernière valeur reçue (null : pas encore de mesure).
  int? bpm;
  StreamSubscription<Uint8List>? _values;
  StreamSubscription<bool>? _connection;

  /// Valeur reçue (aussi utilisé par les tests).
  void onBpm(int value) {
    if (!plausibleBpm(value)) return;
    bpm = value;
    stats.add(value);
    link = HrLink.live;
    notifyListeners();
  }

  /// Branche un appareil déjà connecté qui expose le service 0x180D.
  Future<void> attach(String id, String? name) async {
    await _cancel();
    deviceId = id;
    deviceName = name;
    link = HrLink.connecting;
    notifyListeners();
    _values = UniversalBle.characteristicValueStream(id, kHeartRateMeasurement).listen((data) {
      final v = parseHeartRate(data);
      if (v != null) onBpm(v);
    });
    _connection = UniversalBle.connectionStream(id).listen((connected) {
      if (!connected && link != HrLink.none) {
        link = HrLink.lost;
        notifyListeners();
      }
    });
    await UniversalBle.subscribeNotifications(id, kHeartRateService, kHeartRateMeasurement);
  }

  /// Reconnexion après une coupure (capteur trop loin, montre en veille…).
  Future<void> reconnect() async {
    final id = deviceId;
    if (id == null) return;
    link = HrLink.connecting;
    notifyListeners();
    try {
      await UniversalBle.connect(id, timeout: const Duration(seconds: 15));
      await UniversalBle.discoverServices(id);
      await attach(id, deviceName);
    } catch (_) {
      link = HrLink.lost;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    final id = deviceId;
    await _cancel();
    link = HrLink.none;
    bpm = null;
    deviceId = null;
    deviceName = null;
    notifyListeners();
    if (id != null) {
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }
  }

  Future<void> _cancel() async {
    await _values?.cancel();
    await _connection?.cancel();
    _values = null;
    _connection = null;
  }

  @override
  void dispose() {
    final id = deviceId;
    _cancel();
    if (id != null) UniversalBle.disconnect(id).catchError((_) {});
    super.dispose();
  }
}
