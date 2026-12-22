/// Shared transport status; stage timers remain active independently of SSE.
class RealtimeStatus {
  RealtimeStatus._();
  static bool connected = false;
}
