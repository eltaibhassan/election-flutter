import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_client.dart';
import 'package:election/api_error.dart';
import 'package:election/app_check.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/polls.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData, MultipartFile, Response;

import 'support/mock_api.dart';

/// INTIKHAB-BACKEND-FLUTTER-FINAL-ALIGNMENT-01: FBA-005 (App Check),
/// FBA-006 (error contract), FBA-007 (polls, rate limits).
ResponseBody rateLimited(int seconds) => ResponseBody.fromString(
  jsonEncode({
    'ok': false,
    'data': null,
    'error': {'code': 'RATE_LIMIT', 'message': 'Too Many Requests'},
  }),
  429,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    'retry-after': ['$seconds'],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FBA-005 App Check providers', () {
    for (final mode in ['release', 'profile']) {
      test('$mode uses Play Integrity and App Attest', () {
        final providers = appCheckProvidersFor(debugBuild: false);
        expect(providers.android, isA<AndroidPlayIntegrityProvider>());
        expect(providers.apple, isA<AppleAppAttestProvider>());
      });
    }

    test('all native configurations use the production App Attest entitlement and preserve push', () {
      final entitlement = File('ios/Runner/Runner.entitlements')
          .readAsStringSync();
      expect(
        entitlement,
        contains(
          '<key>com.apple.developer.devicecheck.appattest-environment</key>\n\t<string>production</string>',
        ),
      );
      expect(
        entitlement,
        contains('<key>aps-environment</key>\n\t<string>development</string>'),
      );
      final project = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      expect(
        RegExp('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;')
            .allMatches(project),
        hasLength(3),
      );
      expect(project, contains('com.apple.AppAttest = {'));
      expect(project, contains('IPHONEOS_DEPLOYMENT_TARGET = 15.0;'));
    });

    test('debug builds use debug providers without a compiled-in token', () {
      final debug = appCheckProvidersFor(debugBuild: true);
      expect(debug.android, isA<AndroidDebugProvider>());
      expect((debug.android as AndroidDebugProvider).debugToken, isNull);
      expect((debug.apple as AppleDebugProvider).debugToken, isNull);
    });
  });

  group('FBA-005 App Check tokens', () {
    test('not activated: no token and no error', () async {
      expect(await AppCheckTokens().token(), isNull);
    });

    test('concurrent callers share one attestation request', () async {
      var calls = 0;
      final gate = Completer<String?>();
      final tokens = AppCheckTokens(
        fetch: (_) {
          calls++;
          return gate.future;
        },
      );
      final a = tokens.token();
      final b = tokens.token();
      gate.complete('attested');
      expect(await a, 'attested');
      expect(await b, 'attested');
      expect(calls, 1);
    });

    test(
      'a failure backs off unforced calls; forced calls still try',
      () async {
        var calls = 0;
        var now = DateTime(2026, 12, 20, 12);
        final tokens = AppCheckTokens(
          fetch: (_) async {
            calls++;
            throw StateError('attestation unavailable');
          },
          clock: () => now,
        );
        expect(await tokens.token(), isNull);
        expect(await tokens.token(), isNull);
        expect(calls, 1);
        expect(await tokens.token(forceRefresh: true), isNull);
        expect(calls, 2);
        now = now.add(const Duration(minutes: 1));
        await tokens.token();
        expect(calls, 3);
      },
    );

    test('a hanging provider cannot delay requests past the timeout', () async {
      final tokens = AppCheckTokens(
        fetch: (_) => Completer<String?>().future,
        timeout: const Duration(milliseconds: 30),
      );
      expect(await tokens.token(), isNull);
    });
  });

  group('FBA-005 API client App Check header', () {
    late MockApiAdapter adapter;
    late List<bool> appCheckRequests;
    late List<bool> idTokenRequests;
    String? appCheckValue;
    Object? appCheckError;

    Dio client() {
      final dio = createApiClient(
        baseUrl: 'https://api.intikhab.test',
        appToken: 'prelogin',
        tokenProvider: (force) async {
          idTokenRequests.add(force);
          return 'id-token';
        },
        isAuthenticated: () => true,
        appCheckTokenProvider: (force) async {
          appCheckRequests.add(force);
          if (appCheckError != null) throw appCheckError!;
          return appCheckValue;
        },
      );
      dio.httpClientAdapter = adapter;
      return dio;
    }

    setUp(() {
      adapter = MockApiAdapter((_) => ok({}));
      appCheckRequests = [];
      idTokenRequests = [];
      appCheckValue = 'attested-token';
      appCheckError = null;
    });

    test('attaches X-Firebase-AppCheck next to the ID token', () async {
      await client().get(Paths.user);
      final headers = adapter.requests.single.headers;
      expect(headers[appCheckHeader], 'attested-token');
      expect(headers['Authorization'], 'Bearer id-token');
    });

    test('missing or failing attestation never blocks a request '
        '(backend off/monitor)', () async {
      appCheckValue = null;
      await client().get(Paths.user);
      appCheckError = StateError('no play services');
      await client().get(Paths.user);
      expect(adapter.requests, hasLength(2));
      for (final r in adapter.requests) {
        expect(r.headers.containsKey(appCheckHeader), isFalse);
      }
    });

    test('tokens are never sent to another origin', () async {
      await expectLater(
        client().get('https://elsewhere.example/api/appapi/user/'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.requests, isEmpty);
      expect(appCheckRequests, isEmpty);
      expect(idTokenRequests, isEmpty);
    });

    test('enforce rejection: a safe read is retried once with a fresh '
        'attestation, never with an ID-token refresh', () async {
      var first = true;
      adapter.respond = (_) {
        if (!first) return ok({'_id': 'member'});
        first = false;
        return denied(401, 'APP_CHECK_INVALID', 'unauthorized');
      };
      final res = await client().get(Paths.user);
      expect(res.statusCode, 200);
      expect(appCheckRequests, [false, true]);
      expect(idTokenRequests, everyElement(isFalse));
    });

    test('missing attestation recovery respects unforced cooldown', () async {
      adapter.respond = (_) =>
          denied(401, 'APP_CHECK_REQUIRED', 'unauthorized');
      await expectLater(
        client().get(Paths.voters),
        throwsA(isA<DioException>()),
      );
      expect(adapter.requests, hasLength(2));
      expect(appCheckRequests, [false, false]);
      expect(idTokenRequests, everyElement(isFalse));
    });

    test('legacy device-registration GET is never replayed', () async {
      adapter.respond = (_) => denied(401, 'APP_CHECK_INVALID', 'unauthorized');
      await expectLater(
        client().get(Paths.user, queryParameters: {'deviceToken': 'synthetic'}),
        throwsA(isA<DioException>()),
      );
      expect(adapter.requests, hasLength(1));
      expect(appCheckRequests, [false]);
      expect(idTokenRequests, everyElement(isFalse));
    });

    test(
      'enforce rejection of a write is not replayed and is explicit',
      () async {
        adapter.respond = (_) =>
            denied(401, 'APP_CHECK_REQUIRED', 'unauthorized');
        try {
          await client().post(Paths.voting, data: {'candidates': []});
          fail('expected a rejection');
        } on DioException catch (e) {
          final parsed = parseDioException(e);
          expect(parsed.messageKey, 'app_check_failed');
          expect(parsed.kind, ApiErrorKind.appCheck);
        }
        expect(adapter.requests, hasLength(1));
      },
    );
  });

  group('FBA-006 error contract', () {
    const expected = {
      'VOTER_NOT_FOUND': 'number_is_not_registered',
      'LOGIN_PERIOD_INACTIVE': 'LOGIN_PERIOD_INACTIVE',
      'STAGE_ACTION_NOT_ALLOWED': 'stage_action_not_allowed',
      'VOTER_NOT_IN_ELECTION': 'voter_not_in_election',
      'TARGET_NOT_ATTENDED': 'target_not_attended',
      'CANDIDATE_NOT_ELIGIBLE': 'candidate_not_eligible',
      'INVALID_CANDIDATE_STATUS': 'invalid_candidate_status',
      'ALREADY_NOMINATED': 'already_nominated',
      'ALREADY_SECONDED': 'already_seconded',
      'SELF_ENDORSEMENT_NOT_ALLOWED': 'self_endorsement_not_allowed',
      'PARTICIPATION_LIMIT_REACHED': 'participation_limit_reached',
      'CV_REQUIRED': 'cv_required',
      'APPEAL_STAGE_CLOSED': 'appeal_stage_closed',
      'POLL_UNAVAILABLE': 'poll_unavailable',
      'INVALID_POLL_ANSWER': 'invalid_poll_answer',
      'POLL_ALREADY_ANSWERED': 'poll_already_answered',
      'RESULTS_NOT_PUBLISHED': 'results_not_published',
      'ALREADY_VOTED': 'ALREADY_VOTED',
      'APP_CHECK_REQUIRED': 'app_check_failed',
      'APP_CHECK_INVALID': 'app_check_failed',
      'RATE_LIMIT': 'RATE_LIMIT',
    };

    test('every stable backend code resolves to a translated key', () {
      for (final entry in expected.entries) {
        // Backend messages are unchanged and generic ("Forbidden").
        final key = messageKeyFor(
          code: entry.key,
          message: 'Forbidden',
          status: 403,
        );
        expect(key, entry.value, reason: entry.key);
        expect(english.containsKey(key), isTrue, reason: key);
        expect(arabic.containsKey(key), isTrue, reason: key);
      }
    });

    test('older backends (FORBIDDEN + message) keep working', () {
      expect(
        messageKeyFor(
          code: 'FORBIDDEN',
          message: 'Participation limit reached',
          status: 403,
        ),
        'participation_limit_reached',
      );
      expect(
        messageKeyFor(
          code: 'FORBIDDEN',
          message: 'User not found',
          status: 401,
        ),
        'number_is_not_registered',
      );
      expect(
        messageKeyFor(code: 'CONFLICT', message: 'Conflict', status: 409),
        'CONFLICT',
      );
      expect(
        messageKeyFor(code: 'FORBIDDEN', message: 'Forbidden', status: 403),
        'FORBIDDEN',
      );
    });

    test('failures are classified, not all mapped to a server error', () {
      ApiErrorKind kind(String? code, String? message, int? status) {
        final key = messageKeyFor(code: code, message: message, status: status);
        return apiErrorKind(messageKey: key, code: code, status: status);
      }

      expect(
        kind('VOTER_NOT_FOUND', 'User not found', 401),
        ApiErrorKind.authentication,
      );
      expect(
        kind('UNAUTHORIZED', 'Unauthorized', 401),
        ApiErrorKind.authentication,
      );
      expect(
        kind('ATTENDANCE_REQUIRED', 'attend_required', 403),
        ApiErrorKind.attendance,
      );
      expect(
        kind('TARGET_NOT_ATTENDED', 'Forbidden', 403),
        ApiErrorKind.business,
      );
      expect(
        kind('ALREADY_VOTED', 'you_have_already_voted', 409),
        ApiErrorKind.business,
      );
      expect(kind('VALIDATION_ERROR', 'Invalid', 400), ApiErrorKind.validation);
      expect(
        kind('RATE_LIMIT', 'Too Many Requests', 429),
        ApiErrorKind.rateLimited,
      );
      expect(
        kind('APP_CHECK_REQUIRED', 'unauthorized', 401),
        ApiErrorKind.appCheck,
      );
      expect(kind('INTERNAL_ERROR', 'Internal', 500), ApiErrorKind.server);
      expect(apiErrorKind(messageKey: 'NETWORK_ERROR'), ApiErrorKind.network);
      expect(
        apiErrorKind(messageKey: 'REQUEST_CANCELLED'),
        ApiErrorKind.cancelled,
      );
    });

    test('Retry-After is parsed from seconds or an HTTP date and capped', () {
      final now = DateTime.utc(2026, 12, 20, 12);
      expect(parseRetryAfter('30'), const Duration(seconds: 30));
      expect(parseRetryAfter('0.4'), const Duration(milliseconds: 400));
      expect(parseRetryAfter(' 7 '), const Duration(seconds: 7));
      expect(
        parseRetryAfter('Sun, 20 Dec 2026 12:00:45 GMT', now: now),
        const Duration(seconds: 45),
      );
      expect(parseRetryAfter('99999'), const Duration(minutes: 10));
      for (final bad in [null, '', '-5', 'soon']) {
        expect(parseRetryAfter(bad), isNull, reason: '$bad');
      }
    });

    test('a 429 response carries its Retry-After and a localized wait', () {
      final options = RequestOptions(path: Paths.polls);
      final error = DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: options,
          statusCode: 429,
          data: {
            'ok': false,
            'error': {'code': 'RATE_LIMIT', 'message': 'Too Many Requests'},
          },
          headers: Headers.fromMap({
            'retry-after': ['12'],
          }),
        ),
      );
      final ex = Api.toApiException(error);
      expect(ex.kind, ApiErrorKind.rateLimited);
      expect(ex.retryAfter, const Duration(seconds: 12));
      Get.addTranslations(LocaleString().keys);
      Get.locale = const Locale('en', 'US');
      expect(ex.localizedMessage, contains('12'));
      Get.locale = const Locale('ar', 'SD');
      expect(ex.localizedMessage, contains('12'));
      expect(english['rate_limit_retry_after'], contains('@seconds'));
      expect(arabic['rate_limit_retry_after'], contains('@seconds'));
    });
  });

  group('FBA-007 polls', () {
    PollModel poll({
      String? phase,
      int? serverTime,
      DateTime? receivedAt,
      int start = 1000000,
      int end = 2000000,
    }) => PollModel.fromJson({
      '_id': 'poll',
      'title': 'Synthetic poll',
      'status': 'Published',
      'startDate': start,
      'endDate': end,
      'phase': ?phase,
      'serverTime': ?serverTime,
    }, receivedAt: receivedAt);

    test('the server phase wins over a wrong device clock', () {
      final at = DateTime.fromMillisecondsSinceEpoch(5);
      // Device clock far before the start; the server says active.
      final active = poll(phase: 'active', serverTime: 1500000, receivedAt: at);
      expect(active.phaseAt(at), PollPhase.active);
      // Device clock inside the window; the server says ended.
      final ended = poll(phase: 'ended', serverTime: 2500000, receivedAt: at);
      expect(
        ended.phaseAt(DateTime.fromMillisecondsSinceEpoch(1500000)),
        PollPhase.ended,
      );
    });

    test(
      'an active poll ends on the server clock while the screen is open',
      () {
        final at = DateTime(2026, 12, 20, 12);
        final p = poll(phase: 'active', serverTime: 1999000, receivedAt: at);
        expect(
          p.phaseAt(at.add(const Duration(milliseconds: 500))),
          PollPhase.active,
        );
        expect(p.phaseAt(at.add(const Duration(seconds: 2))), PollPhase.ended);
        // A device clock moving backwards never reopens it.
        expect(
          p.phaseAt(at.subtract(const Duration(hours: 1))),
          PollPhase.active,
        );
      },
    );

    test('older backends without phase keep the date-based behaviour', () {
      final p = poll();
      expect(p.phase, isNull);
      expect(
        p.phaseAt(DateTime.fromMillisecondsSinceEpoch(500000)),
        PollPhase.upcoming,
      );
      expect(
        p.phaseAt(DateTime.fromMillisecondsSinceEpoch(1500000)),
        PollPhase.active,
      );
      expect(
        p.phaseAt(DateTime.fromMillisecondsSinceEpoch(2500000)),
        PollPhase.ended,
      );
    });

    test('unknown phase values and bad server times are ignored', () {
      final p = PollModel.fromJson({
        'title': 't',
        'startDate': 1,
        'endDate': 2,
        'phase': 'future',
        'serverTime': 'soon',
      });
      expect(p.phase, isNull);
      expect(p.serverTime, isNull);
    });

    group('controller', () {
      late MockApiAdapter adapter;
      late PollController polls;
      setUp(() {
        Get.testMode = true;
        Get.put<AuthenController>(MockAuth());
        debugSnackOverride = (_, {required success}) {};
        adapter = MockApiAdapter((_) => ok(null));
        Api.dioClient.httpClientAdapter = adapter;
        polls = Get.put(PollController());
      });
      tearDown(() {
        SessionEpoch.bump();
        Get.reset();
        debugSnackOverride = null;
      });

      Map<String, dynamic> activePoll() => {
        '_id': 'poll',
        'title': 'Synthetic poll',
        'status': 'Published',
        'startDate': 0,
        'endDate': 4102444800000,
        'phase': 'active',
        'serverTime': DateTime.now().millisecondsSinceEpoch,
        'hasParticipated': false,
        'questions': [],
      };

      test('no active poll is an empty state, not an error', () async {
        expect(await polls.getActivePoll(), isTrue);
        expect(polls.poll, isNull);
        expect(polls.errorKey.value, isNull);
      });

      test('phase and serverTime are decoded from the response', () async {
        adapter.respond = (_) => ok(activePoll());
        await polls.getActivePoll();
        expect(polls.poll!.phase, 'active');
        expect(polls.poll!.phaseAt(), PollPhase.active);
      });

      test(
        'a 429 honours Retry-After before asking the server again',
        () async {
          adapter.respond = (_) => rateLimited(30);
          expect(await polls.getActivePoll(), isFalse);
          expect(polls.errorKey.value, 'RATE_LIMIT');
          expect(await polls.getActivePoll(), isFalse);
          expect(adapter.requests, hasLength(1));
        },
      );

      test(
        'an already answered poll is shown as answered, never resubmitted',
        () async {
          adapter.respond = (_) => ok(activePoll());
          await polls.getActivePoll();
          adapter.respond = (_) =>
              denied(409, 'POLL_ALREADY_ANSWERED', 'pollId already exists');
          expect(
            await polls.submitPoll({'pollId': 'poll', 'answers': []}),
            isFalse,
          );
          expect(polls.hasParticipated, isTrue);
          expect(
            adapter.requests.where((r) => r.method == 'POST'),
            hasLength(1),
          );
        },
      );

      test(
        'a poll that closed meanwhile is reloaded, the answer is not resent',
        () async {
          adapter.respond = (_) => ok(activePoll());
          await polls.getActivePoll();
          adapter.respond = (r) => r.method == 'POST'
              ? denied(403, 'POLL_UNAVAILABLE', 'Poll unavailable')
              : ok(null);
          expect(
            await polls.submitPoll({'pollId': 'poll', 'answers': []}),
            isFalse,
          );
          await Future<void>.delayed(const Duration(milliseconds: 10));
          expect(
            adapter.requests.where((r) => r.method == 'POST'),
            hasLength(1),
          );
          expect(adapter.requests.last.method, 'GET');
          expect(polls.poll, isNull);
        },
      );
    });
  });
}
