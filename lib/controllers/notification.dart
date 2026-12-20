import 'package:election/utils/constants/image_string.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:material_ui/material_ui.dart';

class PubController {
  static ReceivedAction? initialAction;
  static Future<void> initializeLocalNotifications() async {
    await AwesomeNotifications().initialize(
      null, //'resource://drawable/res_app_icon',//
      [
        NotificationChannel(
          channelKey: 'salamatchannel6',
          channelName: 'Alerts',
          channelDescription: 'Notification tests as alerts',
          playSound: true,
          onlyAlertOnce: true,
          groupAlertBehavior: GroupAlertBehavior.Children,
          importance: NotificationImportance.Max,
          defaultPrivacy: NotificationPrivacy.Private,
          defaultColor: Colors.deepPurple,
          ledColor: Colors.deepPurple,
          enableLights: true,
          enableVibration: true,
        ),
      ],
      debug: false,
    );

    // initialAction = await AwesomeNotifications()
    //     .getInitialNotificationAction(removeFromActionEvents: false);
  }

  static Future<void> createNotification({
    required String title,
    required String body,
  }) async {
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: 123,
        channelKey: 'salamatchannel6',
        color: Colors.white,
        title: title,
        body: body,
        // category: NotificationCategory.Alarm,
        wakeUpScreen: true,
        fullScreenIntent: true,
        autoDismissible: true,
        backgroundColor: Colors.orange,
        bigPicture: notificationAssImage,
        largeIcon: notificationAssImage,
        // notificationLayout: NotificationLayout.BigPicture,
      ),
    );
  }

  static Future<void> checkNotificationPermisstion() async {
    final isAllowed = await AwesomeNotifications().isNotificationAllowed();
    if (!isAllowed) {
      AwesomeNotifications().requestPermissionToSendNotifications();
    }
  }
}
