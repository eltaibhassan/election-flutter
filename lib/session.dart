/// Separates requests and cached state belonging to different accounts.
class SessionEpoch {
  SessionEpoch._();
  static int value = 0;
  static void bump() => value++;
}
