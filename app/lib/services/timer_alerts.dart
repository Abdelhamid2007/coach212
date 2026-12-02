// Signaux des minuteurs (séance, repos, fractionné ; réutilisables pour la respiration) :
// son (coupable dans Mon compte), vibration (toujours) et notification quand l'écran est verrouillé.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'notifications.dart';
import 'sounds.dart';

class TimerAlerts {
  TimerAlerts._();

  /// Faux dans les tests (pas d'appel aux services du téléphone).
  static bool get _device {
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  /// Bip des 3 dernières secondes.
  static void tick() {
    Sounds.play(Sfx.tick);
    if (_device) HapticFeedback.selectionClick();
  }

  /// Départ d'un effort.
  static void go() {
    Sounds.play(Sfx.go);
    if (_device) HapticFeedback.heavyImpact();
  }

  /// Fin du minuteur : son et deux vibrations.
  static void done() {
    Sounds.play(Sfx.bell);
    if (!_device) return;
    HapticFeedback.vibrate();
    Future.delayed(const Duration(milliseconds: 350), HapticFeedback.vibrate);
  }

  /// Notification à l'heure de fin (vue si l'app n'est pas à l'écran).
  static void scheduleEnd(DateTime at, String title, String body) {
    if (!_device) return;
    Notifications.instance?.scheduleTimerEnd(at, title, body).catchError((_) {});
  }

  static void cancelEnd() {
    if (!_device) return;
    Notifications.instance?.cancelTimerEnd().catchError((_) {});
  }

  /// Garde l'écran allumé (séance en cours) ou le laisse s'éteindre.
  static void keepScreenOn(bool on) {
    if (!_device) return;
    WakelockPlus.toggle(enable: on).catchError((Object e) => debugPrint('wakelock: $e'));
  }
}
