import 'dart:async';

import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/push_environment.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';

/// Push-notification registration with the backend (`/api/appapi/device/`).
///
/// This class is the only registration workflow in the app:
///  - Registration runs after the signed-in voter's profile has loaded, as
///    a separate best-effort step. It never blocks sign-in, the profile, or
///    any election operation. Denied permission, missing Firebase Messaging
///    or a failed request only mean "no notifications".
///  - Every operation runs in one serial queue and belongs to the session
///    epoch it was started in. An operation from an earlier session (account
///    switch, logout) does nothing, so a stale callback can never register
///    this device for a previous account.
///  - Logout calls [deactivateForLogout] BEFORE Firebase sign-out, while the
///    ID token is still valid. It removes exactly this device's identifier
///    (in the request body, never the URL), so it cannot remove a newer
///    registration made from another device.
///  - Identifiers are never logged.
///
/// Identifier type (FBA-004): the app registers legacy FCM registration
/// tokens (`fcm_token`). Firebase Installation IDs need a notification sender
/// that sends with `Message.fid`, and once an installation registers an FID,
/// FCM rejects sends to its legacy tokens. Existing external senders remain
/// unverified, so moving to FIDs now could stop delivery.
/// The backend contract already accepts `type: 'fid'` for that coordinated
/// migration. Token and FID APIs are never mixed in one build.
class PushRegistration with WidgetsBindingObserver {
  PushRegistration({
    Future<String?> Function()? fetchToken,
    Future<bool> Function()? prepare,
    Stream<String> Function()? tokenRefreshes,
    Future<void> Function(String token, String type)? put,
    Future<void> Function(String token, String type)? delete,
    int Function()? epoch,
    this.retryDelays = const [
      Duration(seconds: 20),
      Duration(minutes: 2),
      Duration(minutes: 10),
    ],
    this.requestTimeout = const Duration(seconds: 8),
  }) : _fetchToken = fetchToken ?? firebaseToken,
       _prepare =
           prepare ??
           (fetchToken == null ? _firebasePrepare : () async => true),
       _tokenRefreshes = tokenRefreshes ?? _firebaseTokenRefreshes,
       _put = put ?? _apiPut,
       _delete = delete ?? _apiDelete,
       _epoch = epoch ?? (() => SessionEpoch.value);

  static PushRegistration instance = PushRegistration();

  /// The backend's explicit identifier type for what [_fetchToken] returns.
  static const identifierType = 'fcm_token';

  final Future<String?> Function() _fetchToken;
  final Future<bool> Function() _prepare;
  final Stream<String> Function() _tokenRefreshes;
  final Future<void> Function(String token, String type) _put;
  final Future<void> Function(String token, String type) _delete;
  final int Function() _epoch;
  final List<Duration> retryDelays;
  final Duration requestTimeout;

  int? _activeEpoch;
  String? _registeredToken;
  int? _registeredEpoch;
  String? _deviceToken;
  Future<void> _queue = Future.value();
  StreamSubscription<String>? _refreshSubscription;
  bool _observingLifecycle = false;
  Timer? _retryTimer;
  int _failures = 0;

  /// Whether registration is enabled for the current session.
  bool get isActive => _activeEpoch != null && _activeEpoch == _epoch();

  /// Whether this device is registered for the current session.
  bool get isRegistered =>
      _registeredToken != null && _registeredEpoch == _epoch();

  /// Enables registration for the current session and registers now.
  /// Safe to call repeatedly (session restore, profile reloads).
  Future<void> activate() {
    final epoch = _epoch();
    if (_activeEpoch != epoch) _failures = 0;
    _activeEpoch = epoch;
    _listen();
    return _enqueue(() => _register(epoch));
  }

  /// Ends the current session's registration without contacting the backend
  /// (account switched, or the session ended elsewhere). Pending and queued
  /// work for the old session becomes a no-op.
  void endSession() {
    _activeEpoch = null;
    _registeredToken = null;
    _registeredEpoch = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _failures = 0;
  }

