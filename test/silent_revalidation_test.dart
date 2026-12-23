import 'dart:async';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/advertise_controller.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/state/snapshot_refresh.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/refresh_notice.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'support/mock_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockApiAdapter adapter;
  final owned = <SnapshotRefresh>[];
  setUp(() {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    debugSnackOverride = (_, {required success}) {};
    adapter = MockApiAdapter((_) => ok([]));
    Api.dioClient.httpClientAdapter = adapter;
  });
  tearDown(() async {
    for (final state in owned) {
      state.reset();
    }
    owned.clear();
    SessionEpoch.bump();
    Get.reset();
    debugSnackOverride = null;
  });

  test('initial loading, successful empty data, silent refresh and restriction differ', () {
    final state = SnapshotRefresh();
    owned.add(state);
    state.begin();
    expect(state.loading.value, isTrue);
    state.succeed();
    state.finish();
    state.begin();
    expect(state.loading.value, isFalse);
    expect(state.refreshing.value, isTrue);
    expect(state.fail(ApiException('NETWORK_ERROR', status: 503)), isTrue);
    expect(state.error.value, isNull);
    expect(state.backgroundError.value, isNotNull);
    expect(state.fail(ApiException('FORBIDDEN', status: 403)), isFalse);
    expect(state.error.value, 'FORBIDDEN');
    expect(state.loaded, isFalse);
    state.reset();
    state.begin();
    expect(state.loading.value, isTrue);
  });
  for (final feature in [
    'advertisements',
    'application settings',
    'election settings',
    'profile',
    'delegations',
    'voters',
    'polls',
    'results',
  ]) {
    test(
      '$feature uses initial loading once and retains its real snapshot during failure',
      () async {
        late SnapshotRefresh state;
        late Future<void> Function() load;
        late Object? Function() snapshot;
        late bool Function() loading;
        late void Function() close;
        Object? payload = <String, dynamic>{'_id': 'same-context'};
        switch (feature) {
          case 'advertisements':
            final c = AdvertiseController();
            state = c.fetchState;
            payload = [];
            load = () async {
              await c.getAdvertise();
            };
            snapshot = () => c.advertises;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'application settings':
            final c = AppSettingController();
            state = c.fetchState;
            load = () async {
              await c.getAppSettings();
            };
            snapshot = () => c.appSetting;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'election settings':
            final c = ElectionSettingController();
            state = c.fetchState;
            load = () async {
              await c.getElectionSettings();
            };
            snapshot = () => c.electionSettings;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'profile':
            final c = UserController();
            state = c.fetchState;
            load = () => c.getUserProfile(force: true);
            snapshot = () => c.userInfo.value;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'delegations':
            final c = DelegationController();
            state = c.fetchState;
            payload = {'latest': null, 'asProxy': [], 'snapshot': {}};
            load = () async {
              await c.fetch();
            };
            snapshot = () => c.data.value;
            loading = () => c.isLoading.value;
            close = c.onClose;
          case 'polls':
            final c = PollController();
            state = c.fetchState;
            load = () async {
              await c.getActivePoll();
            };
            snapshot = () => c.polls;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'results':
            final c = VoitingController();
            state = c.fetchState;
            payload = [];
            load = () async {
              await c.getVoting();
            };
            snapshot = () => c.results;
            loading = () => c.isLoading;
            close = c.onClose;
          case 'voters':
            final c = VoterController();
            state = c.fetchState;
            payload = [];
            load = () async {
              await c.getVoters();
            };
            snapshot = () => c.voters;
            loading = () => c.isLoading;
            close = c.onClose;
        }
        owned.add(state);
        try {
          final first = Completer<ResponseBody>();
          adapter.respond = (_) => first.future;
          final initial = load();
          await Future<void>.delayed(Duration.zero);
          expect(loading(), isTrue);
          first.complete(ok(payload));
          await initial;
          expect(state.loaded, isTrue);
          final original = snapshot();
          final gate = Completer<ResponseBody>();
          adapter.respond = (_) => gate.future;
          final background = load();
          await Future<void>.delayed(Duration.zero);
          expect(loading(), isFalse);
          expect(snapshot(), same(original));
          gate.complete(
            denied(503, 'SERVICE_UNAVAILABLE', 'SERVICE_UNAVAILABLE'),
          );
          await background;
          expect(snapshot(), same(original));
          expect(state.backgroundError.value, isNotNull);
          expect(loading(), isFalse);
        } finally {
          close();
        }
      },
    );
  }

  test('same-context reads coalesce and concurrent events reserve one trailing read', () async {
    final requests = ReadRequests();
    var count = 0;
    final firstGate = Completer<bool>();
    final secondGate = Completer<bool>();
    Future<bool> load() {
      count++;
      return count == 1 ? firstGate.future : secondGate.future;
    }

    final first = requests.run('account:election:query', load);
    final joined = requests.run('account:election:query', load);
    final trailingA = requests.run('account:election:query', load, fresh: true);
    final trailingB = requests.run('account:election:query', load, fresh: true);
    expect(count, 1);
    firstGate.complete(true);
    await first;
    await joined;
    await Future<void>.delayed(Duration.zero);
    expect(count, 2);
    secondGate.complete(true);
    expect(await trailingA, isTrue);
    expect(await trailingB, isTrue);
    expect(count, 2);
  });
  test('reset invalidates a reserved obsolete-context trailing read', () async {
    final requests = ReadRequests();
    final gate = Completer<bool>();
    var count = 0;
    Future<bool> load() {
      count++;
      return gate.future;
    }

    final old = requests.run('account-a', load);
    final trailing = requests.run('account-a', load, fresh: true);
    requests.reset();
    gate.complete(true);
    await old;
    expect(await trailing, isFalse);
    expect(count, 1);
  });
  test('notification snapshot remains while a real Dio refresh waits/fails, then updates or empties', () async {
    final controller = Get.put(NotificationController());
    owned.add(controller.fetchState);
    adapter.respond = (_) => ok([
      {
        '_id': 'old',
        'title': 'Visible old',
        'createdAt': '2026-12-23T00:00:00Z',
      },
    ]);
    expect(await controller.getNotifications(), isTrue);
    final before = controller.notifications;
    final gate = Completer<ResponseBody>();
    adapter.respond = (_) => gate.future;
    final request = controller.getNotifications();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isLoading, isFalse);
    expect(controller.isRefreshing, isTrue);
    expect(controller.notifications, same(before));
    gate.complete(denied(503, 'SERVICE_UNAVAILABLE', 'SERVICE_UNAVAILABLE'));
    expect(await request, isFalse);
    expect(controller.notifications, same(before));
    expect(controller.errorKey.value, isNull);
    expect(controller.fetchState.backgroundError.value, isNotNull);
    adapter.respond = (_) => ok([
      {
        '_id': 'new',
        'title': 'New visible',
        'createdAt': '2026-12-23T00:00:00Z',
      },
    ]);
    expect(await controller.getNotifications(), isTrue);
    expect(controller.notifications?.data.single.title, 'New visible');
    adapter.respond = (_) => ok([]);
    await controller.getNotifications();
    expect(controller.notifications?.data, isEmpty);
  });
  test('notifications/results discard authoritative denials and results query changes hide old context immediately', () async {
    final notifications = Get.put(NotificationController());
    final results = Get.put(VoitingController());
    owned.addAll([notifications.fetchState, results.fetchState]);
    adapter.respond = (_) => ok([]);
    await notifications.getNotifications();
    await results.getVoting();
    adapter.respond = (_) => denied(403, 'FORBIDDEN', 'FORBIDDEN');
    await notifications.getNotifications();
    expect(notifications.notifications, isNull);
    final gate = Completer<ResponseBody>();
    adapter.respond = (_) => gate.future;
    final request = results.getVoting(query: {'q': 'different'});
    expect(results.results, isNull);
    expect(results.isLoading, isTrue);
    gate.complete(ok([]));
    await request;
    expect(results.results?.data, isEmpty);
  });
  test(
    'an older poll read cannot overwrite a newly accepted poll answer',
    () async {
      final polls = Get.put(PollController());
      owned.add(polls.fetchState);
      final poll = {
        '_id': 'poll',
        'title': 'Question',
        'questions': [],
        'hasParticipated': false,
      };
      adapter.respond = (_) => ok(poll);
      await polls.getActivePoll();
      final gate = Completer<ResponseBody>();
      adapter.respond = (request) =>
          request.method == 'POST' ? ok({'saved': true}) : gate.future;
      final old = polls.getActivePoll();
      await Future<void>.delayed(Duration.zero);
      expect(await polls.submitPoll({'pollId': 'poll', 'answers': []}), isTrue);
      gate.complete(ok(poll));
      await old;
      expect(polls.hasParticipated, isTrue);
      expect(polls.isLoading, isFalse);
      expect(polls.isRefreshing, isFalse);
    },
  );
  testWidgets(
    'a persistent stale notice never disposes a scrolled list or dirty form',
    (tester) async {
      final state = SnapshotRefresh();
      owned.add(state);
      state.succeed();
      final scroll = ScrollController();
      final input = TextEditingController(text: 'unsent');
      final child = Scaffold(
        body: ListView(
          controller: scroll,
          children: [
            TextField(controller: input),
            ...List.generate(
              80,
              (i) => SizedBox(height: 48, child: Text('item $i')),
            ),
          ],
        ),
      );
      await tester.pumpWidget(MaterialApp(home: RefreshNotice(child: child)));
      scroll.jumpTo(300);
      await tester.pump();
      final position = scroll.position;
      state.begin();
      await tester.pump();
      expect(scroll.position, same(position));
      expect(scroll.offset, 300);
      expect(input.text, 'unsent');
      state.fail(ApiException('NETWORK_ERROR', status: 503));
      state.finish();
      await tester.pump();
      expect(find.text('refresh_stale'), findsOneWidget);
      expect(scroll.position, same(position));
      expect(input.text, 'unsent');
      state.succeed();
      await tester.pump();
      expect(find.text('refresh_stale'), findsNothing);
      expect(scroll.position, same(position));
      expect(input.text, 'unsent');
      await tester.pumpWidget(const SizedBox());
      scroll.dispose();
      input.dispose();
    },
  );
}
