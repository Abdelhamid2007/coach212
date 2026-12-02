// Minuteurs réutilisables (séance, repos, fractionné, et plus tard respiration ou méditation).
// Ils se calculent à partir de l'heure : ils restent justes si l'app passe en arrière-plan
// ou si l'écran se verrouille, contrairement à un compteur qui décrémente chaque seconde.

import 'package:clock/clock.dart';

/// Compte à rebours avec pause et ajout de temps.
class Countdown {
  Countdown(this.total, {DateTime? now}) : _endsAt = (now ?? clock.now()).add(total);

  /// Durée totale (augmente avec [add]).
  Duration total;
  DateTime _endsAt;
  Duration? _pausedLeft;

  bool get paused => _pausedLeft != null;

  /// Heure de fin, null pendant une pause.
  DateTime? get endsAt => paused ? null : _endsAt;

  Duration left([DateTime? now]) {
    if (_pausedLeft != null) return _pausedLeft!;
    final d = _endsAt.difference(now ?? clock.now());
    return d.isNegative ? Duration.zero : d;
  }

  /// Secondes restantes, arrondies au-dessus (affiche 1 jusqu'à la fin, puis 0).
  int secondsLeft([DateTime? now]) => (left(now).inMilliseconds / 1000).ceil();

  bool done([DateTime? now]) => left(now) == Duration.zero;

  /// Part écoulée, de 0 à 1.
  double progress([DateTime? now]) {
    if (total.inMilliseconds <= 0) return 1;
    return (1 - left(now).inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  void pause([DateTime? now]) => _pausedLeft ??= left(now);

  void resume([DateTime? now]) {
    if (_pausedLeft == null) return;
    _endsAt = (now ?? clock.now()).add(_pausedLeft!);
    _pausedLeft = null;
  }

  /// Ajoute (ou retire, si négatif) du temps.
  void add(Duration d, [DateTime? now]) {
    final l = left(now) + d;
    final kept = l.isNegative ? Duration.zero : l;
    total += kept - left(now);
    if (_pausedLeft != null) {
      _pausedLeft = kept;
    } else {
      _endsAt = (now ?? clock.now()).add(kept);
    }
  }
}

/// Chronomètre avec pauses (durée d'une séance).
class PausableClock {
  PausableClock({DateTime? started, this.pausedTotal = Duration.zero, this.pausedAt}) : started = started ?? clock.now();

  DateTime started;
  Duration pausedTotal;
  DateTime? pausedAt;

  bool get paused => pausedAt != null;

  Duration elapsed([DateTime? now]) {
    final end = pausedAt ?? now ?? clock.now();
    final d = end.difference(started) - pausedTotal;
    return d.isNegative ? Duration.zero : d;
  }

  void pause([DateTime? now]) => pausedAt ??= now ?? clock.now();

  void resume([DateTime? now]) {
    if (pausedAt == null) return;
    pausedTotal += (now ?? clock.now()).difference(pausedAt!);
    pausedAt = null;
  }

  Map<String, dynamic> toJson() => {
        'started': started.toIso8601String(),
        'pausedSec': pausedTotal.inSeconds,
        if (pausedAt != null) 'pausedAt': pausedAt!.toIso8601String(),
      };

  static PausableClock? fromJson(Map d) {
    final started = DateTime.tryParse(d['started'] as String? ?? '');
    if (started == null) return null;
    return PausableClock(
      started: started,
      pausedTotal: Duration(seconds: (d['pausedSec'] as num?)?.toInt() ?? 0),
      pausedAt: DateTime.tryParse(d['pausedAt'] as String? ?? ''),
    );
  }
}

/// « 0:45 », « 12:05 » ou « 1:02:03 ».
String formatClock(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}
