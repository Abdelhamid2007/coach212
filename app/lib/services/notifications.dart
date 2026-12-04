// Rappels (eau, séance, pesée, coucher) : programmés sur le téléphone Android, ou envoyés par le serveur
// en notification web push sur le site (ordinateur, Android, iPhone avec l'app sur l'écran d'accueil).
import 'package:coach212/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/daily.dart';
import 'api.dart';
import 'web_push.dart';

class Notifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _asked = false;

  /// Petite icône blanche de la barre d'état (une image en couleur s'affiche en carré blanc).
  static const _icon = 'ic_stat_coach212';

  /// API du serveur, pour les rappels web push (site).
  Api? api;
  final web = WebPush();
  String? _vapidKey;

  /// Rappels locales : app Android.
  bool get supportedLocal => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  /// Rappels web push : navigateur qui les gère (sur iPhone : app ajoutée à l'écran d'accueil).
  bool get supportedWeb => kIsWeb && api != null && web.supported;
  bool get supported => supportedLocal || supportedWeb;
  /// iPhone dans Safari, sans l'app sur l'écran d'accueil : les rappels demandent d'abord l'ajout.
  bool get iosNeedsHomeScreen => kIsWeb && web.isIos && !web.standalone;

  /// Clé du serveur chargée d'avance : sur iPhone, l'autorisation doit être demandée tout de suite au toucher.
  Future<void> _prefetchKey() async {
    if (!supportedWeb || _vapidKey != null) return;
    try {
      _vapidKey = await api!.pushKey();
    } catch (_) {}
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (supportedWeb) {
      await _prefetchKey();
      return;
    }
    if (!supportedLocal || _ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)));
    _ready = true;
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13+), une fois par lancement.
  Future<bool> requestPermission({bool force = false}) async {
    if (supportedWeb) {
      // Le navigateur ne demande qu'au toucher de l'utilisateur : jamais d'office.
      if (!force) return await enabled();
      final sub = await web.subscribe(_vapidKey ?? await api!.pushKey());
      if (sub == null) return false;
      await api!.pushSubscribe(sub);
      return true;
    }
    if (!supportedLocal) return false;
    await init();
    if (_asked && !force) return await enabled();
    _asked = true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// Vrai si Android laisse l'app afficher des notifications.
  Future<bool> enabled() async {
    if (supportedWeb) return web.permission == 'granted' && await web.current() != null;
    if (!supportedLocal) return false;
    await init();
    return await _android?.areNotificationsEnabled() ?? false;
  }

  /// Remplace tous les rappels programmés par ceux de la liste (plusieurs jours d'avance).
  /// Heure exacte quand Android l'autorise, sinon approximative (quelques minutes de décalage).
  Future<int> scheduleAll(List<TimedReminder> reminders) async {
    if (supportedWeb) {
      await init();
      if (!await enabled()) return 0;
      return api!.pushReminders([
        for (final t in reminders.take(200))
          {'at': t.at.toUtc().toIso8601String(), 'title': t.reminder.title, 'body': t.reminder.body, 'kind': t.reminder.kind},
      ]);
    }
    if (!supportedLocal) return 0;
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
  Future<void> cancelReminders({bool signOut = false}) async {
    if (supportedWeb) {
      if (!signOut) return;
      // Déconnexion : ce navigateur ne reçoit plus les rappels de ce compte.
      final endpoint = await web.unsubscribe();
      if (endpoint != null) await api!.pushUnsubscribe(endpoint);
      await api!.pushReminders(const []);
      return;
    }
    if (!supportedLocal) return;
    await init();
    await _plugin.cancelAllPendingNotifications();
  }

  int _nextId = 1000;

  /// Instance de l'app (pour les minuteurs de séance).
  static Notifications? instance;

  static const _timerId = 900;

  /// Fin d'un minuteur (repos, exercice en durée) quand l'écran est verrouillé ou l'app en arrière-plan.
  Future<void> scheduleTimerEnd(DateTime at, String title, String body) async {
    if (!supportedLocal) return;
    await init();
    if (!await enabled()) return;
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      id: _timerId,
      scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
      title: title,
      body: body,
      notificationDetails: _details('minuteur', Importance.max),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  /// Retire la fin de minuteur programmée (repos passé, séance terminée).
  Future<void> cancelTimerEnd() async {
    if (!supportedLocal || !_ready) return;
    await _plugin.cancel(id: _timerId);
  }

  /// Notification immédiate (alerte santé d'un client, nouveau message, test).
  Future<void> showNow(String title, String body, {String kind = 'alertes'}) async {
    if (supportedWeb) return api!.pushTest(title, body);
    if (!supportedLocal) return;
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
        'ramadan' => tr('Rappels ftour et shour'),
        'seance' => tr('Rappels entraînement'),
        'pesee' => tr('Rappel pesée'),
        'coucher' => tr('Rappel coucher'),
        'bilan' => tr('Bilan du vendredi'),
        'alertes' => tr('Alertes santé des clients'),
        'messages' => tr('Messages'),
        'minuteur' => tr('Minuteur de séance'),
        _ => tr('Rappels'),
      };
}
