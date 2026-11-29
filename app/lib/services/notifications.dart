// Rappels (eau, séance, pesée, coucher) programmés sur le téléphone Android.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/daily.dart';

class Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Les rappels programmés ne fonctionnent que dans l'app Android.
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    _ready = true;
  }

  /// Remplace les rappels d'aujourd'hui (et de demain matin) par ceux de la liste.
  Future<int> scheduleDay(List<Reminder> reminders, {Set<String> disabledKinds = const {}}) async {
    if (!supported) return 0;
    await init();
    await _plugin.cancelAll();
    final now = DateTime.now();
    var id = 0;
    for (final r in reminders) {
      if (disabledKinds.contains(r.kind)) continue;
      final minutes = parseMinutes(r.time);
      var when = DateTime(now.year, now.month, now.day).add(Duration(minutes: minutes));
      if (when.isBefore(now)) {
        if (minutes < 6 * 60) {
          when = when.add(const Duration(days: 1)); // rappels après minuit (shour, coucher tardif)
        } else {
          continue;
        }
      }
      await _plugin.zonedSchedule(
        id: id++,
        scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
        title: r.title,
        body: r.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails('coach212_${r.kind}', _channelName(r.kind), importance: Importance.high, priority: Priority.high),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    return id;
  }

  String _channelName(String kind) => switch (kind) {
        'eau' => 'Rappels eau',
        'seance' => 'Rappels entraînement',
        'pesee' => 'Rappel pesée',
        'coucher' => 'Rappel coucher',
        _ => 'Rappels',
      };
}
