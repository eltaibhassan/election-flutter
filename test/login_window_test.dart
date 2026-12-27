import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/otp_controllers.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/realtime_controller.dart';
import 'package:election/controllers/signup_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/realtime/state.dart';
import 'package:election/screens/auth/phone_auth_screen.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/push_registration.dart';
import 'package:election/push_topic.dart';
import 'package:election/screens/landing/wellcome_page.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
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
  WindowAuth(this.firebase, {super.signedOutScreen}) : super(auth: firebase);
  final TestFirebaseAuth firebase;
  @override
  void onReady() {}
}

/// No GetStorage, SMS or font plugins in a widget test.
class PlainTheme extends ThemeSettingController {
  @override
  Future<void> initSetting() async {}
}

class NoSmsOtp extends OTPController {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  // ignore: must_call_super
  void onClose() {}
}

/// The same shell as lib/main.dart: the app's widgets are material_ui's.
Widget app(Widget home) => GetMaterialApp(
  translations: LocaleString(),
  locale: const Locale('ar', 'SD'),
  builder: (context, child) => Localizations.override(
    context: context,
    delegates: const [GlobalMaterialLocalizations.delegate],
    child: ScaffoldMessenger(child: child!),
  ),
  home: home,
);

VotersModel voterNamed(String name) =>
    VotersModel.fromJson({'_id': 'v1', 'electionId': 'e1', 'fullName': name});

/// No Firebase or device storage in a unit test.
void offlinePush({
  Future<void> Function(String token, String type)? delete,
  Map<String, Object?>? storage,
}) {
  PushRegistration.instance = PushRegistration(
    fetchToken: () async => 'device-token',
    tokenRefreshes: () => const Stream<String>.empty(),
    put: (_, _) async {},
    delete: delete,
  );
  BroadcastSubscription.instance = BroadcastSubscription(
    fetchToken: () async => null,
    deleteToken: () async {},
    read: (key) => storage?[key],
    write: (key, value) async => storage?[key] = value,
    signedIn: () => false,
    retryDelays: const [],
  );
}

