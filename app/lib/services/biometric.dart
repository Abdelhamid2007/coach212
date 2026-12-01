// Déverrouillage de l'app Android par empreinte ou reconnaissance faciale du téléphone.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
    if (!platformSupported) return tr('Empreinte ou visage');
    try {
      final types = await _auth.getAvailableBiometrics();
      final face = types.contains(BiometricType.face);
      final finger = types.contains(BiometricType.fingerprint);
      if (face && !finger) return tr('Reconnaissance faciale');
      if (finger && !face) return tr('Empreinte digitale');
    } catch (_) {}
    return tr('Empreinte ou visage');
  }

  Future<bool> authenticate(String reason) async {
    if (!platformSupported) return false;
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }

  // ----- Jeton gardé pour la connexion par empreinte (coffre chiffré Android Keystore) -----
  static const _kToken = 'coach212_bio_token';
  final _vault = const FlutterSecureStorage();

  Future<void> saveToken(String token) async {
    if (!platformSupported) return;
    try {
      await _vault.write(key: _kToken, value: token);
    } catch (_) {}
  }

  Future<String?> readToken() async {
    if (!platformSupported) return null;
    try {
      return await _vault.read(key: _kToken);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteToken() async {
    if (!platformSupported) return;
    try {
      await _vault.delete(key: _kToken);
    } catch (_) {}
  }
}
