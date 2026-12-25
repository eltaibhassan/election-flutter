import 'dart:async';

import 'package:election/push_topic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String? token;
  late bool signedIn;
  late bool offline;
  late List<String> calls;
  late Map<String, Object?> stored;
  late StreamController<String> refreshes;
  late BroadcastSubscription service;

  BroadcastSubscription build() => BroadcastSubscription(
    fetchToken: () async => token,
    subscribe: (topic) async {
      if (offline) throw StateError('offline');
      calls.add('subscribe $topic $token');
    },
    deleteToken: () async {
      if (offline) throw StateError('offline');
      calls.add('delete $token');
      token = '$token-next';
    },
    tokenRefreshes: () => refreshes.stream,
    read: (key) => stored[key],
    write: (key, value) async {
      stored[key] = value;
    },
    signedIn: () => signedIn,
    retryDelays: const [Duration(milliseconds: 1)],
  );

  setUp(() {
    token = 'token-1';
    signedIn = false;
    offline = false;
    calls = [];
    stored = {};
    refreshes = StreamController<String>.broadcast();
    service = build();
  });
  tearDown(() async {
    await service.dispose();
    await refreshes.close();
  });
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test('subscribes without a signed-in account, once per token', () async {
    await service.start();
    await service.start();
    await service.ensure();
    expect(calls, ['subscribe intikhab_all_users token-1']);
    // A later launch of the same installation asks nothing.
    await service.dispose();
    service = build();
    await service.start();
    expect(calls, hasLength(1));
  });

  test('a refreshed token is subscribed again', () async {
    await service.start();
    token = 'token-2';
    refreshes.add(token!);
    await settle();
    expect(calls.last, 'subscribe intikhab_all_users token-2');
  });

  test('no token yet (APNs pending) recovers on retry', () async {
    token = null;
    await service.start();
    expect(calls, isEmpty);
    token = 'token-1';
    await settle();
    expect(calls, ['subscribe intikhab_all_users token-1']);
  });

  test('a failed subscription is not recorded and is retried', () async {
    offline = true;
    await service.start();
    expect(stored[BroadcastSubscription.subscribedKey], isNull);
    offline = false;
    await settle();
    expect(calls, ['subscribe intikhab_all_users token-1']);
  });

  test('logout subscribes the replacement token', () async {
    await service.start();
    token = 'token-2';
    await service.afterLogout(tokenDeleted: true);
    expect(calls.last, 'subscribe intikhab_all_users token-2');
  });

  test('an offline logout replaces the old token later', () async {
    await service.start();
    offline = true;
    await service.afterLogout(tokenDeleted: false);
    expect(stored[BroadcastSubscription.resetKey], true);
    offline = false;
    await service.ensure(); // e.g. resume or next launch
    expect(calls.sublist(1), [
      'delete token-1',
      'subscribe intikhab_all_users token-1-next',
    ]);
    expect(stored[BroadcastSubscription.resetKey], isNull);
  });

  test('a new sign-in keeps its token instead of deleting it', () async {
    stored[BroadcastSubscription.resetKey] = true;
    signedIn = true;
    await service.start();
    expect(calls, ['subscribe intikhab_all_users token-1']);
    expect(stored[BroadcastSubscription.resetKey], isNull);
  });
}
