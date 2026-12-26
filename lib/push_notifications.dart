import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:election/controllers/notification.dart';
import 'package:election/controllers/root_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/screens/more/notification.dart';
import 'package:election/screens/more/public_notification.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

/// Versioned payload. The only allowed push routes are the authenticated inbox,
/// a read-only view of a general notice's own text, and the signed-in voter's
/// own election screen (stage notices).
class PushEnvelope {
  PushEnvelope._(this.data);
  final Map<String, String> data;

  static const stageStarted = 'ELECTION_STAGE_STARTED';

  bool get isGeneral => data['type'] == 'general';
  bool get isStageStart => data['type'] == stageStarted;

  /// General and stage notices are public and belong to no account.
  bool get isPublic => isGeneral || isStageStart;
  String? get uid => isPublic ? null : data['uid'];
  String get key => isStageStart
      ? 'stage:${data['electionId']}:${data['stage']}:${data['stageStartDate']}'
      : '${uid ?? 'general'}:${data['notificationId']}';
  // Stable across processes; notifications no longer all overwrite ID 123.
  int get localId {
    var value = 0;
    for (final unit in key.codeUnits) {
      value = (value * 31 + unit) & 0x7fffffff;
    }
    return value == 0 ? 1 : value;
  }

  String title(String locale) => data['title_$locale'] ?? data['title'] ?? '';
  String body(String locale) => data['body_$locale'] ?? data['body'] ?? '';

  static final _objectId = RegExp(r'^[a-fA-F0-9]{24}$');

  static Map<String, String> _strings(Map<String, dynamic> input) => {
    for (final entry in input.entries)
      if (entry.value is String) entry.key: entry.value as String,
  };

  static PushEnvelope? parse(Map<String, dynamic> input) {
    final data = _strings(input);
    if (data['type'] == stageStarted) return _parseStage(data);
    if (data['pushVersion'] != '1' ||
        data['route'] != 'notifications' ||
        !_objectId.hasMatch(data['notificationId'] ?? '') ||
        (data['title'] ?? '').trim().isEmpty ||
        (data['body'] ?? '').trim().isEmpty) {
      return null;
    }
    if (data['type'] != 'general' &&
        ((data['uid'] ?? '').isEmpty ||
            !_objectId.hasMatch(data['voterId'] ?? '') ||
            !_objectId.hasMatch(data['electionId'] ?? ''))) {
      return null;
    }
    return PushEnvelope._(data);
  }

  static PushEnvelope? _parseStage(Map<String, String> data) {
    if (data['pushVersion'] != '1' ||
        data['route'] != 'election' ||
        !_objectId.hasMatch(data['electionId'] ?? '') ||
        (data['stage'] ?? '').isEmpty ||
        (data['stageStartDate'] ?? '').isEmpty ||
        (data['title'] ?? '').trim().isEmpty ||
        (data['body'] ?? '').trim().isEmpty) {
      return null;
    }
    return PushEnvelope._(data);
  }

  /// A tapped private alert without account data (the server still held this
  /// installation as an older build). It can only open the signed-in inbox.
  static PushEnvelope? genericAlert(Map<String, dynamic> input, String? uid) {
    final data = _strings(input);
    if (uid == null ||
        data.containsKey('pushVersion') ||
        data['type'] != 'private' ||
        data['route'] != 'notifications' ||
        !_objectId.hasMatch(data['notificationId'] ?? '')) {
      return null;
    }
    return PushEnvelope._({...data, 'uid': uid});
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
          bool foreign() => !envelope.isPublic && envelope.uid != currentUid();
          if (foreign() || seen(envelope.key)) return;
          if (!await allowed() || foreign()) return;
          await display(
            envelope,
            envelope.title(locale()),
            envelope.body(locale()),
          );
          if (foreign()) {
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
    bool Function()? canNavigatePublic,
    void Function(String title, String body)? navigatePublic,
    String? Function()? electionId,
    void Function()? navigateElection,
    String Function()? locale,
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
       _canNavigatePublic =
           canNavigatePublic ?? (() => Get.key.currentState != null),
       _navigatePublic =
           navigatePublic ??
           ((title, body) => Get.to(
             () => PublicNotificationScreen(title: title, body: body),
             routeName: '/public-notification',
             preventDuplicates: false,
           )),
       _navigateElection =
           navigateElection ??
           (() {
             WelcomeController.instance.currentIndex.value = 0;
             Get.until((route) => route.isFirst);
           }),
       _electionId =
           electionId ??
           (() => UserController.instance.userInfo.value?.electionId),
       _locale = locale ?? _savedLocale,
       _cleanup = clearTray ?? _clearTray;
  static final instance = PushNotifications();
  final String? Function() _currentUid;
  final bool Function() _canNavigate;
  final void Function() _navigate;
  final bool Function() _canNavigatePublic;
  final void Function(String title, String body) _navigatePublic;
  final String? Function() _electionId;
  final void Function() _navigateElection;
  final String Function() _locale;
  final Future<void> Function() _cleanup;
  bool _initialized = false;
  bool _rootReady = false;
  bool _launched = false;
  PushEnvelope? _pending;
  final Set<String> _opened = {};
  static String _savedLocale() =>
      GetStorage().read<String>(appLang) == 'en' ? 'en' : 'ar';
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
    locale: _savedLocale,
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
    // iOS draws notification payloads itself (presentation options below);
    // Android never does while the app is in the foreground.
    final systemDraws = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    FirebaseMessaging.onMessage.listen((message) {
      if (systemDraws && message.notification != null) return;
      policy.receive(message.data);
    });
    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => onTap(message.data),
    );
    try {
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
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
    final uid = _currentUid();
    final envelope =
        PushEnvelope.parse(data) ?? PushEnvelope.genericAlert(data, uid);
    if (envelope == null ||
        (!envelope.isPublic && envelope.uid != uid) ||
        _opened.contains(envelope.key)) {
      return;
    }
    _pending = envelope;
    openPending();
  }

  /// The splash screen is replacing the whole navigation stack.
  void launchStarted() => _launched = false;

  /// The splash screen has left; a signed-out tap may now open its view.
  void launchFinished() {
    _launched = true;
    openPending();
  }

  void rootReady() {
    _rootReady = true;
    openPending();
  }

  void openPending() {
    final pending = _pending;
    if (pending == null) return;
    final uid = _currentUid();
    final signedOutNotice = pending.isGeneral && uid == null;
    if (signedOutNotice
        ? !_launched || !_canNavigatePublic()
        : !_rootReady || !_canNavigate()) {
      return;
    }
    _pending = null;
    if (!pending.isPublic && pending.uid != uid) return;
    _opened.add(pending.key);
    if (_opened.length > 128) _opened.remove(_opened.first);
    if (pending.isStageStart) {
      // Only ever the voter's own election; any other notice opens nothing.
      if (pending.data['electionId'] == _electionId()) _navigateElection();
      return;
    }
    // The inbox lists only the voter's own election.
    if (pending.isGeneral &&
        (signedOutNotice || pending.data['electionId'] != _electionId())) {
      final locale = _locale();
      _navigatePublic(pending.title(locale), pending.body(locale));
    } else {
      _navigate();
    }
  }

  void endSession({String? preserveUid}) {
    final pending = _pending;
    if (pending != null && !pending.isPublic && pending.uid != preserveUid) {
      _pending = null;
    }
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
