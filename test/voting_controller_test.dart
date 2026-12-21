import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _FakeAuth extends AuthenController {
  int forcedRefreshes = 0;

  @override
  void onReady() {}

  @override
  bool get isLoggedIn => true;

  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async {
    if (forceRefresh) forcedRefreshes++;
    return forceRefresh ? 'fresh-token' : 'stale-token';
  }
}

typedef _Handler = FutureOr<ResponseBody> Function(
  RequestOptions options,
  int callIndex,
);

/// Routes requests by "METHOD path" and records every call.
class _FakeAdapter implements HttpClientAdapter {
  final Map<String, _Handler> routes = {};
  final List<String> calls = [];
  final List<String?> authHeaders = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    authHeaders.add(options.headers['Authorization'] as String?);
    final handler = routes[key];
    if (handler == null) throw StateError('unexpected request $key');
    final n = calls.where((c) => c == key).length;
    return handler(options, n);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, dynamic> _user(String voteStatus) => {
  'ok': true,
  'data': {
    '_id': '6b24d6065f6281b7e7ee31cd',
    'fullName': 'Test Voter',
    'voteStatus': voteStatus,
    'attendedStatus': 'Attended',
  },
  'error': null,
  'meta': null,
};

Map<String, dynamic> _err(String code, String message) => {
  'ok': false,
  'data': null,
  'error': {'code': code, 'message': message},
  'meta': null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAdapter adapter;
  late _FakeAuth auth;
  late VoterController voters;
  late List<String> snacks;
  const vote = {
    'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
  };

  setUp(() {
    Get.reset();
    snacks = [];
    debugSnackOverride = (desc, {required bool success}) =>
        snacks.add('${success ? 'ok' : 'err'}:$desc');
    adapter = _FakeAdapter();
    Api.dioClient.httpClientAdapter = adapter;
    auth = _FakeAuth();
    Get.put<AuthenController>(auth);
    Get.put(UserController());
    Get.put(ElectionSettingController());
    Get.put(VoitingController());
    voters = Get.put(VoterController());
    UserController.instance.userInfo.value = VotersModel.fromJson(
      _user('NotVoted')['data'] as Map<String, dynamic>,
    );
  });

  tearDown(() {
    debugSnackOverride = null;
    Get.reset();
  });

  test('a double tap sends exactly one ballot', () async {
    final gate = Completer<void>();
    adapter.routes['POST /api/appapi/voting/'] = (o, n) async {
      await gate.future;
      return _json(201, {
        'ok': true,
        'data': {'_id': 'ballot'},
        'error': null,
        'meta': null,
      });
    };
    adapter.routes['GET /api/appapi/user/'] = (o, n) =>
        _json(200, _user('Voted'));

    final first = voters.submitVoting(data: vote);
    final second = voters.submitVoting(data: vote);
    gate.complete();

    expect(await second, VoteSubmitOutcome.ignored);
    expect(await first, VoteSubmitOutcome.recorded);
    expect(adapter.calls.where((c) => c.startsWith('POST')).length, 1);
    expect(
      UserController.instance.userInfo.value?.voteStatus,
      VoteStatus.voted,
    );
    expect(voters.selectedVoters, isEmpty);
  });

  test(
    'a lost response is verified against the server, never retried',
    () async {
      adapter.routes['POST /api/appapi/voting/'] = (o, n) => throw DioException(
        requestOptions: o,
        type: DioExceptionType.receiveTimeout,
      );
      // The ballot was in fact committed before the connection dropped.
      adapter.routes['GET /api/appapi/user/'] = (o, n) =>
          _json(200, _user('Voted'));

      final outcome = await voters.submitVoting(data: vote);

      expect(outcome, VoteSubmitOutcome.recorded);
      expect(adapter.calls.where((c) => c.startsWith('POST')).length, 1);
      expect(adapter.calls, contains('GET /api/appapi/user/'));
      expect(snacks.last, 'ok:${'vote_submitted_successfully'.tr}');
    },
  );

  test('an unconfirmable outcome is reported as unknown', () async {
    adapter.routes['POST /api/appapi/voting/'] = (o, n) => throw DioException(
      requestOptions: o,
      type: DioExceptionType.connectionError,
    );
    adapter.routes['GET /api/appapi/user/'] = (o, n) => throw DioException(
      requestOptions: o,
      type: DioExceptionType.connectionError,
    );

    final outcome = await voters.submitVoting(data: vote);

    expect(outcome, VoteSubmitOutcome.unknown);
    expect(snacks.last, 'err:${'vote_status_unknown'.tr}');
    expect(voters.voteOutcomeUnknown.value, isTrue);
    expect(await voters.submitVoting(data: vote), VoteSubmitOutcome.unknown);
    expect(adapter.calls.where((c) => c.startsWith('POST')).length, 1);
    // The cached profile survives a transient failure.
    expect(UserController.instance.userInfo.value, isNotNull);
  });

  test(
    'a confirmed receipt locks voting even if profile refresh fails',
    () async {
      adapter.routes['POST /api/appapi/voting/'] = (o, n) => _json(201, {
        'ok': true,
        'data': {'_id': 'ballot'},
      });
      adapter.routes['GET /api/appapi/user/'] = (o, n) =>
          _json(503, _err('SERVICE_UNAVAILABLE', 'Unavailable'));
      expect(await voters.submitVoting(data: vote), VoteSubmitOutcome.recorded);
      expect(
        UserController.instance.userInfo.value!.voteStatus,
        VoteStatus.voted,
      );
      expect(
        await voters.submitVoting(data: vote),
        VoteSubmitOutcome.alreadyVoted,
      );
      expect(adapter.calls.where((c) => c.startsWith('POST')).length, 1);
    },
  );

  test(
    'confirmation uses profile CV and does not require a photograph',
    () async {
      adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) =>
          _json(200, {
            'ok': true,
            'data': {'cvRequired': true, 'stages': []},
          });
      await ElectionSettingController.instance.getElectionSettings();
      final user = UserController.instance.userInfo.value!;
      UserController.instance.userInfo.value = user.copyWith(
        cv: '/api/storage/cv.pdf',
        photoURL: '',
      );
      adapter.routes['PATCH /api/appapi/voters/'] = (o, n) {
        expect(o.data, {'_id': user.id, 'vCandidateStatus': 'Confirmed'});
        return _json(200, {
          'ok': true,
          'data': {'_id': user.id},
        });
      };
      adapter.routes['GET /api/appapi/voters/'] = (o, n) =>
          _json(200, {'ok': true, 'data': []});
      adapter.routes['GET /api/appapi/user/'] = (o, n) =>
          _json(200, _user('NotVoted'));
      await voters.confirmCandidacy(voterId: user.id);
      expect(adapter.calls.where((c) => c.startsWith('PATCH')), hasLength(1));
    },
  );

