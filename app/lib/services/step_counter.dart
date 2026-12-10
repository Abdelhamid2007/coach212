// Pas comptés en direct par le podomètre du téléphone (capteur Android TYPE_STEP_COUNTER),
// pendant une activité suivie. Rien sur le web : l'écran estime alors les pas.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Source des pas pendant une activité. Remplaçable dans les tests ([LiveStepCounter.create]).
abstract class LiveStepCounter {
  /// Fabrique utilisée par l'écran d'activité.
  static LiveStepCounter Function() create = PhoneStepCounter.new;

  /// Demande l'autorisation et démarre le comptage. false : pas de podomètre ou refusé.
  Future<bool> start();

  /// Pas depuis [start].
  Stream<int> get steps;

  void stop();
}

class PhoneStepCounter implements LiveStepCounter {
  static const _method = MethodChannel('coach212/steps');
  static const _events = EventChannel('coach212/steps/events');

  final _out = StreamController<int>.broadcast();
  StreamSubscription<dynamic>? _sub;
  int? _first;

  @override
  Stream<int> get steps => _out.stream;

  @override
  Future<bool> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _method.invokeMethod<bool>('request') ?? false;
      if (!ok) return false;
      _sub = _events.receiveBroadcastStream().listen((v) {
        final total = (v as num).toInt();
        _first ??= total;
        // Le compteur repart de 0 au redémarrage du téléphone.
        if (total < _first!) _first = total;
        _out.add(total - _first!);
      }, onError: (_) {});
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}
