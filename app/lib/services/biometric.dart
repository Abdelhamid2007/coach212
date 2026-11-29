// Déverrouillage de l'app Android par empreinte ou reconnaissance faciale du téléphone.
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

class Biometric {
  final _auth = LocalAuthentication();

  /// Disponible seulement dans l'app Android (le site web utilise les passkeys).
  bool get platformSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> available() async {
    if (!platformSupported) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Libellé adapté : empreinte, visage ou les deux.
  Future<String> label() async {
    if (!platformSupported) return 'Empreinte ou visage';
    try {
      final types = await _auth.getAvailableBiometrics();
      final face = types.contains(BiometricType.face);
      final finger = types.contains(BiometricType.fingerprint);
      if (face && !finger) return 'Reconnaissance faciale';
      if (finger && !face) return 'Empreinte digitale';
    } catch (_) {}
    return 'Empreinte ou visage';
  }

  Future<bool> authenticate(String reason) async {
    if (!platformSupported) return false;
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }
}
