import 'dart:async';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/push_registration.dart';
import 'package:election/push_topic.dart';
import 'package:election/screens/landing/wellcome_page.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'auth_integration_test.dart' show TestFirebaseAuth, TestUser;
import 'support/mock_api.dart';

// INTIKHAB-LOGIN-ACCESS-WINDOW-01, Flutter. The REST layer is a mock adapter: the
// server's enforcement of the window is covered by the backend tests.

const beforeStart = 'عفواً، لا توجد انتخابات متاحة حالياً';
const afterEnd = 'عفواً، انتهت الفترة المحددة للوصول إلى الانتخابات';

/// A signed-in (or out) voter with the real login-window handling.
class WindowAuth extends AuthenController {
  WindowAuth(this.firebase) : super(auth: firebase);
  final TestFirebaseAuth firebase;
  @override
  void onReady() {}
  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async =>
      'test-id-token';
}

/// The backend's refusal: the message is the old one, the code is new.
ResponseBody refusal(String code) =>
    denied(403, code, 'Login period is not active');

/// Ten days behind the device: by the device's date the window is long over, so
/// only a countdown measured from the server's time keeps the session.
int serverNow() =>
    DateTime.now().millisecondsSinceEpoch -
    const Duration(days: 10).inMilliseconds;

Map<String, dynamic> settings({required int endsIn, bool allowed = true}) {
  final now = serverNow();
  return {
    '_id': 'e1',
    'name': 'Election',
    'loginStartDate': 0,
    'loginEndDate': endsIn == 0 ? 0 : now + endsIn,
    'stages': <dynamic>[],
    'platformAccess': {'allowed': allowed, 'checkedAt': now},
  };
}

