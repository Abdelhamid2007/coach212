// Passkeys (empreinte / visage) : disponibles dans le navigateur, pas dans l'app Android
// (qui utilise le déverrouillage biométrique du téléphone, voir biometric.dart).
export 'passkey_stub.dart' if (dart.library.js_interop) 'passkey_web.dart';