void restorePush() {
  PushRegistration.instance = PushRegistration();
  BroadcastSubscription.instance = BroadcastSubscription();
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
      offlinePush();
      auth = Get.put<AuthenController>(WindowAuth(firebase)) as WindowAuth;
    });
    tearDown(() {
      restorePush();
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
        reason: 'one logout, which removes this device',
      );
      expect(
        adapter.requests
            .singleWhere((r) => r.method == 'DELETE')
            .headers['Authorization'],
        'Bearer voter-token',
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

  group('the session ends without waiting for notification cleanup', () {
    late TestFirebaseAuth firebase;
    late WindowAuth auth;
    late UserController user;
    late MockApiAdapter adapter;
    late Completer<ResponseBody> deregistration;
    late Map<String, Object?> storage;

    void start({Future<void> Function(String, String)? delete}) {
      Get.testMode = true;
      firebase = TestFirebaseAuth()..user = TestUser('voter');
      debugSnackOverride = (_, {required success}) {};
      deregistration = Completer<ResponseBody>();
      storage = {};
      adapter = MockApiAdapter(
        (request) =>
            request.method == 'DELETE' ? deregistration.future : ok(null),
      );
      Api.dioClient.httpClientAdapter = adapter;
      offlinePush(delete: delete, storage: storage);
      auth = Get.put<AuthenController>(
        WindowAuth(
          firebase,
          signedOutScreen: () => const Scaffold(body: Text('signed out')),
        ),
      ) as WindowAuth;
      auth.token.value = 'voter-token';
      user = Get.put(UserController());
      user.userInfo.value = voterNamed('Protected Voter');
    }

    tearDown(() {
      restorePush();
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    Iterable<RequestOptions> deletes() =>
        adapter.requests.where((r) => r.method == 'DELETE');

    testWidgets('screens and data go at once while deregistration hangs', (
      tester,
    ) async {
      start();
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Obx(() => Text(user.userInfo.value?.fullName ?? 'no voter')),
          ),
        ),
      );
      Get.to(() => const Scaffold(body: Text('candidate details')));
      await tester.pumpAndSettle();
      Get.dialog(const Text('ballot review'));
      await tester.pumpAndSettle();
      expect(find.text('ballot review'), findsOneWidget);

      await auth.endForLoginWindow('LOGIN_PERIOD_ENDED');
      // One frame, no time passing: no transition shows the old screens.
      await tester.pump();
      await tester.pump();

      expect(find.text('signed out'), findsOneWidget);
      for (final protected in [
        'Protected Voter',
        'candidate details',
        'ballot review',
      ]) {
        expect(find.text(protected, skipOffstage: false), findsNothing);
      }
      expect(user.userInfo.value, isNull);
      expect(auth.token.value, isEmpty);
      expect(firebase.user, isNull, reason: 'signed out of Firebase already');
      expect(auth.loginNotice.value, 'LOGIN_PERIOD_ENDED');
      // The removal is sent in the background and is still unanswered.
      await tester.pump(const Duration(milliseconds: 100));
      expect(deregistration.isCompleted, isFalse);
      expect(deletes(), hasLength(1));
      expect(deletes().single.headers['Authorization'], 'Bearer voter-token');
      expect(
        storage,
        isEmpty,
        reason: 'the local token is replaced afterwards',
      );

      deregistration.complete(ok(null));
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('an unreachable server does not keep the session', (
      tester,
    ) async {
      start();
      await tester.pumpWidget(app(const Scaffold(body: Text('protected'))));
      await auth.endForLoginWindow('LOGIN_PERIOD_ENDED');
      await tester.pump();
      expect(find.text('protected', skipOffstage: false), findsNothing);
      expect(firebase.user, isNull);
      await tester.pump(const Duration(milliseconds: 100));
      expect(deletes(), hasLength(1));
      deregistration.completeError(
        DioException.connectionError(
          requestOptions: RequestOptions(path: Paths.device),
          reason: 'offline',
        ),
      );
      await tester.pump(const Duration(seconds: 30));
      // FCM could not replace the token here: it is marked to be replaced later.
      expect(storage.containsKey(BroadcastSubscription.resetKey), isTrue);
    });

    test('a cleanup still running never touches the next sign-in', () async {
      final calls = <String>[];
      final release = Completer<void>();
      var token = 'token-old';
      var epoch = 1;
      final push = PushRegistration(
        fetchToken: () async => token,
        tokenRefreshes: () => const Stream<String>.empty(),
        put: (value, _) async => calls.add('PUT $value'),
        delete: (_, _) async => fail('the session-bound delete is not used'),
        epoch: () => epoch,
      );
      await push.activate();
      final cleanup = push.endSessionAndCleanUp(
        delete: (value, _) async {
          calls.add('DELETE old $value');
          await release.future;
        },
        dropIdentifier: () async {
          token = 'token-new';
          calls.add('token replaced');
        },
      );
      // Another voter signs in while the old removal is still on the network.
      epoch++;
      final next = push.activate();
      await wait(20);
      expect(calls, ['PUT token-old', 'DELETE old token-old']);
      release.complete();
      await Future.wait([cleanup, next]);
      expect(calls, [
        'PUT token-old',
        'DELETE old token-old',
        'token replaced',
        'PUT token-new',
      ]);
      expect(push.isRegistered, isTrue);
    });

    test(
      'a removal that never answers is abandoned after its timeout',
      () async {
        var replaced = false;
        final push = PushRegistration(
          fetchToken: () async => 'token',
          tokenRefreshes: () => const Stream<String>.empty(),
          requestTimeout: const Duration(milliseconds: 50),
        );
        await push.endSessionAndCleanUp(
          delete: (_, _) => Completer<void>().future,
          dropIdentifier: () async => replaced = true,
        );
        expect(replaced, isTrue);
      },
    );

    test("a late topic cleanup keeps the next voter's election", () async {
      final topics = <String>[];
      final stored = <String, Object?>{};
      final subscription = BroadcastSubscription(
        fetchToken: () async => 'token',
        subscribe: (topic) async => topics.add(topic),
        unsubscribe: (_) async {},
        deleteToken: () async {},
        tokenRefreshes: () => const Stream<String>.empty(),
        read: (key) => stored[key],
        write: (key, value) async => stored[key] = value,
        signedIn: () => true,
        retryDelays: const [],
      );
      await subscription.start();
      const nextElection = '0123456789abcdef01234567';
      await subscription.followElection(nextElection);
      topics.clear();
      // The previous session's cleanup only now replaced the token.
      await subscription.afterLogout(tokenDeleted: true);
      expect(topics, contains(electionTopic(nextElection)));
      await subscription.dispose();
    });
  });

  group('resuming from the background', () {
    late MockApiAdapter adapter;
    late List<String> closed;
    late FutureOr<ResponseBody> Function() answer;
    late ElectionSettingController controller;
    late Duration asleep;

    setUp(() async {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      closed = [];
      asleep = Duration.zero;
      Api.onLoginWindowClosed = closed.add;
      debugSnackOverride = (_, {required success}) {};
      adapter = MockApiAdapter((_) => answer());
      Api.dioClient.httpClientAdapter = adapter;
      // The wall clock runs on while the timers sleep.
      controller = Get.put(
        ElectionSettingController(clock: () => DateTime.now().add(asleep)),
      );
      final hour = settings(endsIn: const Duration(hours: 1).inMilliseconds);
      answer = () => ok(hour);
      expect(await controller.getElectionSettings(), isTrue);
    });
    tearDown(() {
      controller.onClose();
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    Future<void> resume() async {
      controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await wait(200);
    }

    test('after the deadline passed asleep, the session ends', () async {
      asleep = const Duration(hours: 2);
      answer = () => refusal('LOGIN_PERIOD_ENDED');
      await resume();
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('after the deadline, offline, the session ends', () async {
      asleep = const Duration(hours: 2);
      answer = () => throw DioException.connectionError(
        requestOptions: RequestOptions(path: Paths.electionSettings),
        reason: 'offline',
      );
      await resume();
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });

    test('before the deadline it only refreshes', () async {
      asleep = const Duration(minutes: 30);
      await resume();
      expect(closed, isEmpty);
      expect(adapter.requests, hasLength(2));
    });

    test('a window shortened while away ends on resume', () async {
      answer = () => refusal('LOGIN_PERIOD_ENDED');
      await resume();
      expect(closed, ['LOGIN_PERIOD_ENDED']);
    });
  });

  group('changes while the voter is connected', () {
    late MockApiAdapter adapter;
    late List<String> closed;
    late FutureOr<ResponseBody> Function(RequestOptions) answer;
    StreamController<Uint8List>? stream;

    setUp(() {
      Get.testMode = true;
      closed = [];
      debugSnackOverride = (_, {required success}) {};
      adapter = MockApiAdapter((request) => answer(request));
      Api.dioClient.httpClientAdapter = adapter;
    });
    tearDown(() async {
      RealtimeStatus.connected = false;
      SessionEpoch.bump();
      unawaited(stream?.close());
      stream = null;
      await Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    test(
      'a shortened window is taken from the next settings refresh',
      () async {
        Get.put<AuthenController>(MockAuth());
        Api.onLoginWindowClosed = closed.add;
        var current = settings(endsIn: const Duration(hours: 1).inMilliseconds);
        answer = (_) => ok(current);
        final controller = Get.put(ElectionSettingController());
        expect(await controller.getElectionSettings(), isTrue);
        // What a realtime settings event does.
        current = settings(endsIn: 300);
        expect(await controller.refreshForRealtime(), isTrue);
        answer = (_) => refusal('LOGIN_PERIOD_ENDED');
        await wait(900);
        expect(closed, ['LOGIN_PERIOD_ENDED']);
        controller.onClose();
      },
    );

    test('a stream revoked by the server leads to the refusal', () async {
      final auth = Get.put<AuthenController>(MockAuth());
      Api.onLoginWindowClosed = closed.add;
      auth.uid.value = 'uid-1';
      var ended = false;
      answer = (request) {
        final path = request.uri.path;
        if (path == Paths.realtime) {
          final events = stream = StreamController<Uint8List>();
          events.add(
            Uint8List.fromList(
              utf8.encode('event: realtime.ready\ndata: {}\n\n'),
            ),
          );
          return ResponseBody(
            events.stream,
            200,
            headers: {
              'content-type': ['text/event-stream'],
            },
          );
        }
        if (ended) return refusal('LOGIN_PERIOD_ENDED');
        return ok(path == Paths.user ? null : <dynamic>[]);
      };
      final user = Get.put(UserController());
      Get.put(ElectionSettingController());
      Get.put(VoterController());
      Get.put(DelegationController());
      Get.put(ElectoralProfileController());
      Get.put(VoitingController());
      Get.put(PollController());
      Get.put(NotificationController());
      user.userInfo.value = voterNamed('Voter');
      final realtime = Get.put(RealtimeController());
      // Let the refresh that follows a new connection finish first, so that only
      // the revocation below can cause the next request.
      await wait(3000);
      expect(realtime.state.value, RealtimeConnectionState.connected);
      adapter.requests.clear();
      await wait(500);
      expect(adapter.requests, isEmpty);
      expect(closed, isEmpty);
      // The administrator shortens the window: the server revokes the stream.
      ended = true;
      stream!.add(
        Uint8List.fromList(
          utf8.encode('event: realtime.unauthorized\ndata: {}\n\n'),
        ),
      );
      await wait(600);
      expect(closed, contains('LOGIN_PERIOD_ENDED'));
      expect(adapter.requests.map((r) => r.path), contains(Paths.user));
    });
  });

  group('phone number screen', () {
    late TestFirebaseAuth firebase;
    late MockApiAdapter adapter;
    late List<String> messages;
    late String status;

    setUp(() {
      Get.testMode = true;
      firebase = TestFirebaseAuth();
      messages = [];
      debugSnackOverride = (message, {required success}) =>
          messages.add(message);
      adapter = MockApiAdapter(
        (request) => ok(request.uri.path == Paths.checkuser ? status : null),
      );
      Api.dioClient.httpClientAdapter = adapter;
      GoogleFonts.config.allowRuntimeFetching = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => '.',
          );
      Get.put<ThemeSettingController>(PlainTheme());
      Get.put<AuthenController>(WindowAuth(firebase));
      Get.put(AppSettingController());
      Get.put(UserController());
      Get.put(SignUpController());
      Get.put<OTPController>(NoSmsOtp());
    });
    tearDown(() {
      GoogleFonts.config.allowRuntimeFetching = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            null,
          );
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onLoginWindowClosed = null;
    });

    for (final entry in {
      'LOGIN_PERIOD_ENDED': afterEnd,
      'LOGIN_PERIOD_NOT_ACTIVE': beforeStart,
    }.entries) {
      testWidgets('${entry.key} shows its message and sends no SMS', (
        tester,
      ) async {
        status = entry.key;
        await tester.pumpWidget(app(const PhoneAuthScreen()));
        await tester.pump(const Duration(seconds: 1));
        await tester.enterText(find.byType(TextFormField), '55555555');
        await tester.tap(find.text('التالي'));
        await tester.pump(const Duration(seconds: 1));
        expect(messages, [entry.value]);
        expect(firebase.smsRequests, 0);
      });
    }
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