Future<void> wait(int milliseconds) =>
    Future<void>.delayed(Duration(milliseconds: milliseconds));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('server answers and messages', () {
    test('each window code has its own message in both languages', () {
      for (final code in loginWindowCodes) {
        final parsed = parseResponseBody({
          'ok': false,
          'error': {'code': code, 'message': 'Login period is not active'},
        }, status: 403);
        expect(parsed.messageKey, code);
        expect(parsed.kind, ApiErrorKind.business);
      }
      // The voting endpoint words its message differently; the code decides.
      expect(
        messageKeyFor(
          code: 'LOGIN_PERIOD_ENDED',
          message: 'login_period_not_active',
          status: 403,
        ),
        'LOGIN_PERIOD_ENDED',
      );
      final t = LocaleString().keys;
      expect(t['ar_SD']!['LOGIN_PERIOD_INACTIVE'], beforeStart);
      expect(t['ar_SD']!['login_period_not_active'], beforeStart);
      expect(t['ar_SD']!['LOGIN_PERIOD_ENDED'], afterEnd);
      expect(
        t['en_US']!['LOGIN_PERIOD_ENDED'],
        'Sorry, the period for accessing the election has ended',
      );
    });
  });

  group('API layer', () {
    late MockApiAdapter adapter;
    late List<String> closed;
    late List<String> toasts;
    setUp(() {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      closed = [];
      toasts = [];
      Api.onLoginWindowClosed = closed.add;
      debugSnackOverride = (message, {required success}) => toasts.add(message);
      adapter = MockApiAdapter((_) => refusal('LOGIN_PERIOD_ENDED'));
      Api.dioClient.httpClientAdapter = adapter;
    });
    tearDown(() {
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    test('a refused request reports the code and shows no toast', () async {
      for (final code in loginWindowCodes) {
        adapter.respond = (_) => refusal(code);
        closed.clear();
        try {
          await Api.getApi(path: Paths.voters);
          fail('expected a refusal');
        } on ApiException catch (e) {
          Api.showApiError(e);
        }
        expect(closed, [code]);
      }
      expect(toasts, isEmpty);
    });

    test('a late answer for a previous session is ignored', () async {
      final answer = Completer<ResponseBody>();
      adapter.respond = (_) => answer.future;
      final request = expectLater(
        Api.getApi(path: Paths.voters),
        throwsA(isA<ApiException>()),
      );
      await wait(20);
      SessionEpoch.bump();
      answer.complete(refusal('LOGIN_PERIOD_ENDED'));
      await request;
      expect(closed, isEmpty);
    });

    test('a refused realtime stream is read and reported', () async {
      final request = RequestOptions(path: Paths.realtime);
      final handled = await Api.isPlatformDenied(
        DioException(
          requestOptions: request,
          response: Response<ResponseBody>(
            requestOptions: request,
            statusCode: 403,
            data: refusal('LOGIN_PERIOD_ENDED'),
          ),
        ),
      );
      expect(handled, isTrue);
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });
  });

  group('session', () {
    late TestFirebaseAuth firebase;
    late WindowAuth auth;
    late MockApiAdapter adapter;
    late List<String> toasts;
    setUp(() {
      Get.testMode = true;
      firebase = TestFirebaseAuth()..user = TestUser('voter');
      toasts = [];
      debugSnackOverride = (message, {required success}) => toasts.add(message);
      adapter = MockApiAdapter(
        (request) => request.method == 'DELETE'
            ? ok(null)
            : refusal('LOGIN_PERIOD_ENDED'),
      );
      Api.dioClient.httpClientAdapter = adapter;
      // No Firebase or device storage in a unit test.
      PushRegistration.instance = PushRegistration(
        fetchToken: () async => 'device-token',
      );
      BroadcastSubscription.instance = BroadcastSubscription(
        fetchToken: () async => null,
        deleteToken: () async {},
        read: (_) => null,
        write: (_, _) async {},
        signedIn: () => false,
      );
      auth = Get.put<AuthenController>(WindowAuth(firebase)) as WindowAuth;
    });
    tearDown(() {
      PushRegistration.instance = PushRegistration();
      BroadcastSubscription.instance = BroadcastSubscription();
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    test('any refused request signs the voter out once and keeps the reason', () async {
      // Reopening the app after the end: the first protected reads are refused.
      await Future.wait([
        for (final path in [Paths.user, Paths.electionSettings, Paths.voters])
          expectLater(Api.getApi(path: path), throwsA(isA<ApiException>())),
      ]);
      await wait(200);
      expect(firebase.user, isNull);
      expect(auth.loginNotice.value, 'LOGIN_PERIOD_ENDED');
      expect(toasts, isEmpty);
      expect(
        adapter.requests.where((r) => r.method == 'DELETE'),
        hasLength(1),
        reason: 'one logout, which removes this device first',
      );
    });

    test('nothing happens when nobody is signed in', () async {
      firebase.user = null;
      await auth.endForLoginWindow('LOGIN_PERIOD_ENDED');
      expect(auth.loginNotice.value, isNull);
      expect(adapter.requests, isEmpty);
    });
  });

  group('deadline', () {
    late MockApiAdapter adapter;
    late List<String> closed;
    late FutureOr<ResponseBody> Function() answer;
    late ElectionSettingController controller;
    setUp(() {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      closed = [];
      Api.onLoginWindowClosed = closed.add;
      debugSnackOverride = (_, {required success}) {};
      adapter = MockApiAdapter((_) => answer());
      Api.dioClient.httpClientAdapter = adapter;
      controller = Get.put(ElectionSettingController());
    });
    tearDown(() {
      controller.onClose();
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    Future<void> load(Map<String, dynamic> data) async {
      answer = () => ok(data);
      expect(await controller.getElectionSettings(), isTrue);
    }

    test('ends the session at loginEndDate on the server clock', () async {
      await load(settings(endsIn: 600));
      answer = () => refusal('LOGIN_PERIOD_ENDED');
      await wait(300);
      expect(closed, isEmpty, reason: 'the window is still open');
      expect(adapter.requests, hasLength(1));
      await wait(700);
      expect(closed, ['LOGIN_PERIOD_ENDED']);
      expect(adapter.requests, hasLength(2), reason: 'one confirmation');
    });

    test('ends the session when the server cannot be reached', () async {
      await load(settings(endsIn: 300));
      answer = () => throw DioException.connectionError(
        requestOptions: RequestOptions(path: Paths.electionSettings),
        reason: 'offline',
      );
      await wait(900);
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('ends the session when the confirmation never comes back', () async {
      await load(settings(endsIn: 100));
      final never = Completer<ResponseBody>();
      answer = () => never.future;
      await Future<void>.delayed(
        ElectionSettingController.loginConfirmTimeout +
            const Duration(seconds: 1),
      );
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('honours an extension, then ends at the new time', () async {
      await load(settings(endsIn: 300));
      answer = () => ok(settings(endsIn: 800));
      await wait(700);
      expect(closed, isEmpty);
      answer = () => refusal('LOGIN_PERIOD_ENDED');
      await wait(900);
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('a removed limit leaves the session alone', () async {
      await load(settings(endsIn: 300));
      answer = () => ok(settings(endsIn: 0));
      await wait(900);
      expect(closed, isEmpty);
    });

    test('loginEndDate 0 arms no timer and adds no request', () async {
      await load(settings(endsIn: 0));
      await wait(500);
      expect(closed, isEmpty);
      expect(adapter.requests, hasLength(1));
    });

    test('also applies on a prohibited platform', () async {
      await load(settings(endsIn: 300, allowed: false));
      answer = () => refusal('LOGIN_PERIOD_ENDED');
      await wait(800);
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('logout disarms the deadline', () async {
      await load(settings(endsIn: 300));
      controller.resetSession();
      await wait(700);
      expect(closed, isEmpty);
      expect(adapter.requests, hasLength(1));
    });
  });

  group('welcome screen', () {
    late WindowAuth auth;
    setUp(() {
      Get.testMode = true;
      auth = Get.put<AuthenController>(
        WindowAuth(TestFirebaseAuth()),
      ) as WindowAuth;
    });
    tearDown(() {
      Get.deleteAll(force: true);
      Get.reset();
      Api.onLoginWindowClosed = null;
    });

    testWidgets('says why the session ended', (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: LocaleString(),
          locale: const Locale('ar', 'SD'),
          // Same shell as lib/main.dart: the app's widgets are material_ui's.
          builder: (context, child) => Localizations.override(
            context: context,
            delegates: const [GlobalMaterialLocalizations.delegate],
            child: ScaffoldMessenger(child: child!),
          ),
          home: const Scaffold(body: LoginWindowNotice()),
        ),
      );
      expect(find.byType(Text), findsNothing);
      auth.loginNotice.value = 'LOGIN_PERIOD_ENDED';
      await tester.pump();
      expect(find.text(afterEnd), findsOneWidget);
      auth.loginNotice.value = 'LOGIN_PERIOD_INACTIVE';
      await tester.pump();
      expect(find.text(beforeStart), findsOneWidget);
    });
  });
}
