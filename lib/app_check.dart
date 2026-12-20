import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Header the backend verifies (election-backend `_core/app-check.ts`).
const appCheckHeader = 'X-Firebase-AppCheck';

/// Attestation providers for one build type.
///
/// Release and profile builds always use the platform attestation providers.
/// Debug providers are chosen only when [debugBuild] is true, and the app
/// passes the compile-time constant `kDebugMode`, so a release binary cannot
/// select them. No debug token is passed: the SDK generates a local debug
/// secret on first run, which a developer registers in the Firebase Console.
/// Debug tokens are never compiled into the app.
({AndroidAppCheckProvider android, AppleAppCheckProvider apple})
appCheckProvidersFor({required bool debugBuild}) => debugBuild
    ? (android: const AndroidDebugProvider(), apple: const AppleDebugProvider())
    : (
        android: const AndroidPlayIntegrityProvider(),
        // App Attest needs the App Attest entitlement and an App ID capability
        // first (an external configuration step). DeviceCheck works without it.
        apple: const AppleDeviceCheckProvider(),
      );

/// Supplies App Check tokens for requests to the Intikhab API.
///
/// Never throws and never blocks a request for long. Whether a missing token
/// matters is decided by the backend: in `off` and `monitor` modes requests
/// go through without one, and in `enforce` mode the backend answers with an
/// explicit `APP_CHECK_*` error that the app shows to the user.
class AppCheckTokens {
  AppCheckTokens({
    this._fetch,
    DateTime Function()? clock,
    this.timeout = const Duration(seconds: 3),
    this.failureBackoff = const Duration(seconds: 30),
  }) : _clock = clock ?? DateTime.now;

  static final AppCheckTokens instance = AppCheckTokens();

  Future<String?> Function(bool forceRefresh)? _fetch;
  final DateTime Function() _clock;
  final Duration timeout;
  final Duration failureBackoff;

  Future<String?>? _inFlight;
  bool _inFlightForced = false;
  DateTime? _failedAt;

  bool get isEnabled => _fetch != null;

  /// Activates App Check once Firebase is initialized. A failure leaves the
  /// app working without App Check headers (see the class comment).
  Future<void> activate({bool debugBuild = kDebugMode}) async {
    if (_fetch != null) return;
    try {
      final providers = appCheckProvidersFor(debugBuild: debugBuild);
      await FirebaseAppCheck.instance
          .activate(
            providerAndroid: providers.android,
            providerApple: providers.apple,
          )
          .timeout(const Duration(seconds: 10));
      _fetch = (force) => FirebaseAppCheck.instance.getToken(force);
    } catch (e) {
      debugPrint('App Check unavailable: ${e.runtimeType}');
    }
  }

  /// The current token, or null when none is available. Concurrent callers
  /// share one request. After a failure, unforced calls return null for
  /// [failureBackoff] so that requests are not slowed by repeated attempts
  /// (emulators, devices without Play services, offline).
  Future<String?> token({bool forceRefresh = false}) {
    final fetch = _fetch;
    if (fetch == null) return Future.value();
    final failedAt = _failedAt;
    if (!forceRefresh &&
        failedAt != null &&
        _clock().difference(failedAt) < failureBackoff) {
      return Future.value();
    }
    final current = _inFlight;
    if (current != null && (!forceRefresh || _inFlightForced)) return current;
    late final Future<String?> request;
    request = () async {
      try {
        final value = await fetch(forceRefresh).timeout(timeout);
        if (value == null || value.isEmpty) {
          _failedAt = _clock();
          return null;
        }
        _failedAt = null;
        return value;
      } catch (e) {
        _failedAt = _clock();
        debugPrint('App Check token unavailable: ${e.runtimeType}');
        return null;
      } finally {
        if (identical(_inFlight, request)) _inFlight = null;
      }
    }();
    _inFlight = request;
    _inFlightForced = forceRefresh;
    return request;
  }
}
