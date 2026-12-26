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
    unsubscribe: (topic) async {
      if (offline) throw StateError('offline');
      calls.add('unsubscribe $topic $token');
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

  group('election topic', () {
    const a = 'aaaaaaaaaaaaaaaaaaaaaaaa';
    const b = 'bbbbbbbbbbbbbbbbbbbbbbbb';
    Iterable<String> elections() =>
        calls.where((call) => call.contains('intikhab_election_'));
    setUp(() => signedIn = true);

    test(
      'subscribes the voter\'s election once, also across launches',
      () async {
        await service.start();
        await service.followElection(a);
        await service.followElection(a);
        await service.ensure();
        await service.dispose();
        service = build();
        await service.start(); // profile not loaded yet: nothing changes
        await service.followElection(a);
        expect(elections(), ['subscribe intikhab_election_$a token-1']);
      },
    );

    test('an election known before start is subscribed by start', () async {
      await service.followElection(a);
      expect(calls, isEmpty);
      await service.start();
      expect(elections(), ['subscribe intikhab_election_$a token-1']);
    });

    test('a signed-out installation follows no election', () async {
      signedIn = false;
      await service.start();
      await service.followElection(a);
      expect(elections(), isEmpty);
    });

    test('another election replaces the previous one', () async {
      await service.start();
      await service.followElection(a);
      await service.followElection(b);
      expect(elections().skip(1), [
        'unsubscribe intikhab_election_$a token-1',
        'subscribe intikhab_election_$b token-1',
      ]);
    });

    test('a refreshed token is subscribed again', () async {
      await service.start();
      await service.followElection(a);
      token = 'token-2';
      await service.ensure();
      expect(elections().last, 'subscribe intikhab_election_$a token-2');
    });

    test('logout drops it with the token', () async {
      await service.start();
      await service.followElection(a);
      signedIn = false;
      token = 'token-2';
      await service.afterLogout(tokenDeleted: true);
      expect(stored[BroadcastSubscription.electionKey], isNull);
      expect(elections(), hasLength(1));
    });

    test('an offline logout removes it later', () async {
      await service.start();
      await service.followElection(a);
      signedIn = false;
      offline = true;
      await service.afterLogout(tokenDeleted: false);
      offline = false;
      await service.ensure();
      expect(stored[BroadcastSubscription.electionKey], isNull);
      expect(calls, contains('delete token-1'));
    });

    test('a session ended elsewhere replaces the token', () async {
      await service.start();
      await service.followElection(a);
      signedIn = false;
      await service.signedOut();
      expect(calls, contains('delete token-1'));
      expect(stored[BroadcastSubscription.electionKey], isNull);
      // Only the general topic is subscribed again, on the new token.
      expect(elections(), hasLength(1));
      expect(calls.last, startsWith('subscribe intikhab_all_users '));
    });

    test('an invalid election id subscribes nothing', () async {
      await service.start();
      await service.followElection('');
      await service.followElection('all users');
      expect(elections(), isEmpty);
    });
  });
}
