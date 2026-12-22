import 'dart:math';

/// Realtime timing contract (INTIKHAB-REALTIME-OPTIMIZATION-01).
///
/// Mirror of the backend's `src/realtime/config.ts`: keep both files identical in meaning.
/// The server-only values (authorization revalidation, maximum lifetime, heartbeat) are listed
/// so a drift between the repositories is visible and covered by a test.
class RealtimeConfig {
  RealtimeConfig._();

  /// Server: trusted membership reload for each open stream.
  static const authorizationRevalidationMs = 120000;

  /// Server: hard stream lifetime, always capped by the token expiration.
  static const maxConnectionLifetimeMs = 300000;

  /// Server: heartbeat comment cadence.
  static const heartbeatMs = 20000;

  /// Abort a stream that delivered no bytes (events or heartbeats) for this long.
  static const inactivityTimeoutMs = 65000;

  /// Recovery refresh of non-polled resources while a healthy stream is connected.
  static const safetyRefreshMs = 120000;

  /// Cadence of that same single recovery timer while no stream is connected.
  static const disconnectedRefreshMs = 60000;

  /// Periodic refresh of the polled resources (settings, delegations) while not connected.
  static const voterFallbackPollMs = 15000;

  /// Exponential reconnection backoff, never above [maxBackoffMs].
  static const baseBackoffMs = 1000;
  static const maxBackoffMs = 60000;

  /// Recovery timer cadence for the current transport state.
  static int safetyIntervalMs({required bool connected}) =>
      connected ? safetyRefreshMs : disconnectedRefreshMs;

  /// Exponential backoff with equal jitter (factor 0.5..1.0): spreads clients, never exceeds the cap.
  static int reconnectDelayMs(int attempt, [Random? random]) {
    final exponential = min(
      maxBackoffMs,
      baseBackoffMs * pow(2, min(max(0, attempt), 6)).toInt(),
    );
    return (exponential * (0.5 + 0.5 * (random ?? Random()).nextDouble()))
        .round();
  }

  /// Delay when realtime is disabled (204) or absent (404): the cap, jittered below it.
  static int disabledRetryMs([Random? random]) =>
      (maxBackoffMs * (0.5 + 0.5 * (random ?? Random()).nextDouble())).round();
}
