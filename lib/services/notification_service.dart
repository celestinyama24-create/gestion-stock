import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const String _enabledKey = 'notifications_boutique_activees';
  static const int _dailyReminderId = 7101;
  static const int _testNotificationId = 7102;
  static const int _scheduledTestNotificationId = 7103;
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Africa/Kinshasa'));
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _plugin.initialize(settings);
    const channel = AndroidNotificationChannel(
      'rappels_boutique',
      'Rappels de la boutique',
      description: 'Rappels utiles pour le suivi quotidien de la boutique.',
      importance: Importance.defaultImportance,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    const messageChannel = AndroidNotificationChannel(
      'messages_boutique',
      'Nouveaux messages',
      description: 'Alertes lors de la réception de nouveaux messages de la boutique.',
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(messageChannel);
    const activityChannel = AndroidNotificationChannel(
      'activites_boutique',
      'Activités de la boutique',
      description: 'Alertes lors des nouvelles ventes et des nouveaux messages.',
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(activityChannel);
    _initialized = true;
  }

  static Future<bool> _demanderAutorisation() async {
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final autorise = await android?.requestNotificationsPermission();
    return autorise ?? true;
  }

  static Future<bool> activerRappelQuotidien() async {
    if (!await _demanderAutorisation()) return false;
    await programmerRappelQuotidien();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    return true;
  }

  static Future<void> programmerRappelQuotidien() async {
    await initialize();
    final maintenant = tz.TZDateTime.now(tz.local);
    var prochain = tz.TZDateTime(
      tz.local, maintenant.year, maintenant.month, maintenant.day, 19,
    );
    if (!prochain.isAfter(maintenant)) {
      prochain = prochain.add(const Duration(days: 1));
    }
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rappels_boutique',
        'Rappels de la boutique',
        channelDescription:
            'Rappels utiles pour le suivi quotidien de la boutique.',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        icon: '@mipmap/ic_launcher',
      ),
    );
    try {
      await _plugin.zonedSchedule(
        _dailyReminderId,
        'Point quotidien de la boutique',
        'Vérifiez les ventes du jour et les articles à réapprovisionner.',
        prochain,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Android peut refuser les alarmes exactes : conserver un rappel inexact.
      await _plugin.zonedSchedule(
        _dailyReminderId,
        'Point quotidien de la boutique',
        'Vérifiez les ventes du jour et les articles à réapprovisionner.',
        prochain,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  static Future<void> restaurerProgrammationSiActive() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_enabledKey) == true) {
      await programmerRappelQuotidien();
    }
  }

  static Future<void> desactiver() async {
    await initialize();
    await _plugin.cancel(_dailyReminderId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
  }

  static Future<void> testerNotification() async {
    if (!await _demanderAutorisation()) {
      throw StateError('Autorisation de notification refusée.');
    }
    await _plugin.show(
      _testNotificationId,
      'Notifications activées',
      'GG-Mapapa peut maintenant vous rappeler le suivi de la boutique.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'rappels_boutique',
          'Rappels de la boutique',
          channelDescription:
              'Rappels utiles pour le suivi quotidien de la boutique.',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }

  static Future<bool> demanderAutorisationNotifications() async {
    return _demanderAutorisation();
  }

  static Future<void> afficherNotificationMessage({
    required int id,
    required String titre,
    required String message,
  }) async {
    try {
      await initialize();
      await _plugin.show(
        id,
        titre,
        message,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'activites_boutique',
            'Activités de la boutique',
            channelDescription:
                'Alertes lors des nouvelles ventes et des nouveaux messages.',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
    } catch (_) {
      // Une alerte système indisponible ne doit jamais interrompre la synchronisation.
    }
  }

  static Future<int> testerRappelProgramme() async {
    if (!await _demanderAutorisation()) {
      throw StateError('Autorisation de notification refusée.');
    }
    final maintenant = tz.TZDateTime.now(tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rappels_boutique',
        'Rappels de la boutique',
        channelDescription:
            'Rappels utiles pour le suivi quotidien de la boutique.',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );
    final declenchement = maintenant.add(const Duration(minutes: 1));
    try {
      await _plugin.zonedSchedule(
        _scheduledTestNotificationId,
        'Test de rappel programmé',
        'La programmation des notifications GG-Mapapa fonctionne.',
        declenchement,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        _scheduledTestNotificationId,
        'Test de rappel programmé',
        'La programmation des notifications GG-Mapapa fonctionne.',
        declenchement,
        details,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    final enAttente = await _plugin.pendingNotificationRequests();
    return enAttente.length;
  }

  static Future<bool> sontActivees() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) == true;
  }
}
