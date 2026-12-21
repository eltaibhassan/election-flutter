import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';

class PubController {
  // Preserve published users' channel preferences.
  static const channelKey = 'salamatchannel6';
  static String? get _icon =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'resource://drawable/ic_notification'
      : null;
  static Future<void> initializeLocalNotifications() async {
    final initialized = await AwesomeNotifications().initialize(_icon, [
      NotificationChannel(
        channelKey: channelKey,
        channelName: 'Intikhab alerts / تنبيهات انتخاب',
        channelDescription: 'Account notifications / تنبيهات الحساب',
        playSound: true,
        onlyAlertOnce: true,
        importance: NotificationImportance.High,
        defaultPrivacy: NotificationPrivacy.Private,
        enableVibration: true,
        channelShowBadge: true,
      ),
    ], debug: false);
    if (!initialized) {
      throw StateError('Native notifications were not initialized');
    }
  }

  static Future<void> createNotification({
    required int id,
    required String title,
    required String body,
    required Map<String, String> payload,
  }) async {
    final created = await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: channelKey,
        icon: _icon,
        title: title,
        body: body,
        payload: payload,
        badge: 1,
        autoDismissible: true,
        notificationLayout: NotificationLayout.BigText,
      ),
    );
    if (!created) throw StateError('Native notification was not created');
  }
}
