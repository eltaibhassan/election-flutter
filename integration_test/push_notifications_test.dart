// Native local-notification verification with synthetic identities/payloads.
// Does NOT initialize Firebase, authenticate a user, call production APIs or prove FCM delivery.
import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:election/controllers/notification.dart';
import 'package:election/push_notifications.dart';
// The stand-alone test shell uses Flutter's MaterialApp, like GetMaterialApp.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

Completer<Map<String, String?>>? _nativeAction;

@pragma('vm:entry-point')
Future<void> nativeTestAction(ReceivedAction action) async {
  final pending = _nativeAction;
  if (pending != null && !pending.isCompleted) {
    pending.complete(action.payload ?? {});
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native channel, permission-aware local display and recipient policy (SIMULATED)',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Notification test harness')),
        ),
      );
      await PubController.initializeLocalNotifications();
      final plugin = AwesomeNotifications();
      await plugin.setListeners(onActionReceivedMethod: nativeTestAction);
      final permission = await plugin.isNotificationAllowed();
      String? uid = 'isolated-synthetic-account';
      final receipts = <String>{};
      var nativeDisplays = 0;
      final data = <String, dynamic>{
        'pushVersion': '1',
        'uid': uid,
        'notificationId': 'aaaaaaaaaaaaaaaaaaaaaaaa',
        'voterId': 'bbbbbbbbbbbbbbbbbbbbbbbb',
        'electionId': 'cccccccccccccccccccccccc',
        'route': 'notifications',
        'title': 'انتخاب / Intikhab',
        'body': 'اختبار محلي / Local test',
      };
      final service = PushDisplay(
        currentUid: () => uid,
        locale: () => 'ar',
        seen: receipts.contains,
        remember: (key) async {
          receipts.add(key);
        },
        allowed: () async => permission,
        display: (envelope, title, body) async {
          await PubController.createNotification(
            id: envelope.localId,
            title: title,
            body: body,
            payload: envelope.data,
          );
          nativeDisplays++;
        },
        cancel: plugin.cancel,
      );
      await service.receive(data);
      await service.receive(data);
      expect(nativeDisplays, permission ? 1 : 0);
      if (permission) {
        final id = PushEnvelope.parse(data)!.localId;
        var active = await plugin.isNotificationActiveOnStatusBar(id: id);
        for (var attempt = 0; !active && attempt < 20; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          active = await plugin.isNotificationActiveOnStatusBar(id: id);
        }
        expect(active, true);
        if (const bool.fromEnvironment('NATIVE_NOTIFICATION_TAP')) {
          _nativeAction = Completer<Map<String, String?>>();
          // Automation taps the actual Android notification; this is still a local test.
          // ignore: avoid_print
          print('SIMULATED_PUSH_AWAITING_NATIVE_TAP');
          final action = await _nativeAction!.future.timeout(
            const Duration(seconds: 45),
          );
          expect(action['notificationId'], data['notificationId']);
          expect(action['uid'], uid);
          // ignore: avoid_print
          print('SIMULATED_PUSH_NATIVE_TAP_RECEIVED realFcm=false');
        }
        await plugin.cancel(id);
      }
      uid = 'next-account';
      await service.receive({
        ...data,
        'notificationId': 'dddddddddddddddddddddddd',
      });
      uid = null;
      await service.receive(data);
      expect(nativeDisplays, permission ? 1 : 0);
      // Evidence explicitly distinguishes denied permission from native display.
      // ignore: avoid_print
      print(
        'SIMULATED_PUSH permission=$permission nativeDisplays=$nativeDisplays realFcm=false',
      );
    },
  );
}
