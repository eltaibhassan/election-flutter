import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:election/controllers/notification.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/screens/more/notification.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

/// Versioned payload. Only the authenticated inbox is an allowed push route.
class PushEnvelope {
  PushEnvelope._(this.data);
  final Map<String, String> data;
  String get uid => data['uid']!;
  String get key => '$uid:${data['notificationId']}';
  // Stable across processes; notifications no longer all overwrite ID 123.
  int get localId {
    var value = 0;
    for (final unit in key.codeUnits) {
      value = (value * 31 + unit) & 0x7fffffff;
    }
    return value == 0 ? 1 : value;
  }

  String title(String locale) => data['title_$locale'] ?? data['title']!;
  String body(String locale) => data['body_$locale'] ?? data['body']!;

  static PushEnvelope? parse(Map<String, dynamic> input) {
    final data = <String, String>{};
    for (final entry in input.entries) {
      if (entry.value is String) data[entry.key] = entry.value as String;
    }
    final objectId = RegExp(r'^[a-fA-F0-9]{24}$');
    if (data['pushVersion'] != '1' ||
        data['route'] != 'notifications' ||
        (data['uid'] ?? '').isEmpty ||
        !objectId.hasMatch(data['notificationId'] ?? '') ||
        !objectId.hasMatch(data['voterId'] ?? '') ||
        !objectId.hasMatch(data['electionId'] ?? '') ||
        (data['title'] ?? '').trim().isEmpty ||
        (data['body'] ?? '').trim().isEmpty) {
      return null;
    }
    return PushEnvelope._(data);
  }
}

/// Injectable policy. Passing policy tests is distinct from real FCM delivery.
class PushDisplay {
  PushDisplay({
    required this.currentUid,
    required this.locale,
    required this.seen,
    required this.remember,
    required this.display,
    required this.cancel,
    required this.allowed,
  });
  final String? Function() currentUid;
  final String Function() locale;
  final bool Function(String) seen;
  final Future<void> Function(String) remember;
  final Future<void> Function(PushEnvelope, String, String) display;
  final Future<void> Function(int) cancel;
  final Future<bool> Function() allowed;
  Future<void> _queue = Future.value();

  Future<void> receive(Map<String, dynamic> data) {
    final envelope = PushEnvelope.parse(data);
    if (envelope == null) return Future.value();
    final next = _queue
        .then((_) async {
          if (envelope.uid != currentUid() || seen(envelope.key)) return;
          if (!await allowed() || envelope.uid != currentUid()) return;
          await display(
            envelope,
            envelope.title(locale()),
            envelope.body(locale()),
          );
          if (envelope.uid != currentUid()) {
            await cancel(envelope.localId);
            return;
          }
          await remember(envelope.key);
        })
        .catchError((Object _) => debugPrint('Push display unavailable'));
    _queue = next;
    return next;
  }
}

class PushNotifications {
  PushNotifications({
    String? Function()? currentUid,
    bool Function()? canNavigate,
    void Function()? navigate,
    Future<void> Function()? clearTray,
  }) : _currentUid =
           currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
       _canNavigate =
           canNavigate ??
           (() =>
               Get.isRegistered<UserController>() &&
               UserController.instance.userInfo.value != null &&
               Get.key.currentState != null),
       _navigate =
           navigate ??
           (() {
             if (Get.currentRoute != '/notifications') {
               Get.to(
                 () => const NotificationsScreen(),
                 routeName: '/notifications',
               );
             }
           }),
       _cleanup = clearTray ?? _clearTray;
  static final instance = PushNotifications();
  final String? Function() _currentUid;
  final bool Function() _canNavigate;
  final void Function() _navigate;
  final Future<void> Function() _cleanup;
  bool _initialized = false;
  bool _rootReady = false;
  PushEnvelope? _pending;
  final Set<String> _opened = {};
  static final Set<String> _memoryReceipts = {};
  static bool _receiptsReady = false;

  static Future<void> initializeReceipts() async {
    try {
      // Background writes must never overwrite the app's settings container.
      await GetStorage.init('push_receipts');
      _receiptsReady = true;
    } catch (_) {
      debugPrint('Push receipt persistence unavailable');
    }
  }

  static PushDisplay displayPolicy() => PushDisplay(
    currentUid: () => FirebaseAuth.instance.currentUser?.uid,
    locale: () => GetStorage().read<String>(appLang) == 'en' ? 'en' : 'ar',
    seen: (key) =>
        _memoryReceipts.contains(key) ||
        (_receiptsReady &&
            (GetStorage('push_receipts').read<List>('receipts') ?? []).contains(
              key,
            )),
    remember: (key) async {
      _memoryReceipts.add(key);
      if (_memoryReceipts.length > 128) {
        _memoryReceipts.remove(_memoryReceipts.first);
      }
      if (!_receiptsReady) return;
      final receipts = List<String>.from(
        GetStorage('push_receipts').read<List>('receipts') ?? [],
      );
      receipts.remove(key);
      receipts.add(key);
      await GetStorage('push_receipts').write(
        'receipts',
        receipts
            .skip(receipts.length > 128 ? receipts.length - 128 : 0)
            .toList(),
      );
    },
    display: (envelope, title, body) => PubController.createNotification(
      id: envelope.localId,
      title: title,
      body: body,
      payload: envelope.data,
    ),
    cancel: (id) => AwesomeNotifications().cancel(id),
    allowed: () => AwesomeNotifications().isNotificationAllowed(),
  );

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await initializeReceipts();
    final policy = displayPolicy();
    FirebaseMessaging.onMessage.listen(
      (message) => policy.receive(message.data),
    );
    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => onTap(message.data),
    );
    try {
      // Awesome Notifications alone displays foreground content.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: false,
            badge: false,
            sound: false,
          );
      await AwesomeNotifications().setListeners(
        onActionReceivedMethod: notificationAction,
      );
      final local = await AwesomeNotifications().getInitialNotificationAction(
        removeFromActionEvents: true,
      );
      if (local?.payload != null) onTap(local!.payload!);
      final remote = await FirebaseMessaging.instance.getInitialMessage();
      if (remote != null) onTap(remote.data);
    } catch (_) {
      debugPrint('Push interaction setup unavailable');
    }
  }

  void onTap(Map<String, dynamic> data) {
    final envelope = PushEnvelope.parse(data);
    if (envelope == null ||
        envelope.uid != _currentUid() ||
        _opened.contains(envelope.key)) {
      return;
    }
    _pending = envelope;
    openPending();
  }

  void rootReady() {
    _rootReady = true;
    openPending();
  }

  void openPending() {
    final pending = _pending;
    if (!_rootReady || pending == null || !_canNavigate()) return;
    _pending = null;
    if (pending.uid != _currentUid()) return;
    _opened.add(pending.key);
    if (_opened.length > 128) _opened.remove(_opened.first);
    _navigate();
  }

  void endSession({String? preserveUid}) {
    if (_pending?.uid != preserveUid) _pending = null;
    _rootReady = false;
    _opened.clear();
    unawaited(_cleanup());
  }

  static Future<void> _clearTray() async {
    try {
      await AwesomeNotifications().cancelAll();
      await AwesomeNotifications().resetGlobalBadge();
    } catch (_) {
      debugPrint('Push session cleanup unavailable');
    }
  }
}

@pragma('vm:entry-point')
Future<void> notificationAction(ReceivedAction action) async {
  if (action.payload != null) PushNotifications.instance.onTap(action.payload!);
}
