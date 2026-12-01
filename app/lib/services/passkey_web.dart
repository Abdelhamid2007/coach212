import 'package:coach212/l10n/l10n.dart';
import 'dart:convert';
import 'dart:js_interop';

@JS('coach212Passkey')
external _PasskeyJs? get _js;

extension type _PasskeyJs._(JSObject _) implements JSObject {
  external JSBoolean supported();
  external JSPromise<JSString> create(JSString json);
  external JSPromise<JSString> get(JSString json);
}

class Passkeys {
  bool get supported {
    try {
      return _js?.supported().toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> options) => _run(() => _js!.create(jsonEncode(options).toJS));
  Future<Map<String, dynamic>> get(Map<String, dynamic> options) => _run(() => _js!.get(jsonEncode(options).toJS));

  Future<Map<String, dynamic>> _run(JSPromise<JSString> Function() call) async {
    try {
      final r = await call().toDart;
      return jsonDecode(r.toDart) as Map<String, dynamic>;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('NotAllowedError')) throw Exception(tr('Vérification annulée ou refusée.'));
      if (msg.contains('InvalidStateError')) throw Exception(tr('Cet appareil est déjà enregistré.'));
      throw Exception(tr('Empreinte / visage indisponible sur cet appareil.'));
    }
  }
}