  test(
    'confirmation without a required CV is blocked before dispatch',
    () async {
      adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) =>
          _json(200, {
            'ok': true,
            'data': {'cvRequired': true, 'stages': []},
          });
      await ElectionSettingController.instance.getElectionSettings();
      await voters.confirmCandidacy(
        voterId: UserController.instance.userInfo.value!.id,
      );
      expect(adapter.calls.where((c) => c.startsWith('PATCH')), isEmpty);
      expect(snacks.last, 'err:${'cv_required'.tr}');
    },
  );

  test('a backend duplicate rejection refreshes the voted state', () async {
    adapter.routes['POST /api/appapi/voting/'] = (o, n) =>
        _json(400, _err('ALREADY_VOTED', 'you_have_already_voted'));
    adapter.routes['GET /api/appapi/user/'] = (o, n) =>
        _json(200, _user('Voted'));

    final outcome = await voters.submitVoting(data: vote);

    expect(outcome, VoteSubmitOutcome.alreadyVoted);
    expect(
      UserController.instance.userInfo.value?.voteStatus,
      VoteStatus.voted,
    );
    expect(snacks.last, 'err:${'ALREADY_VOTED'.tr}');
  });

  test('a voter already marked as voted does not hit the network', () async {
    UserController.instance.userInfo.value = VotersModel.fromJson(
      _user('Voted')['data'] as Map<String, dynamic>,
    );
    final outcome = await voters.submitVoting(data: vote);
    expect(outcome, VoteSubmitOutcome.alreadyVoted);
    expect(adapter.calls, isEmpty);
  });

  test('a stage denial is shown with its specific message', () async {
    adapter.routes['POST /api/appapi/voting/'] = (o, n) =>
        _json(403, _err('VOTING_CLOSED', 'voting_closed'));
    final outcome = await voters.submitVoting(data: vote);
    expect(outcome, VoteSubmitOutcome.rejected);
    expect(snacks.last, 'err:${'VOTING_CLOSED'.tr}');
  });

  test('a 401 is retried once with a force-refreshed token', () async {
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) => n == 1
        ? _json(401, _err('UNAUTHORIZED', 'unauthorized'))
        : _json(200, {
            'ok': true,
            'data': {'voteCount': 2, 'stages': []},
            'error': null,
            'meta': null,
          });

    final ok = await ElectionSettingController.instance.getElectionSettings();

    expect(ok, isTrue);
    expect(auth.forcedRefreshes, 1);
    expect(adapter.authHeaders, ['Bearer stale-token', 'Bearer fresh-token']);
  });

  test('profile loads are de-duplicated (backend allows 5/min)', () async {
    final gate = Completer<void>();
    adapter.routes['GET /api/appapi/user/'] = (o, n) async {
      await gate.future;
      return _json(200, _user('NotVoted'));
    };
    UserController.instance.userInfo.value = null;
    final a = UserController.instance.getUserProfile();
    final b = UserController.instance.getUserProfile();
    gate.complete();
    await Future.wait([a, b]);
    await UserController.instance.getUserProfile(); // fresh: served cached
    expect(adapter.calls.where((c) => c == 'GET /api/appapi/user/').length, 1);
  });

  test('a 429 keeps the signed-in profile instead of logging out', () async {
    adapter.routes['GET /api/appapi/user/'] = (o, n) =>
        _json(429, _err('RATE_LIMIT', 'Too Many Requests'));
    await UserController.instance.getUserProfile(force: true);
    expect(UserController.instance.userInfo.value, isNotNull);
  });

  test(
    'a response for the previous account is discarded after logout',
    () async {
      final gate = Completer<void>();
      adapter.routes['GET /api/appapi/user/'] = (o, n) async {
        await gate.future;
        return _json(200, _user('Voted')); // previous account's profile
      };
      UserController.instance.userInfo.value = null;
      final pending = UserController.instance.getUserProfile();
      // Logout happens while the request is in flight.
      SessionEpoch.bump();
      UserController.instance.resetSession();
      gate.complete();
      await pending;
      expect(UserController.instance.userInfo.value, isNull);
    },
  );

  test('stage access refreshes attendance independently of the cached voting profile', () async {
    final settings = ElectionSettingController.instance;
    var attendance = 'NotAttended';
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) => _json(200, {
      'ok': true,
      'data': {
        'stages': [],
        'stageAccess': {
          'stage': {
            'name': 'CandidateNominations',
            'enabled': true,
            'startDate': 0,
            'endDate': 9999999999999,
            'attendRequired': true,
          },
          'attendedStatus': attendance,
          'checkedAt': 1,
        },
      },
    });
    expect(await settings.getElectionSettings(), isTrue);
    expect(settings.currentStage?.name, 'CandidateNominations');
    expect(settings.attendanceBlocked, isTrue);
    expect(
      UserController.instance.userInfo.value?.attendedStatus,
      AttendedStatus.attended,
    );
    attendance = 'Attended';
    expect(await settings.getElectionSettings(), isTrue);
    expect(settings.attendanceBlocked, isFalse);
    expect(
      UserController.instance.userInfo.value?.voteStatus,
      VoteStatus.notVoted,
    );
  });

  test('an API attendance denial immediately hides cached content and cannot be undone by an earlier response', () async {
    final settings = ElectionSettingController.instance;
    final gate = Completer<void>();
    final started = Completer<void>();
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) async {
      started.complete();
      await gate.future;
      return _json(200, {
        'ok': true,
        'data': {
          'stageAccess': {
            'stage': {
              'name': 'CandidateNominations',
              'enabled': true,
              'startDate': 0,
              'endDate': 9999999999999,
              'attendRequired': true,
            },
            'attendedStatus': 'Attended',
            'checkedAt': 1,
          },
        },
      });
    };
    final pending = settings.getElectionSettings();
    await started.future;
    adapter.routes['GET /api/appapi/voters/'] = (o, n) =>
        _json(403, _err('ATTENDANCE_REQUIRED', 'attend_required'));
    expect(await voters.getVoters(), isFalse);
    expect(settings.attendanceBlocked, isTrue);
    expect(voters.voters, isNull);
    gate.complete();
    expect(await pending, isFalse);
    expect(settings.attendanceBlocked, isTrue);
    settings.resetSession();
    expect(settings.attendanceDenied.value, isFalse);
  });

  test('an attendance denial from a previous account cannot block the current account', () async {
    final settings = ElectionSettingController.instance;
    final gate = Completer<void>();
    final started = Completer<void>();
    adapter.routes['GET /api/appapi/voters/'] = (o, n) async {
      started.complete();
      await gate.future;
      return _json(403, _err('ATTENDANCE_REQUIRED', 'attend_required'));
    };
    final pending = voters.getVoters();
    await started.future;
    SessionEpoch.bump();
    settings.resetSession();
    gate.complete();
    await pending;
    expect(settings.attendanceDenied.value, isFalse);
    expect(
      UserController.instance.userInfo.value?.attendedStatus,
      AttendedStatus.attended,
    );
  });

  test('switching accounts can load fresh settings while an old settings request is pending', () async {
    final settings = ElectionSettingController.instance;
    final gate = Completer<void>();
    final started = Completer<void>();
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) async {
      if (n == 1) {
        started.complete();
        await gate.future;
      }
      return _json(200, {
        'ok': true,
        'data': {
          'stageAccess': {
            'stage': {
              'name': 'CandidateNominations',
              'enabled': true,
              'startDate': 0,
              'endDate': 9999999999999,
              'attendRequired': true,
            },
            'attendedStatus': n == 1 ? 'NotAttended' : 'Attended',
            'checkedAt': n,
          },
        },
      });
    };
    final oldRequest = settings.getElectionSettings();
    await started.future;
    SessionEpoch.bump();
    settings.resetSession();
    expect(await settings.getElectionSettings(), isTrue);
    gate.complete();
    expect(await oldRequest, isFalse);
    expect(settings.currentAttendance, AttendedStatus.attended);
    expect(settings.attendanceBlocked, isFalse);
  });

  test('a forced reload does not reuse a request started earlier', () async {
    final gate = Completer<void>();
    adapter.routes['GET /api/appapi/user/'] = (o, n) async {
      if (n == 1) {
        await gate.future;
        return _json(200, _user('NotVoted')); // started before the vote
      }
      return _json(200, _user('Voted'));
    };
    UserController.instance.userInfo.value = null;
    final early = UserController.instance.getUserProfile();
    final forced = UserController.instance.getUserProfile(force: true);
    gate.complete();
    await Future.wait([early, forced]);
    expect(
      UserController.instance.userInfo.value?.voteStatus,
      VoteStatus.voted,
    );
  });

  test('refresh skips the voter list while attendance is required', () async {
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) => _json(200, {
      'ok': true,
      'data': {
        'stageAccess': {
          'stage': {
            'name': 'CandidateNominations',
            'enabled': true,
            'startDate': 0,
            'endDate': 9999999999999,
            'attendRequired': true,
          },
          'attendedStatus': 'NotAttended',
          'checkedAt': 1,
        },
      },
    });
    adapter.routes['GET /api/appapi/user/'] = (o, n) =>
        _json(200, _user('NotVoted'));
    adapter.routes['GET /api/appapi/voters/'] = (o, n) =>
        _json(403, _err('NO_ACTIVE_STAGE', 'Stage not found'));

    expect(await voters.refreshApp(), isTrue);
    expect(adapter.calls.where((c) => c == 'GET /api/appapi/voters/'), isEmpty);
    expect(snacks, isEmpty);
    expect(ElectionSettingController.instance.attendanceBlocked, isTrue);
  });

  test('refresh skips the voter list when no stage is active', () async {
    adapter.routes['GET /api/appapi/electionsettings/'] = (o, n) => _json(200, {
      'ok': true,
      'data': {
        'stageAccess': {
          'stage': null,
          'attendedStatus': 'Attended',
          'checkedAt': 1,
        },
      },
    });
    adapter.routes['GET /api/appapi/user/'] = (o, n) =>
        _json(200, _user('NotVoted'));
    adapter.routes['GET /api/appapi/voters/'] = (o, n) =>
        _json(403, _err('NO_ACTIVE_STAGE', 'Stage not found'));

    expect(await voters.refreshApp(), isTrue);
    expect(adapter.calls.where((c) => c == 'GET /api/appapi/voters/'), isEmpty);
    expect(snacks, isEmpty);
  });
}
