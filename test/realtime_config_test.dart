import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/realtime_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/realtime/config.dart';
import 'package:election/realtime/state.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'support/mock_api.dart';

/// A [Random] whose next double is scripted (0 or just below 1) to expose jitter extremes.
class _Fixed implements Random {
  _Fixed(this.value);
  final double value;
  @override
  double nextDouble() => value;
  @override
  int nextInt(int max) => (value * max).floor();
  @override
  bool nextBool() => value >= 0.5;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('approved configuration', () {
    test(
      'values match the approved INTIKHAB-REALTIME-OPTIMIZATION-01 contract',
      () {
        expect(RealtimeConfig.authorizationRevalidationMs, 120000);
        expect(RealtimeConfig.maxConnectionLifetimeMs, 300000);
        expect(RealtimeConfig.heartbeatMs, 20000);
        expect(RealtimeConfig.inactivityTimeoutMs, 65000);
        expect(RealtimeConfig.safetyRefreshMs, 120000);
        expect(RealtimeConfig.voterFallbackPollMs, 15000);
        expect(RealtimeConfig.maxBackoffMs, 60000);
        // The inactivity window must tolerate lost heartbeats before declaring the stream dead.
        expect(
          RealtimeConfig.inactivityTimeoutMs,
          greaterThan(2 * RealtimeConfig.heartbeatMs),
        );
      },
    );

    test(
      'reconnection backoff doubles, is jittered and never exceeds 60 seconds',
      () {
        for (var attempt = 0; attempt < 40; attempt++) {
          final low = RealtimeConfig.reconnectDelayMs(attempt, _Fixed(0));
          final high = RealtimeConfig.reconnectDelayMs(
            attempt,
            _Fixed(0.999999),
          );
          expect(high, lessThanOrEqualTo(RealtimeConfig.maxBackoffMs));
          expect(low, lessThan(high));
          expect(low, greaterThanOrEqualTo(500));
        }
        expect(RealtimeConfig.reconnectDelayMs(0, _Fixed(0.999999)), 1000);
        expect(RealtimeConfig.reconnectDelayMs(3, _Fixed(0.999999)), 8000);
        expect(RealtimeConfig.reconnectDelayMs(6, _Fixed(0.999999)), 60000);
        expect(RealtimeConfig.reconnectDelayMs(99, _Fixed(0.999999)), 60000);
        final random = Random(7);
        final spread = {
          for (var i = 0; i < 200; i++)
            RealtimeConfig.reconnectDelayMs(5, random),
        };
        expect(spread.length, greaterThan(100));
        final disabled = RealtimeConfig.disabledRetryMs(_Fixed(0.999999));
        expect(disabled, lessThanOrEqualTo(RealtimeConfig.maxBackoffMs));
      },
    );

    test('recovery cadence: 120 s with a healthy stream, 60 s without', () {
      expect(RealtimeConfig.safetyIntervalMs(connected: true), 120000);
      expect(RealtimeConfig.safetyIntervalMs(connected: false), 60000);
    });
  });

