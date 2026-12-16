import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Petits sons d'interface, choisis selon l'action (fichiers dans assets/sounds,
/// générés par tool/sounds/gen.py). Coupables dans Mon compte.
enum Sfx { tap, tab, toggle, check, water, success, celebrate, send, receive, error, tick, go, bell, breathIn, breathHold, breathOut, bowl, victory }

class Sounds {
  Sounds._();

  static const _kOn = 'coach212_sounds';

  /// Sons activés (réglage de l'appareil, activé par défaut).
  static bool enabled = true;

  /// Sons réellement joués (désactivés dans les tests).
  static bool get _canPlay {
    if (!enabled) return false;
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  static bool _canPlayGuide(bool guide) {
    if (!guide) return _canPlay;
    try {
      return !WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  /// Dernier son demandé (utile aux tests).
  static Sfx? last;

  static final _players = <Sfx, AudioPlayer>{};

  static Future<void> load() async {
    enabled = (await SharedPreferences.getInstance()).getBool(_kOn) ?? true;
  }

  static Future<void> setEnabled(bool on) async {
    enabled = on;
    if (on) play(Sfx.toggle);
    await (await SharedPreferences.getInstance()).setBool(_kOn, on);
  }

  /// [guide] : son de guidage (respiration, méditation), joué même si les sons
  /// d'interface sont coupés (l'écran a son propre réglage).
  static void play(Sfx s, {bool guide = false}) {
    last = s;
    if (!_canPlayGuide(guide)) return;
    () async {
      try {
        final p = _players[s] ??= AudioPlayer()
          // Se mélange à la musique (lecteur de la séance ou autre app) sans la mettre en pause.
          ..setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build())
          ..setPlayerMode(PlayerMode.lowLatency)
          ..setReleaseMode(ReleaseMode.stop);
        await p.stop();
        await p.play(AssetSource('sounds/${s.name}.wav'), volume: guide ? 0.85 : 0.6);
      } catch (_) {
        // Un son raté ne doit jamais gêner l'utilisateur.
      }
    }();
  }
}
