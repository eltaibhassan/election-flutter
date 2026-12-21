import 'dart:async';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_client.dart';
import 'package:election/api_error.dart';
import 'package:election/env.dart';
import 'package:election/media_url.dart';
import 'package:election/models/voters.dart';
import 'package:election/controllers/advertise_controller.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;

import 'support/mock_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockApiAdapter adapter;
  setUp(() {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    debugSnackOverride = (_, {required success}) {};
    adapter = MockApiAdapter((_) => ok([]));
    Api.dioClient.httpClientAdapter = adapter;
  });
  tearDown(() async {
    SessionEpoch.bump();
    Get.reset();
    debugSnackOverride = null;
  });

  test('development and production select explicit platform origins', () {
    expect(Env.resolveBaseUrl('', production: false), 'http://localhost:3000');
    expect(
      Env.resolveBaseUrl('', production: false, android: true),
      'http://10.0.2.2:3000',
    );
    expect(Env.resolveBaseUrl('', production: true), 'https://intikhab.app');
    expect(
      Env.resolveBaseUrl(' https://example.test/ ', production: true),
      'https://example.test',
    );
    for (final value in [
      '',
      'localhost:3000',
      'https://host/api',
      'https://host?token=x',
      'https://u:p@host',
    ]) {
      if (value.isEmpty) continue;
      expect(
        () => Env.resolveBaseUrl(value, production: false),
        throwsStateError,
      );
    }
    expect(
      () => Env.resolveBaseUrl('http://localhost:3000', production: true),
      throwsStateError,
    );
  });

  test(
    'relative and absolute storage media resolve without duplicated origins',
    () {
      const base = 'https://example.test';
      expect(
        resolveMediaUrl('/api/storage/photos/a.webp', baseUrl: base),
        '$base/api/storage/photos/a.webp',
      );
      expect(
        resolveMediaUrl('$base/uploads/a.png', baseUrl: base),
        '$base/uploads/a.png',
      );
      expect(
        resolveMediaUrl('http://localhost:3000/a.png', baseUrl: base),
        'http://localhost:3000/a.png',
      );
      expect(resolveMediaUrl('javascript:alert(1)', baseUrl: base), '');
      expect(
        isPrivateMedia('$base/api/storage/appeals/a.pdf', baseUrl: base),
        isTrue,
      );
      expect(
        isPrivateMedia('$base/api/storage/photos/a.webp', baseUrl: base),
        isFalse,
      );
      expect(
        isPrivateMedia(
          'https://external.test/api/storage/private/a',
          baseUrl: base,
        ),
        isFalse,
      );
    },
  );

  test(
    'all list pages load, preserving authoritative total and query',
    () async {
      adapter.respond = (request) => jsonResponse({
        'ok': true,
        'data': [
          {'id': request.queryParameters['page']},
        ],
        'meta': {
          'page': request.queryParameters['page'],
          'limit': 100,
          'pages': 3,
          'total': 201,
        },
      });
      final response = await Api.getList(
        path: Paths.voters,
        query: {'q': 'Arabic search'},
      );
      expect(response.data['data'], hasLength(3));
      expect(response.data['meta']['total'], 201);
      expect(adapter.requests.map((r) => r.queryParameters['page']), [1, 2, 3]);
      expect(
        adapter.requests.every(
          (r) => r.queryParameters['q'] == 'Arabic search',
        ),
        isTrue,
      );
    },
  );

  test('a failed later page does not return a partial ballot list', () async {
    adapter.respond = (r) => r.queryParameters['page'] == 1
        ? jsonResponse({
            'ok': true,
            'data': [{}],
            'meta': {'pages': 2},
          })
        : denied(503, 'SERVICE_UNAVAILABLE', 'Unavailable');
    await expectLater(
      Api.getList(path: Paths.voters),
      throwsA(isA<ApiException>()),
    );
    expect(adapter.requests, hasLength(2));
  });

  test(
    'advertisement arrays match backend phone and optional fields',
    () async {
      adapter.respond = (_) => ok([
        {'_id': 'ad', 'title': 'Ad', 'phone': '+123456789'},
      ]);
      final ads = Get.put(AdvertiseController());
      expect(await ads.getAdvertise(), isTrue);
      expect(ads.advertises.single.mobile, '+123456789');
      ads.resetSession();
      expect(ads.advertises, isEmpty);
    },
  );

  test('settings failure is visible, deduplicated and recoverable', () async {
    final gate = Completer<void>();
    adapter.respond = (_) async {
      await gate.future;
      return denied(503, 'SERVICE_UNAVAILABLE', 'Unavailable');
    };
    final settings = Get.put(AppSettingController());
    final a = settings.getAppSettings();
    final b = settings.getAppSettings();
    gate.complete();
    expect(await a, isFalse);
    expect(await b, isFalse);
    expect(settings.isLoading, isFalse);
    expect(settings.errorKey.value, 'SERVICE_UNAVAILABLE');
    expect(adapter.requests, hasLength(1));
    adapter.respond = (_) => ok({'name': 'Test app'});
    expect(await settings.getAppSettings(), isTrue);
    expect(settings.appSetting!.name, 'Test app');
    expect(settings.errorKey.value, isNull);
  });

  test('the profile loads without any push identifier (FBA-001)', () async {
    adapter.respond = (r) {
      expect(r.method, 'GET');
      expect(r.path, Paths.user);
      return ok({'_id': 'member', 'fullName': 'Synthetic member'});
    };
    final user = Get.put(UserController());
    await user.getUserProfile();
    expect(user.isLoading, isFalse);
    expect(user.errorKey.value, isNull);
    expect(user.userInfo.value?.id, 'member');
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.queryParameters, isEmpty);
    expect(
      adapter.requests.single.uri.toString(),
      isNot(contains('deviceToken')),
    );
  });

  test('latest search wins when an earlier request is slow', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    adapter.respond = (r) async {
      if (r.queryParameters['q'] == 'old') {
        started.complete();
        await release.future;
      }
      return ok([
        {'_id': r.queryParameters['q'], 'fullName': 'Member'},
      ]);
    };
    final voters = Get.put(VoterController());
    final old = voters.getVoters(query: {'q': 'old'});
    await started.future;
    expect(await voters.getVoters(query: {'q': 'new'}), isTrue);
    release.complete();
    await old;
    expect(voters.voters!.data.single.id, 'new');
    expect(voters.isLoading, isFalse);
  });

  test(
    'notification failures are separate from an empty notification feed',
    () async {
      final notifications = Get.put(NotificationController());
      adapter.respond = (_) => denied(429, 'RATE_LIMIT', 'Too many requests');
      expect(await notifications.getNotifications(), isFalse);
      expect(notifications.errorKey.value, 'RATE_LIMIT');
      adapter.respond = (_) => ok([]);
      expect(await notifications.getNotifications(), isTrue);
      expect(notifications.notifications!.data, isEmpty);
      expect(notifications.errorKey.value, isNull);
    },
  );

  test('poll errors are visible and empty polls remain valid', () async {
    final polls = Get.put(PollController());
    adapter.respond = (_) => denied(403, 'FORBIDDEN', 'Poll unavailable');
    expect(await polls.getActivePoll(), isFalse);
    expect(polls.errorKey.value, 'poll_unavailable');
    adapter.respond = (_) => ok(null);
    expect(await polls.getActivePoll(), isTrue);
    expect(polls.poll, isNull);
    expect(polls.errorKey.value, isNull);
  });

  for (final status in ['Ok', 'NOT_FOUND', 'LOGIN_PERIOD_NOT_ACTIVE']) {
    test('checkuser preserves the backend status $status', () async {
      adapter.respond = (request) {
        expect(request.method, 'GET');
        expect(request.path, Paths.checkuser);
        expect(request.queryParameters['q'], '+15555550101');
        return ok(status);
      };
      final user = Get.put(UserController());
      expect(await user.checkUser(q: '+15555550101'), status);
      expect(user.userFound, status == 'Ok');
      expect(user.isLoading, isFalse);
    });
  }

  test('profile updates send only what changed and never an unchanged field', () async {
    final user = Get.put(UserController());
    adapter.respond = (r) {
      if (r.method == 'PATCH') {
        expect(r.path, Paths.voters);
        // Photograph and CV were not edited: they are not part of the request.
        expect(r.data, {'_id': 'member', 'bio': 'Edited bio text'});
        return ok({'_id': 'member'});
      }
      return ok({
        '_id': 'member',
        'bio': 'Saved bio',
        'cv': '/api/storage/cv.pdf',
      });
    };
    await user.getUserProfile();
    await user.loadInitialData();
    expect(user.bioController.text, 'Saved bio');
    expect(user.cvUrl.value, '/api/storage/cv.pdf');
    // Nothing edited: no write at all.
    await user.updateUserProfile();
    expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty);
    user.bioController.text = 'Edited bio text';
    await user.updateUserProfile();
    expect(user.isSaving.value, isFalse);
    expect(adapter.requests.where((r) => r.method == 'PATCH'), hasLength(1));
  });

  test(
    'appeal types and attachments use the unchanged write contract once',
    () async {
      for (final type in ['Member', 'Candidate', 'Result']) {
        adapter.respond = (r) {
          expect(r.method, 'POST');
          expect(r.path, Paths.appeal);
          expect(r.data['type'], type);
          expect(r.data['attachments'], ['/api/storage/appeals/test.pdf']);
          return ok({'_id': 'appeal'});
        };
        await Api.postApi(
          path: Paths.appeal,
          data: {
            'type': type,
            'filedAgainst': null,
            'summary': 'Mock objection',
            'attachments': ['/api/storage/appeals/test.pdf'],
          },
        );
      }
      expect(adapter.requests, hasLength(3));
    },
  );

  test(
    'poll submission uses question and option IDs and suppresses double taps',
    () async {
      final polls = Get.put(PollController());
      final gate = Completer<void>();
      adapter.respond = (r) async {
        expect(r.path, Paths.pollresponse);
        expect(r.data, {
          'pollId': 'poll',
          'answers': [
            {'questionId': 'question', 'optionId': 'option'},
          ],
        });
        await gate.future;
        return ok({'_id': 'response'});
      };
      const payload = {
        'pollId': 'poll',
        'answers': [
          {'questionId': 'question', 'optionId': 'option'},
        ],
      };
      final first = polls.submitPoll(payload);
      expect(await polls.submitPoll(payload), isFalse);
      gate.complete();
      expect(await first, isTrue);
      expect(adapter.requests, hasLength(1));
      expect(polls.isSubmitting, isFalse);
    },
  );

  test(
    'profile cannot save blank editors while initialization is pending',
    () async {
      final gate = Completer<void>();
      adapter.respond = (r) async {
        expect(r.method, 'GET');
        await gate.future;
        return ok({
          '_id': 'member',
          'bio': 'Existing biography',
          'cv': '/api/storage/cv.pdf',
        });
      };
      final user = Get.put(UserController());
      user.userInfo.value = VotersModel.fromJson({'_id': 'member'});
      final loading = user.loadInitialData();
      expect(user.isInitializingProfile.value, isTrue);
      await user.updateUserProfile();
      expect(adapter.requests.where((r) => r.method == 'PATCH'), isEmpty);
      gate.complete();
      await loading;
      expect(user.isInitializingProfile.value, isFalse);
      expect(user.bioController.text, 'Existing biography');
      expect(user.cvUrl.value, '/api/storage/cv.pdf');
    },
  );

  test('published results decode server rank and hidden tally flags', () async {
    adapter.respond = (r) {
      expect(r.method, 'GET');
      expect(r.path, Paths.voting);
      return ok([
        {
          'candidateId': 'candidate',
          'fullName': 'Member',
          'votes': 0,
          'voteCountsVisible': false,
          'rank': 1,
        },
      ]);
    };
    final results = Get.put(VoitingController());
    expect(await results.getVoting(), isTrue);
    expect(results.results!.data.single.voteCountsVisible, isFalse);
    expect(results.results!.data.single.rank, 1);
  });

  test('overlapping identical voter loads share a single request', () async {
    final gate = Completer<void>();
    adapter.respond = (_) async {
      await gate.future;
      return ok([]);
    };
    final voters = Get.put(VoterController());
    final a = voters.getVoters();
    final b = voters.getVoters();
    gate.complete();
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(adapter.requests, hasLength(1));
  });

  group('transport contract', () {
    late Dio client;
    setUp(() {
      client = createApiClient(
        baseUrl: 'https://example.test',
        appToken: 'test-app-token',
        tokenProvider: (_) async => 'test-user-token',
        isAuthenticated: () => true,
      );
      client.httpClientAdapter = adapter;
    });
    tearDown(() => client.close(force: true));

    test(
      'foreign absolute URLs are rejected before credential lookup',
      () async {
        await expectLater(
          client.get('https://foreign.test/api'),
          throwsA(isA<DioException>()),
        );
        expect(adapter.requests, isEmpty);
      },
    );
    test('prelogin token is limited to settings and is never used for a signed-in session', () async {
      client.close();
      client = createApiClient(
        baseUrl: 'https://example.test',
        appToken: 'test-app-token',
        tokenProvider: (_) async => '',
        isAuthenticated: () => false,
      );
      client.httpClientAdapter = adapter;
      await client.get(Paths.appsetting);
      await client.get(Paths.checkuser);
      expect(
        adapter.requests.first.headers['Authorization'],
        'Bearer test-app-token',
      );
      expect(
        adapter.requests.last.headers.containsKey('Authorization'),
        isFalse,
      );
    });
    for (final verb in ['POST', 'PATCH', 'DELETE']) {
      test('$verb is never automatically replayed after a 401', () async {
        adapter.respond = (_) => denied(401, 'UNAUTHORIZED', 'Unauthorized');
        await expectLater(
          client.request(
            Paths.voters,
            options: Options(method: verb),
            data: {'_id': 'v'},
          ),
          throwsA(isA<DioException>()),
        );
        expect(adapter.requests, hasLength(1));
      });
    }
    test(
      'multipart boundary is supplied by Dio and fileUrl is decoded',
      () async {
        adapter.respond = (_) =>
            jsonResponse({'ok': true, 'fileUrl': '/api/storage/a.png'});
        final response = await client.post(
          Paths.storage,
          data: FormData.fromMap({'file': MultipartFile.fromString('image')}),
        );
        expect(
          adapter.requests.single.contentType,
          startsWith('multipart/form-data; boundary='),
        );
        expect(response.data['fileUrl'], '/api/storage/a.png');
      },
    );
    for (final body in [
      null,
      '',
      [],
      {'ok': true},
      {'ok': 'true', 'data': []},
    ]) {
      test('malformed success ${body.runtimeType} is rejected', () async {
        adapter.respond = (_) => jsonResponse(body);
        try {
          await client.get(Paths.appsetting);
          fail('Malformed response accepted');
        } on DioException catch (e) {
          expect(parseDioException(e).messageKey, 'INVALID_RESPONSE');
        }
      });
    }
    test('a 2xx business failure keeps the structured error', () async {
      adapter.respond = (_) =>
          denied(200, 'ATTENDANCE_REQUIRED', 'attend_required');
      try {
        await client.get(Paths.voters);
        fail('Business failure accepted');
      } on DioException catch (e) {
        expect(parseDioException(e).code, 'ATTENDANCE_REQUIRED');
      }
    });
    test(
      'account switching during token lookup cancels before sending',
      () async {
        final token = Completer<String>();
        final started = Completer<void>();
        client.close();
        client = createApiClient(
          baseUrl: 'https://example.test',
          appToken: 'test-app-token',
          tokenProvider: (_) {
            started.complete();
            return token.future;
          },
          isAuthenticated: () => true,
        );
        client.httpClientAdapter = adapter;
        final request = client.get(Paths.user);
        final assertion = expectLater(
          request,
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.cancel,
            ),
          ),
        );
        await started.future;
        SessionEpoch.bump();
        token.complete('old-user-token');
        await assertion;
        expect(adapter.requests, isEmpty);
      },
    );
    test('redirects are disabled for authenticated requests', () {
      expect(client.options.followRedirects, isFalse);
    });
  });
}
