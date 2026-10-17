import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local (on-device) notifications for the budget-exceeded warning
/// (FR-04c, revised — see finance-module-requirements-updated.md). Not a
/// server-triggered push (FCM is outside CP1's technology stack): this
/// fires only while the app runs the check itself, right after a
/// transaction is saved — not while the app is fully closed.
class NotificationsService {
  static final NotificationsService _instance =
      NotificationsService._internal();
  factory NotificationsService() => _instance;
  NotificationsService._internal();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
    );
  }

  Future<void> showBudgetExceeded({
    required String title,
    required String body,
  }) {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'budget_warnings',
        'Budget warnings',
        channelDescription:
            'Alerts you when your spending exceeds your monthly budget.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    return _plugin.show(0, title, body, details);
  }
}
