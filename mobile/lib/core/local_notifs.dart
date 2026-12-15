import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// flutter_local_notifications: permission request + informational notifications
/// (session started / extended on the rental phone, "unit locked" alerts on the
/// owner's phone). The always-on live countdown is posted natively (Notifier.kt)
/// because it must keep updating even when the Flutter UI is not running.
class LocalNotifs {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _info = AndroidNotificationDetails(
    'loyxky_info',
    'HULAM KO! updates',
    channelDescription: 'Session started / extended, unit locked alerts',
    importance: Importance.high,
    priority: Priority.high,
  );

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (_) {}
  }

  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> show(int id, String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: _info),
      );
    } catch (_) {}
  }
}