  /// Stops registering and removes this device's registration from the
  /// signed-in account. Call before Firebase sign-out. Never throws; returns
  /// whether the backend confirmed the removal.
  ///
  /// A false result does not prove that notifications stop: the backend may
  /// still hold the identifier. Logout then also deletes the local FCM token
  /// (which makes the stored one undeliverable), and the next sign-in on this
  /// device moves the registration to the new account.
  Future<bool> deactivateForLogout() async {
    final epoch = _epoch();
    final known =
        (_registeredEpoch == epoch ? _registeredToken : null) ?? _deviceToken;
    endSession(); // nothing registers again for this session from here on
    var removed = false;
    try {
      await _enqueue(() async {
        if (epoch != _epoch()) return;
        final token = known ?? await _safeFetch();
        if (token == null || token.isEmpty) {
          removed = true; // this app never had an identifier to register
          return;
        }
        try {
          await _delete(token, identifierType).timeout(requestTimeout);
          removed = true;
        } catch (e) {
          debugPrint('Push deregistration failed: ${_describe(e)}');
        }
      }).timeout(requestTimeout * 2);
    } on TimeoutException {
      debugPrint('Push deregistration timed out');
    }
    return removed;
  }

  /// For a session that must end at once (the login window): the caller does
  /// not wait. Call before Firebase sign-out; what belongs to the ending
  /// session is captured here, synchronously. [delete] must carry that
  /// session's own credentials, so it can never act on a later account. The
  /// work runs in the registration queue, so a later session registers only
  /// after [dropIdentifier] has replaced this installation's identifier.
  /// Never throws.
  Future<void> endSessionAndCleanUp({
    required Future<void> Function(String token, String type) delete,
    required Future<void> Function() dropIdentifier,
  }) {
    final known =
        (_registeredEpoch == _epoch() ? _registeredToken : null) ??
        _deviceToken;
    endSession();
    return _enqueue(() async {
      final token = known ?? await _safeFetch();
      if (token != null && token.isNotEmpty) {
        try {
          await delete(token, identifierType).timeout(requestTimeout);
        } catch (e) {
          debugPrint('Push deregistration failed: ${_describe(e)}');
        }
      }
      _deviceToken = null;
      await dropIdentifier();
    });
  }

