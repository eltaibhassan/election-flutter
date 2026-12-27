import 'dart:async';

import 'package:election/push_registration.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:get_storage/get_storage.dart';

/// Topic for general notifications (backend `BROADCAST_TOPIC`). Public content.
const broadcastTopic = 'intikhab_all_users';

/// Topic of one election (backend `electionTopic`): stage notices. Public content.
String electionTopic(String electionId) => 'intikhab_election_$electionId';

/// Keeps this installation subscribed to [broadcastTopic], signed in or not,
/// and to the [electionTopic] of the signed-in voter's election only.
///
/// A subscription belongs to the FCM token, so it is requested once per token:
/// on first launch, after a token refresh and after logout replaces the token.
class BroadcastSubscription with WidgetsBindingObserver {
  BroadcastSubscription({
    Future<String?> Function()? fetchToken,
    Future<void> Function(String topic)? subscribe,
    Future<void> Function(String topic)? unsubscribe,
    Future<void> Function()? deleteToken,
    Stream<String> Function()? tokenRefreshes,
    Object? Function(String key)? read,
    Future<void> Function(String key, Object? value)? write,
    bool Function()? signedIn,
    this.retryDelays = const [
      Duration(seconds: 20),
      Duration(minutes: 2),
      Duration(minutes: 10),
    ],
    this.timeout = const Duration(seconds: 15),
  }) : _fetchToken = fetchToken ?? PushRegistration.firebaseToken,
       _subscribe =
           subscribe ??
           ((topic) => FirebaseMessaging.instance.subscribeToTopic(topic)),
       _unsubscribe =
           unsubscribe ??
           ((topic) => FirebaseMessaging.instance.unsubscribeFromTopic(topic)),
       _deleteToken =
           deleteToken ??
           // ignore: deprecated_member_use
           (() => FirebaseMessaging.instance.deleteToken()),
       _tokenRefreshes =
           tokenRefreshes ??
           // ignore: deprecated_member_use
           (() => FirebaseMessaging.instance.onTokenRefresh),
       _read = read ?? ((key) => GetStorage().read(key)),
       _write = write ?? ((key, value) => GetStorage().write(key, value)),
       _signedIn =
           signedIn ?? (() => FirebaseAuth.instance.currentUser != null);

  static BroadcastSubscription instance = BroadcastSubscription();

  static const subscribedKey = 'push_topic_token';
  static const resetKey = 'push_token_reset_pending';

  /// `"<electionId> <token>"` of the current election subscription.
  static const electionKey = 'push_election_topic';
  static final _objectId = RegExp(r'^[a-fA-F0-9]{24}$');

  final Future<String?> Function() _fetchToken;
  final Future<void> Function(String topic) _subscribe;
  final Future<void> Function(String topic) _unsubscribe;
  final Future<void> Function() _deleteToken;
  final Stream<String> Function() _tokenRefreshes;
  final Object? Function(String key) _read;
  final Future<void> Function(String key, Object? value) _write;
  final bool Function() _signedIn;
  final List<Duration> retryDelays;
  final Duration timeout;

  Future<void> _queue = Future.value();
  StreamSubscription<String>? _refreshSubscription;
  Timer? _retryTimer;
  int _failures = 0;
  bool _started = false;
  String? _electionId;

  /// Safe to call repeatedly. Never throws.
  Future<void> start() {
    if (!_started) {
      _started = true;
      try {
        _refreshSubscription = _tokenRefreshes().listen(
          (_) => ensure(),
          onError: (Object _) => debugPrint('Push topic refresh unavailable'),
        );
        WidgetsBinding.instance.addObserver(this);
      } catch (e) {
        debugPrint('Push topic setup unavailable: ${e.runtimeType}');
      }
    }
    return ensure();
  }

  Future<void> ensure() => _enqueue(_ensure);

  /// The signed-in voter's election, taken from the loaded profile.
  Future<void> followElection(String electionId) {
    if (!_objectId.hasMatch(electionId)) return Future.value();
    _electionId = electionId;
    if (!_started) return Future.value(); // [start] subscribes it
    final stored = _read(electionKey);
    if (stored is String && stored.startsWith('$electionId ')) {
      return Future.value();
    }
    return ensure();
  }

  /// The session ended without a logout (revoked or deleted account). The
  /// backend could not be told, so the token it still holds for that account is
  /// replaced; its topics go with it.
  Future<void> signedOut() =>
      _started ? afterLogout(tokenDeleted: false) : Future.value();

  /// Logout replaces the token so that nothing addressed to the previous
  /// account can reach this device; the new token is subscribed again. With
  /// [tokenDeleted] false (offline) the replacement is retried later.
  Future<void> afterLogout({required bool tokenDeleted}) {
    // It may run after another voter has signed in: keep their election then.
    if (!_signedIn()) _electionId = null;
    return _enqueue(() async {
      await _write(subscribedKey, null);
      if (tokenDeleted) {
        await _write(electionKey, null); // its topics went with the token
      } else {
        await _write(resetKey, true);
      }
      await _ensure();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ensure();
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _queue.then((_) => operation()).catchError((Object e) {
      debugPrint('Push topic subscription unavailable: ${e.runtimeType}');
      _scheduleRetry();
    });
    _queue = next;
    return next;
  }

  Future<void> _ensure() async {
    if (_read(resetKey) == true) {
      // A signed-in account takes ownership of the token when it registers,
      // so only a signed-out installation still needs a new one.
      if (!_signedIn()) {
        await _deleteToken().timeout(timeout);
        await _write(subscribedKey, null);
        await _write(electionKey, null);
      }
      await _write(resetKey, null);
    }
    final token = await _fetchToken().timeout(timeout);
    if (token == null || token.isEmpty) {
      _scheduleRetry(); // e.g. the APNs token has not arrived yet
      return;
    }
    if (_read(subscribedKey) != token) {
      await _subscribe(broadcastTopic).timeout(timeout);
      await _write(subscribedKey, token);
    }
    await _syncElection(token);
    _failures = 0;
    _retryTimer?.cancel();
  }

  Future<void> _syncElection(String token) async {
    final stored = _read(electionKey);
    final previous = stored is String ? stored.split(' ').first : null;
    // Until the profile has loaded, the stored election still applies.
    final wanted = _signedIn() ? _electionId ?? previous : null;
    if (previous != null && previous != wanted) {
      await _unsubscribe(electionTopic(previous)).timeout(timeout);
      await _write(electionKey, null);
    }
    if (wanted != null && _read(electionKey) != '$wanted $token') {
      await _subscribe(electionTopic(wanted)).timeout(timeout);
      await _write(electionKey, '$wanted $token');
    }
  }

  void _scheduleRetry() {
    if (_failures >= retryDelays.length) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(retryDelays[_failures++], ensure);
  }

  @visibleForTesting
  Future<void> dispose() async {
    _retryTimer?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    await _refreshSubscription?.cancel();
  }
}