  group('RealtimeController timers (fake clock)', () {
    late MockApiAdapter adapter;
    late Object original;
    StreamController<Uint8List>? stream;
    var streamStatus = 200;

    int count(String path) =>
        adapter.requests.where((r) => r.uri.path == path).length;

    setUp(() {
      Get.testMode = true;
      original = Api.dioClient.httpClientAdapter;
      streamStatus = 200;
      stream = null;
      adapter = MockApiAdapter((request) {
        final path = request.uri.path;
        if (path == '/api/appapi/realtime/') {
          if (streamStatus != 200) return ResponseBody.fromString('', 500);
          final controller = stream = StreamController<Uint8List>();
          controller.add(
            Uint8List.fromList(
              utf8.encode('event: realtime.ready\ndata: {}\n\n'),
            ),
          );
          return ResponseBody(
            controller.stream,
            200,
            headers: {
              'content-type': ['text/event-stream'],
            },
          );
        }
        if (path == '/api/appapi/user/') {
          return ok({'_id': 'v1', 'electionId': 'e1', 'fullName': 'Voter'});
        }
        if (path == '/api/appapi/electionsettings/') {
          return ok({'_id': 'e1', 'stages': []});
        }
        return ok([]);
      });
      Api.dioClient.httpClientAdapter = adapter;
    });

    tearDown(() {
      stream?.close();
      RealtimeStatus.connected = false;
      SessionEpoch.bump();
      Get.reset();
      Api.dioClient.httpClientAdapter = original as HttpClientAdapter;
    });

    Future<void> dispose() async {
      unawaited(stream?.close());
      await Get.deleteAll(force: true);
    }

    RealtimeController build() {
      final auth = Get.put<AuthenController>(MockAuth());
      auth.uid.value = 'uid-1';
      final user = Get.put(UserController());
      Get.put(ElectionSettingController());
      Get.put(VoterController());
      Get.put(DelegationController());
      Get.put(ElectoralProfileController());
      Get.put(VoitingController());
      Get.put(PollController());
      Get.put(NotificationController());
      user.userInfo.value = VotersModel.fromJson({
        '_id': 'v1',
        'electionId': 'e1',
        'fullName': 'Voter',
      });
      return Get.put(RealtimeController());
    }

    testWidgets(
      'healthy stream: no recovery refresh before 120 s, one after; heartbeats keep it alive',
      (tester) async {
        final realtime = build();
        await tester.pump(const Duration(seconds: 5));
        expect(realtime.state.value, RealtimeConnectionState.connected);
        expect(RealtimeStatus.connected, true);
        final initial = count('/api/appapi/polls/');
        expect(
          initial,
          greaterThan(0),
          reason: 'authoritative sync on connection',
        );
        // 20-second heartbeats for 100 s (105 s in total): no recovery refresh is due yet.
        for (var t = 0; t < 5; t++) {
          stream!.add(Uint8List.fromList(utf8.encode(': heartbeat\n\n')));
          await tester.pump(const Duration(seconds: 20));
        }
        expect(
          count('/api/appapi/polls/'),
          initial,
          reason: 'no refresh before 120 s',
        );
        expect(realtime.state.value, RealtimeConnectionState.connected);
        stream!.add(Uint8List.fromList(utf8.encode(': heartbeat\n\n')));
        await tester.pump(const Duration(seconds: 25));
        expect(
          count('/api/appapi/polls/'),
          initial + 1,
          reason: 'one safety refresh',
        );
        await dispose();
      },
    );

    testWidgets(
      'settings polling: none at 15 s while the stream is healthy, 15 s fallback otherwise',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final realtime = build();
        unawaited(Get.find<ElectionSettingController>().getElectionSettings());
        await tester.pump(const Duration(seconds: 5));
        expect(realtime.state.value, RealtimeConnectionState.connected);
        final settled = count('/api/appapi/electionsettings/');
        await tester.pump(const Duration(seconds: 100));
        expect(
          count('/api/appapi/electionsettings/'),
          settled,
          reason: 'no 15 s polling while the stream is healthy',
        );
        // Stream lost: the 15 s voter fallback takes over.
        RealtimeStatus.connected = false;
        final lost = count('/api/appapi/electionsettings/');
        await tester.pump(const Duration(seconds: 61));
        expect(
          count('/api/appapi/electionsettings/') - lost,
          greaterThanOrEqualTo(3),
          reason: 'about every 15 s',
        );
        await dispose();
      },
    );

    test('the 120 s safety value is what the controllers actually use', () {
      // The settings controller measures age with the wall clock, which a fake clock cannot advance,
      // so its connected-state threshold and the stream inactivity window are pinned at source level.
      final settings = File('lib/controllers/election_setting_controller.dart')
          .readAsStringSync();
      expect(
        settings,
        contains('>=\n                        RealtimeConfig.safetyRefreshMs'),
      );
      expect(settings, contains('Duration(seconds: 15)'));
      final realtime = File('lib/controllers/realtime_controller.dart')
          .readAsStringSync();
      expect(realtime, contains('RealtimeConfig.inactivityTimeoutMs'));
      expect(realtime, contains('RealtimeConfig.reconnectDelayMs('));
      expect(realtime, contains('RealtimeConfig.disabledRetryMs('));
      expect(realtime, isNot(contains('seconds: 65')));
      expect(realtime, isNot(contains('seconds: 60')));
      expect(realtime, isNot(contains('pow(2')));
    });

    testWidgets(
      'unavailable stream: single recovery timer runs every 60 s, reconnects stay bounded',
      (tester) async {
        streamStatus = 500;
        final realtime = build();
        await tester.pump(const Duration(seconds: 1));
        final before = count('/api/appapi/polls/');
        final attempts = count('/api/appapi/realtime/');
        await tester.pump(const Duration(seconds: 59));
        expect(count('/api/appapi/polls/'), before, reason: 'not before 60 s');
        await tester.pump(const Duration(seconds: 6));
        expect(
          count('/api/appapi/polls/'),
          before + 1,
          reason: 'one refresh per 60 s',
        );
        expect(RealtimeStatus.connected, false);
        expect(
          count('/api/appapi/realtime/'),
          greaterThan(attempts),
          reason: 'backoff retries continue',
        );
        // Five minutes of outage: far fewer reconnect attempts than a 1 s loop would make.
        await tester.pump(const Duration(minutes: 5));
        // The delays are jittered, so bound the count by the shortest ones the
        // backoff rule allows over the 366 s elapsed so far.
        var most = 0;
        for (var at = 0; at <= 366000; most++) {
          at += RealtimeConfig.reconnectDelayMs(most, _Fixed(0));
        }
        expect(count('/api/appapi/realtime/'), lessThanOrEqualTo(most));
        // Recovery: the next successful attempt resynchronizes and returns to the 120 s cadence.
        streamStatus = 200;
        await tester.pump(const Duration(seconds: 65));
        expect(realtime.state.value, RealtimeConnectionState.connected);
        await dispose();
      },
    );

    testWidgets(
      'pause tears the stream down without leaking timers; resume resynchronizes',
      (tester) async {
        final realtime = build();
        await tester.pump(const Duration(seconds: 5));
        expect(realtime.state.value, RealtimeConnectionState.connected);
        realtime.didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(realtime.state.value, RealtimeConnectionState.disconnected);
        final polls = count('/api/appapi/polls/');
        await tester.pump(const Duration(minutes: 10));
        expect(
          count('/api/appapi/polls/'),
          polls,
          reason: 'background: nothing runs',
        );
        realtime.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump(const Duration(seconds: 5));
        expect(realtime.state.value, RealtimeConnectionState.connected);
        expect(count('/api/appapi/polls/'), greaterThan(polls));
        await dispose();
      },
    );
  });
}