  void _listen() {
    if (_refreshSubscription == null) {
      try {
        _refreshSubscription = _tokenRefreshes().listen(
          (token) {
            if (token.isEmpty || !isActive) return;
            final epoch = _epoch();
            _enqueue(() => _register(epoch, token: token));
          },
          onError: (Object e) =>
              debugPrint('Push token refresh unavailable: ${e.runtimeType}'),
        );
      } catch (e) {
        debugPrint('Push token refresh unavailable: ${e.runtimeType}');
      }
    }
    if (!_observingLifecycle) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _observingLifecycle = true;
      } catch (_) {}
    }
  }

  /// Returning to the foreground re-checks the identifier: covers a later
  /// notification permission grant, an APNs token that arrived late, and a
  /// failed registration while offline. An unchanged, registered identifier
  /// causes no request.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !isActive) return;
    final epoch = _epoch();
    _enqueue(() => _register(epoch));
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _queue.then((_) => operation()).catchError((Object e) {
      debugPrint('Push registration error: ${e.runtimeType}');
    });
    _queue = next;
    return next;
  }

  bool _current(int epoch) => _activeEpoch == epoch && _epoch() == epoch;

  Future<void> _register(int epoch, {String? token}) async {
    if (!_current(epoch)) return;
    try {
      if (!await _prepare().timeout(requestTimeout)) {
        // Permission revoked in Settings: stop server delivery best-effort.
        final registered = _registeredToken;
        if (_current(epoch) && registered != null) {
          await _delete(registered, identifierType).timeout(requestTimeout);
          _registeredToken = null;
          _registeredEpoch = null;
        }
        return;
      }
    } catch (error) {
      if (_current(epoch)) _scheduleRetry(epoch, error);
      return;
    }
    if (!_current(epoch)) return;
    final value = token ?? await _safeFetch();
    if (!_current(epoch)) return;
    if (value == null || value.isEmpty) {
      _scheduleRetry(epoch, TimeoutException('Push identifier unavailable'));
      return;
    }
    _deviceToken = value;
    if (_registeredToken == value && _registeredEpoch == epoch) return;
    final replaced = _registeredEpoch == epoch ? _registeredToken : null;
    try {
      await _put(value, identifierType).timeout(requestTimeout);
      if (!_current(epoch)) return;
      _registeredToken = value;
      _registeredEpoch = epoch;
      _failures = 0;
      _retryTimer?.cancel();
      _retryTimer = null;
      // The account may have several devices, so the replaced identifier is
      // removed explicitly. Best effort: the sender prunes dead ones too.
      if (replaced != null) {
        try {
          await _delete(replaced, identifierType).timeout(requestTimeout);
        } catch (e) {
          debugPrint('Push replaced identifier cleanup: ${_describe(e)}');
        }
      }
    } catch (e) {
      if (!_current(epoch)) return;
      debugPrint('Push registration failed: ${_describe(e)}');
      _scheduleRetry(epoch, e);
    }
  }

  /// PUT is idempotent, so transient failures are retried a bounded number
  /// of times, never sooner than the server's Retry-After. Rejections that a
  /// retry cannot fix (validation, authentication, App Check) are not retried.
  void _scheduleRetry(int epoch, Object error) {
    final ex = error is ApiException ? error : null;
    final kind = ex?.kind;
    final transient =
        error is TimeoutException ||
        kind == null ||
        kind == ApiErrorKind.network ||
        kind == ApiErrorKind.server ||
        kind == ApiErrorKind.rateLimited ||
        kind == ApiErrorKind.unknown;
    if (!transient || _failures >= retryDelays.length) return;
    var delay = retryDelays[_failures];
    final serverDelay = ex?.retryAfter;
    if (serverDelay != null && serverDelay > delay) delay = serverDelay;
    _failures++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_current(epoch)) _enqueue(() => _register(epoch));
    });
  }

  Future<String?> _safeFetch() async {
    try {
      final token = await _fetchToken().timeout(requestTimeout);
      if (token != null && token.isNotEmpty) _deviceToken = token;
      return token;
    } catch (e) {
      debugPrint('Push identifier unavailable: ${e.runtimeType}');
      return null;
    }
  }

  static String _describe(Object e) => e is ApiException
      ? 'status=${e.status} kind=${e.kind.name}'
      : e.runtimeType.toString();

  // The legacy token APIs are deprecated in favour of FIDs; see the class
  // comment for why this release keeps them.
  static bool _legacyTopicRemoved = false;

  static Future<bool>? _permissionRequest;

  /// Asks for the notification permission once per installation and reports
  /// whether notifications may be shown. Concurrent callers share one dialog.
  static Future<bool> requestPermission() {
    return _permissionRequest ??= _requestPermission().whenComplete(
      () => _permissionRequest = null,
    );
  }

  static Future<bool> _firebasePrepare() async =>
      PushEnvironment.enabled && await requestPermission();

  static Future<bool> _requestPermission() async {
    final messaging = FirebaseMessaging.instance;
    var settings = await messaging.getNotificationSettings();
    final storage = GetStorage();
    if (settings.authorizationStatus == AuthorizationStatus.notDetermined ||
        (settings.authorizationStatus == AuthorizationStatus.denied &&
            storage.read<bool>('push_permission_asked') != true)) {
      await storage.write('push_permission_asked', true);
      settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    }
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// This installation's FCM token, or null while iOS has no APNs token.
  static Future<String?> firebaseToken() async {
    if (!PushEnvironment.enabled) return null;
    final messaging = FirebaseMessaging.instance;
    // Re-enable registration after logout before waiting for APNs: the iOS
    // plugin skips APNs registration at cold start while auto-init is off.
    await messaging.setAutoInitEnabled(true);
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        await messaging.getAPNSToken() == null) {
      return null;
    }
    // Leave the former shared topic; it has no election/account authorization boundary.
    if (!_legacyTopicRemoved) {
      try {
        await messaging.unsubscribeFromTopic('studenExitNotification');
        _legacyTopicRemoved = true;
      } catch (_) {
        debugPrint('Legacy push subscription cleanup unavailable');
      }
    }
    // ignore: deprecated_member_use
    return messaging.getToken();
  }

  static Stream<String> _firebaseTokenRefreshes() =>
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh;

  static Future<void> _apiPut(String token, String type) => Api.putApi(
    path: Paths.device,
    data: {'token': token, 'type': type, 'pushVersion': 1},
  );

  static Future<void> _apiDelete(String token, String type) =>
      Api.deleteApi(path: Paths.device, data: {'token': token, 'type': type});
}
