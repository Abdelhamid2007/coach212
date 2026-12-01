import 'dart:convert';
import 'dart:js_interop';

@JS('coach212Push')
external _PushJs? get _js;

extension type _PushJs._(JSObject _) implements JSObject {
  external JSBoolean supported();
  external JSBoolean standalone();
  external JSBoolean ios();
  external JSString permission();
  external JSPromise<JSString> subscribe(JSString vapidKey);
  external JSPromise<JSString> current();
  external JSPromise<JSString> unsubscribe();
}

class WebPush {
  bool _safe(bool Function() f) {
    try {
      return f();
    } catch (_) {
      return false;
    }
  }

  bool get supported => _safe(() => _js?.supported().toDart ?? false);
  bool get isIos => _safe(() => _js?.ios().toDart ?? false);
  bool get standalone => _safe(() => _js?.standalone().toDart ?? false);
  String get permission {
    try {
      return _js?.permission().toDart ?? 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  Map<String, dynamic>? _decode(String s) => s.isEmpty ? null : jsonDecode(s) as Map<String, dynamic>;

  /// Demande l'autorisation (à appeler pendant un toucher) puis abonne le navigateur.
  Future<Map<String, dynamic>?> subscribe(String vapidKey) async => _decode((await _js!.subscribe(vapidKey.toJS).toDart).toDart);
  Future<Map<String, dynamic>?> current() async {
    if (!supported) return null;
    return _decode((await _js!.current().toDart).toDart);
  }

  Future<String?> unsubscribe() async {
    if (!supported) return null;
    final e = (await _js!.unsubscribe().toDart).toDart;
    return e.isEmpty ? null : e;
  }
}
