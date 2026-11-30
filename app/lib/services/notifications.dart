// Rappels (eau, séance, pesée, coucher) programmés sur le téléphone Android.
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/daily.dart';

class Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;

  /// Petite icône blanche de la barre d'état (une image en couleur s'affiche en carré blanc).
  static const _icon = 'ic_stat_coach212';

  /// Les rappels programmés ne fonctionnent que dans l'app Android.
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)));
    _ready = true;
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13+), une fois par lancement.
  Future<bool> requestPermission({bool force = false}) async {
    if (!supported) return false;
    await init();
    if (_asked && !force) return await enabled();
    _asked = true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// Vrai si Android laisse l'app afficher des notifications.
  Future<bool> enabled() async {
    if (!supported) return false;
    await init();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  /// Remplace tous les rappels programmés par ceux de la liste (plusieurs jours d'avance).
  /// Heure exacte quand Android l'autorise, sinon approximative (quelques minutes de décalage).
  Future<int> scheduleAll(List<TimedReminder> reminders) async {
    if (!supported) return 0;
    await requestPermission();
    await _plugin.cancelAllPendingNotifications(); // garde les alertes déjà affichées
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    var id = 0;
    for (final t in reminders.take(400)) { // Android limite le nombre d'alarmes par app (500)
      final r = t.reminder;
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(t.at.toUtc(), tz.UTC),
        title: r.title,
        body: r.body,
        notificationDetails: _details(r.kind, Importance.high),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    return id;
  }

  /// Retire tous les rappels programmés (déconnexion).
  Future<void> cancelReminders() async {
    if (!supported) return;
    await init();
    await _plugin.cancelAllPendingNotifications();
  }

  int _nextId = 1000;

  /// Notification immédiate (alerte santé d'un client, nouveau message, test).
  Future<void> showNow(String title, String body, {String kind = 'alertes'}) async {
    if (!supported) return;
    await init();
    await _plugin.show(id: _nextId++, title: title, body: body, notificationDetails: _details(kind, Importance.max, big: body));
  }

  NotificationDetails _details(String kind, Importance importance, {String? big}) => NotificationDetails(
        android: AndroidNotificationDetails(
          'coach212_$kind',
          _channelName(kind),
          importance: importance,
          priority: Priority.high,
          icon: _icon,
          styleInformation: big == null ? null : BigTextStyleInformation(big),
        ),
      );

  String _channelName(String kind) => switch (kind) {
        'eau' => tr('Rappels eau'),
        'seance' => tr('Rappels entraînement'),
        'pesee' => tr('Rappel pesée'),
        'coucher' => tr('Rappel coucher'),
        'bilan' => tr('Bilan du vendredi'),
        'alertes' => tr('Alertes santé des clients'),
        'messages' => tr('Messages'),
        _ => tr('Rappels'),
      };
}
