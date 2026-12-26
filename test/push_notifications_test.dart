import 'dart:async';

import 'package:election/push_notifications.dart';
import 'package:election/push_registration.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> payload({
  String uid = 'account-a',
  String id = 'aaaaaaaaaaaaaaaaaaaaaaaa',
}) => {
  'pushVersion': '1',
  'uid': uid,
  'notificationId': id,
  'voterId': 'bbbbbbbbbbbbbbbbbbbbbbbb',
  'electionId': 'cccccccccccccccccccccccc',
  'route': 'notifications',
  'title': 'تنبيه',
  'body': 'رسالة تجريبية',
  'title_ar': 'انتخاب',
  'body_ar': 'مرحباً بالعالم',
  'title_en': 'Intikhab',
  'body_en': 'Hello world',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String? uid;
  late String locale;
  late bool allowed;
  late Set<String> receipts;
  late List<String> displayed;
  late List<int> cancelled;
  late PushDisplay service;
  PushDisplay build({
    Future<void> Function(PushEnvelope, String, String)? display,
  }) => PushDisplay(
    currentUid: () => uid,
    locale: () => locale,
    seen: receipts.contains,
    remember: (key) async {
      receipts.add(key);
    },
    allowed: () async => allowed,
    display:
        display ??
        (envelope, title, body) async {
          displayed.add('$title: $body');
        },
    cancel: (id) async {
      cancelled.add(id);
    },
  );
  setUp(() {
    uid = 'account-a';
    locale = 'ar';
    allowed = true;
    receipts = {};
    displayed = [];
    cancelled = [];
    service = build();
  });
  test('Arabic and English localize independently of server default', () async {
    await service.receive(payload());
    expect(displayed.single, 'انتخاب: مرحباً بالعالم');
    locale = 'en';
    await service.receive(payload(id: 'dddddddddddddddddddddddd'));
    expect(displayed.last, 'Intikhab: Hello world');
  });
  test('missing translations fall back to original content', () async {
    final data = payload()
      ..remove('title_ar')
      ..remove('body_ar');
    await service.receive(data);
    expect(displayed.single, 'تنبيه: رسالة تجريبية');
  });
  test('concurrent duplicates display once and persist a receipt', () async {
    await Future.wait(List.generate(8, (_) => service.receive(payload())));
    expect(displayed, hasLength(1));
    expect(receipts, hasLength(1));
    service = build(); // new display service using persisted receipts
    await service.receive(payload());
    expect(displayed, hasLength(1));
  });
  test('stable positive IDs differ between accounts and notifications', () {
    final a = PushEnvelope.parse(payload())!;
    expect(a.localId, greaterThan(0));
    expect(a.localId, PushEnvelope.parse(payload())!.localId);
    expect(
      a.localId,
      isNot(PushEnvelope.parse(payload(uid: 'account-b'))!.localId),
    );
    expect(
      a.localId,
      isNot(
        PushEnvelope.parse(payload(id: 'dddddddddddddddddddddddd'))!.localId,
      ),
    );
  });
  test('wrong account, logout and denied permission never display', () async {
    await service.receive(payload(uid: 'previous-account'));
    uid = null;
    await service.receive(payload());
    uid = 'account-a';
    allowed = false;
    await service.receive(payload());
    expect(displayed, isEmpty);
    expect(receipts, isEmpty);
  });
  test(
    'account switch during native display cancels the stale notification',
    () async {
      service = build(
        display: (_, title, body) async {
          uid = 'account-b';
        },
      );
      await service.receive(payload());
      expect(cancelled, [PushEnvelope.parse(payload())!.localId]);
      expect(receipts, isEmpty);
    },
  );
  test(
    'display failure does not poison the queue or unrelated operations',
    () async {
      var fail = true;
      service = build(
        display: (_, title, body) async {
          if (fail) {
            fail = false;
            throw StateError('native unavailable');
          }
          displayed.add(title);
        },
      );
      await service.receive(payload());
      await service.receive(payload());
      expect(displayed, ['انتخاب']);
    },
  );
  test(
    'malformed, legacy, unknown versions and arbitrary deep links are dropped',
    () async {
      for (final patch in [
        {'pushVersion': '2'},
        {'uid': ''},
        {'notificationId': 'invalid'},
        {'voterId': ''},
        {'electionId': ''},
        {'route': 'https://foreign.invalid'},
        {'route': '/profile'},
        {'title': ''},
        {'body': ''},
      ]) {
        await service.receive({...payload(), ...patch});
      }
      await service.receive({'title': 'legacy', 'body': 'no recipient'});
      expect(displayed, isEmpty);
    },
  );
  test('tap waits for root/profile, then opens the inbox exactly once', () {
    var ready = false;
    var opens = 0;
    final taps = PushNotifications(
      currentUid: () => uid,
      canNavigate: () => ready,
      navigate: () => opens++,
      clearTray: () async {},
    );
    taps.onTap(payload());
    expect(opens, 0);
    taps.rootReady();
    expect(opens, 0);
    ready = true;
    taps.rootReady();
    taps.onTap(payload());
    expect(opens, 1);
  });
  test('cold-start auth restoration preserves the matching initial tap', () {
    var opens = 0;
    final taps = PushNotifications(
      currentUid: () => uid,
      canNavigate: () => true,
      navigate: () => opens++,
      clearTray: () async {},
    );
    taps.onTap(payload());
    taps.endSession(preserveUid: uid);
    taps.rootReady();
    expect(opens, 1);
  });
  test('stale taps cannot navigate after account switching or logout', () {
    var opens = 0;
    final taps = PushNotifications(
      currentUid: () => uid,
      canNavigate: () => true,
      navigate: () => opens++,
      clearTray: () async {},
    );
    taps.onTap(payload());
    uid = 'account-b';
    taps.endSession(preserveUid: uid);
    taps.rootReady();
    taps.onTap(payload());
    uid = null;
    taps.onTap(payload());
    expect(opens, 0);
  });
  test(
    'denied permission skips registration and later grant recovers',
    () async {
      var permitted = false;
      var puts = 0;
      final registration = PushRegistration(
        prepare: () async => permitted,
        fetchToken: () async => 'synthetic-device',
        tokenRefreshes: () => const Stream.empty(),
        put: (_, _) async {
          puts++;
        },
        epoch: () => 1,
      );
      await registration.activate();
      expect(puts, 0);
      permitted = true;
      await registration.activate();
      expect(puts, 1);
      registration.endSession();
    },
  );
  test(
    'revoked permission removes registration and suppresses refresh',
    () async {
      var permitted = true;
      var puts = 0;
      final deleted = <String>[];
      final stream = StreamController<String>.broadcast();
      final registration = PushRegistration(
        prepare: () async => permitted,
        fetchToken: () async => 'synthetic-device',
        tokenRefreshes: () => stream.stream,
        put: (_, _) async {
          puts++;
        },
        delete: (token, _) async {
          deleted.add(token);
        },
        epoch: () => 1,
      );
      await registration.activate();
      permitted = false;
      stream.add('synthetic-refreshed');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(puts, 1);
      expect(deleted, ['synthetic-device']);
      expect(registration.isRegistered, false);
      registration.didChangeAppLifecycleState(AppLifecycleState.resumed);
      registration.endSession();
      await stream.close();
    },
  );
  Map<String, dynamic> general({
    String election = 'cccccccccccccccccccccccc',
  }) => {
    'pushVersion': '1',
    'type': 'general',
    'route': 'notifications',
    'notificationId': 'eeeeeeeeeeeeeeeeeeeeeeee',
    'electionId': election,
    'title': 'إعلان',
    'body': 'للجميع',
    'title_en': 'Notice',
    'body_en': 'For everyone',
  };

  test('a general notice displays signed out and signed in, once', () async {
    uid = null;
    await service.receive(general());
    uid = 'account-a';
    await service.receive(general());
    expect(displayed, ['إعلان: للجميع']);
    expect(receipts, ['general:eeeeeeeeeeeeeeeeeeeeeeee']);
    expect(cancelled, isEmpty);
  });

  group('general and generic taps', () {
    late int inbox;
    late List<String> public;
    late String? election;
    late PushNotifications taps;
    setUp(() {
      inbox = 0;
      public = [];
      election = 'cccccccccccccccccccccccc';
      taps = PushNotifications(
        currentUid: () => uid,
        canNavigate: () => true,
        navigate: () => inbox++,
        canNavigatePublic: () => true,
        navigatePublic: (title, body) => public.add('$title: $body'),
        electionId: () => election,
        locale: () => 'en',
        clearTray: () async {},
      );
    });
    test('signed out: waits for the splash, then shows the text itself', () {
      uid = null;
      taps.onTap(general());
      taps.endSession();
      expect(public, isEmpty);
      taps.launchFinished();
      expect(public, ['Notice: For everyone']);
      expect(inbox, 0);
    });
    test('signed in: the inbox, or the text for another election', () {
      taps.rootReady();
      taps.onTap(general());
      expect((inbox, public.length), (1, 0));
      election = 'ffffffffffffffffffffffff';
      taps.endSession(preserveUid: uid);
      taps.rootReady();
      taps.onTap(general());
      expect((inbox, public.length), (1, 1));
    });
    test('a generic private alert opens only a signed-in inbox', () {
      final alert = <String, dynamic>{
        'type': 'private',
        'route': 'notifications',
        'notificationId': 'aaaaaaaaaaaaaaaaaaaaaaaa',
      };
      uid = null;
      taps.onTap(alert);
      taps.launchFinished();
      expect((inbox, public.length), (0, 0));
      uid = 'account-a';
      taps.rootReady();
      taps.onTap(alert);
      expect(inbox, 1);
    });
  });

  group('election stage notices', () {
    Map<String, dynamic> stage({String start = '1000'}) => {
      'pushVersion': '1',
      'type': 'ELECTION_STAGE_STARTED',
      'route': 'election',
      'electionId': 'cccccccccccccccccccccccc',
      'stage': 'Voting',
      'stageStartDate': start,
      'title': 'بدء مرحلة انتخابية جديدة',
      'body': 'بدأت مرحلة عملية التصويت',
    };
    late List<String> opened;
    late bool ready;
    late String electionId;
    PushNotifications taps() => PushNotifications(
      currentUid: () => uid,
      canNavigate: () => ready,
      navigate: () => opened.add('inbox'),
      canNavigatePublic: () => true,
      navigatePublic: (_, _) => opened.add('public'),
      electionId: () => electionId,
      navigateElection: () => opened.add('election'),
      locale: () => 'ar',
      clearTray: () async {},
    );
    setUp(() {
      opened = [];
      ready = true;
      electionId = 'cccccccccccccccccccccccc';
    });

    test('is displayed once per stage start, whatever the account', () async {
      await service.receive(stage());
      await service.receive(stage());
      await service.receive(stage(start: '2000'));
      expect(displayed, hasLength(2));
      expect(
        displayed.first,
        'بدء مرحلة انتخابية جديدة: بدأت مرحلة عملية التصويت',
      );
    });

    test('rejects an incomplete or re-routed payload', () {
      expect(PushEnvelope.parse(stage()), isNotNull);
      for (final broken in [
        stage()..remove('electionId'),
        stage()..remove('stage'),
        stage()..['route'] = 'notifications',
        stage()..['pushVersion'] = '2',
      ]) {
        expect(PushEnvelope.parse(broken), isNull);
      }
    });

    test('a tap opens the election screen once the root is ready', () {
      final push = taps()..onTap(stage());
      expect(opened, isEmpty);
      push.rootReady();
      push.onTap(stage());
      expect(opened, ['election']);
    });

    test('never opens anything for a signed-out user', () {
      uid = null;
      ready = false;
      final push = taps()..onTap(stage());
      push.launchFinished();
      expect(opened, isEmpty);
    });

    test('survives cold-start session restoration', () {
      final push = taps()..onTap(stage());
      push.endSession(preserveUid: uid);
      push.rootReady();
      expect(opened, ['election']);
    });

    test('opens nothing for another election', () {
      electionId = 'dddddddddddddddddddddddd';
      final push = taps()..rootReady();
      push.onTap(stage());
      expect(opened, isEmpty);
    });
  });
}
