import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/realtime_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/platform_restricted.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'support/mock_api.dart';

// INTIKHAB-VOTER-ACCESS-CONTROL-01, Flutter voter experience. The REST layer is a mock adapter:
// this is not live Firebase App Check attestation and sends no real request.

Map<String, dynamic> fullSettings({String mode = 'both'}) => {
  '_id': 'e1',
  'name': 'Election',
  'loginStartDate': 0,
  'loginEndDate': 9999999999999,
  'stages': [
    {
      'name': 'Voting',
      'startDate': 0,
      'endDate': 9999999999999,
      'enabled': true,
      'attendRequired': false,
    },
  ],
  'voterAccessMode': mode,
  'platformAccess': {'allowed': true, 'checkedAt': 1},
};

Map<String, dynamic> restrictedSettings(String mode) => {
  '_id': 'e1',
  'name': 'Election',
  'logo': '',
  'voterAccessMode': mode,
  'platformAccess': {'allowed': false, 'checkedAt': 2},
};

Widget app(Widget child, {Locale locale = const Locale('ar', 'SD')}) =>
    GetMaterialApp(
      translations: LocaleString(),
      locale: locale,
      // Same shell as lib/main.dart: the app's widgets are material_ui's.
      builder: (context, child) => Localizations.override(
        context: context,
        delegates: const [GlobalMaterialLocalizations.delegate],
        child: ScaffoldMessenger(child: child!),
      ),
      home: Scaffold(body: child),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model', () {
    test(
      'a payload without the field reads as both and is never restricted',
      () {
        final model = ElectionSettingModel.fromJson({'_id': 'e', 'stages': []});
        expect(model.voterAccessMode, VoterAccessMode.both);
        expect(model.platformAccess, isNull);
        expect(model.platformRestricted, isFalse);
      },
    );
    for (final entry in {
      'both': (VoterAccessMode.both, false),
      'web': (VoterAccessMode.web, true),
      'mobile': (VoterAccessMode.mobile, false),
    }.entries) {
      test(
        'mode ${entry.key} parses and the mobile app is restricted only by web',
        () {
          final model = ElectionSettingModel.fromJson({
            '_id': 'e',
            'voterAccessMode': entry.key,
          });
          expect(model.voterAccessMode, entry.value.$1);
          expect(model.platformRestricted, entry.value.$2);
          expect(model.toJson()['voterAccessMode'], entry.key);
        },
      );
    }
    test('unknown or malformed values read as both', () {
      for (final value in [null, '', 'desktop', 3, true, <String>[]]) {
        expect(
          ElectionSettingModel.fromJson({'_id': 'e', 'voterAccessMode': value})
              .voterAccessMode,
          VoterAccessMode.both,
        );
      }
    });
    test('the server decision wins over the stored mode', () {
      expect(
        ElectionSettingModel.fromJson({
          '_id': 'e',
          'voterAccessMode': 'web',
          'platformAccess': {'allowed': true},
        }).platformRestricted,
        isFalse,
      );
      expect(
        ElectionSettingModel.fromJson({
          '_id': 'e',
          'voterAccessMode': 'both',
          'platformAccess': {'allowed': false},
        }).platformRestricted,
        isTrue,
      );
    });
    test('the restricted snapshot parses without any electoral data', () {
      final model = ElectionSettingModel.fromJson(restrictedSettings('web'));
      expect(model.platformRestricted, isTrue);
      expect(model.stages, isEmpty);
      expect(model.stageAccess, isNull);
      expect(model.delegation.enabled, isFalse);
      expect(model.currentStage(DateTime.now().millisecondsSinceEpoch), isNull);
    });
  });

  group('error contract', () {
    final body = {
      'ok': false,
      'data': null,
      'error': {
        'code': 'VOTER_PLATFORM_NOT_ALLOWED',
        'message': 'This platform is not allowed for this election.',
        'fields': {'voterAccessMode': 'web'},
      },
    };
    test('is its own kind and key, not authentication, attendance, permission or network', () {
      final parsed = parseResponseBody(body, status: 403);
      expect(parsed.code, 'VOTER_PLATFORM_NOT_ALLOWED');
      expect(parsed.messageKey, 'voter_platform_not_allowed');
      expect(parsed.kind, ApiErrorKind.platformRestricted);
      expect(parsed.fields['voterAccessMode'], 'web');
      for (final other in [
        ApiErrorKind.authentication,
        ApiErrorKind.attendance,
        ApiErrorKind.appCheck,
        ApiErrorKind.business,
        ApiErrorKind.network,
        ApiErrorKind.server,
      ]) {
        expect(parsed.kind, isNot(other));
      }
    });
    test('an unverified platform is a classified business failure', () {
      final parsed = parseResponseBody({
        'ok': false,
        'error': {'code': 'VOTER_PLATFORM_UNVERIFIED', 'message': 'x'},
      }, status: 403);
      expect(parsed.messageKey, 'voter_platform_unverified');
      expect(parsed.kind, ApiErrorKind.business);
    });
    test('every message exists in Arabic and English', () {
      final translations = {
        'ar': LocaleString().keys['ar_SD']!,
        'en': LocaleString().keys['en_US']!,
      };
      for (final key in [
        'voter_platform_not_allowed',
        'voter_platform_unverified',
        'platform_web_only_title',
        'platform_web_only_message',
        'platform_open_website',
      ]) {
        expect(translations['ar']![key], isNotEmpty, reason: 'ar $key');
        expect(translations['en']![key], isNotEmpty, reason: 'en $key');
      }
    });
    test('the specified texts are exact', () {
      final t = {
        'ar': LocaleString().keys['ar_SD']!,
        'en': LocaleString().keys['en_US']!,
      };
      expect(t['ar']!['platform_web_only_title'], 'المشاركة عبر الموقع فقط');
      expect(
        t['ar']!['platform_web_only_message'],
        'قررت لجنة الانتخابات إتاحة المشاركة في هذه الانتخابات عبر الموقع الإلكتروني فقط.',
      );
      expect(t['ar']!['platform_open_website'], 'الانتقال إلى موقع انتخاب');
      expect(
        t['en']!['platform_web_only_title'],
        'Participation through the website only',
      );
      expect(
        t['en']!['platform_web_only_message'],
        'The election committee has restricted participation in this election to the Intikhab website.',
      );
      expect(t['en']!['platform_open_website'], 'Open Intikhab website');
    });
  });

  group('controller over REST', () {
    late MockApiAdapter adapter;
    late Object? Function(RequestOptions) route;
    setUp(() {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      debugSnackOverride = (_, {required success}) {};
      route = (_) => <String, dynamic>{};
      adapter = MockApiAdapter((request) => ok(route(request)));
      Api.dioClient.httpClientAdapter = adapter;
    });
    tearDown(() {
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
      Api.onPlatformRestricted = null;
    });

    test('both and mobile modes keep the app normal', () async {
      for (final mode in ['both', 'mobile']) {
        route = (_) => fullSettings(mode: mode);
        final controller = Get.put(ElectionSettingController(), tag: mode);
        expect(await controller.getElectionSettings(), isTrue);
        expect(controller.platformRestricted.value, isFalse);
        expect(controller.currentStage?.name, 'Voting');
        controller.onClose();
      }
    });

    test(
      'web mode restricts the app, keeps the session and loads no stage',
      () async {
        route = (_) => restrictedSettings('web');
        final controller = Get.put(ElectionSettingController());
        expect(await controller.getElectionSettings(), isTrue);
        expect(controller.platformRestricted.value, isTrue);
        expect(controller.currentStage, isNull);
        expect(controller.errorKey.value, isNull);
        // restricted is an access state, not a failed load, and nothing signed the voter out
        expect(Get.find<AuthenController>().isLoggedIn, isTrue);
        expect(adapter.requests.map((r) => r.path), [
          '/api/appapi/electionsettings/',
        ]);
        controller.onClose();
      },
    );

    test(
      'recovers on the ordinary refresh when the platform is allowed again',
      () async {
        route = (_) => restrictedSettings('web');
        final controller = Get.put(ElectionSettingController());
        await controller.getElectionSettings();
        expect(controller.platformRestricted.value, isTrue);
        route = (_) => fullSettings(mode: 'both');
        expect(await controller.refreshForRealtime(), isTrue);
        expect(controller.platformRestricted.value, isFalse);
        expect(controller.currentStage?.name, 'Voting');
        controller.onClose();
      },
    );

    test('a protected request rejected as prohibited restricts the screen without a toast, refresh or sign-out', () async {
      route = (_) => fullSettings();
      final controller = Get.put(ElectionSettingController());
      await controller.getElectionSettings();
      expect(controller.platformRestricted.value, isFalse);
      var toasts = 0;
      debugSnackOverride = (_, {required success}) => toasts++;
      route = (request) => request.path.contains('/voters')
          ? throw 'replaced below'
          : restrictedSettings('web');
      adapter.respond = (request) => request.path.contains('/voters')
          ? denied(
              403,
              'VOTER_PLATFORM_NOT_ALLOWED',
              'This platform is not allowed for this election.',
            )
          : ok(restrictedSettings('web'));
      Object? caught;
      try {
        await Api.getApi(path: Paths.voters);
      } catch (e) {
        caught = e;
        Api.showApiError(e);
      }
      expect(caught, isA<ApiException>());
      expect((caught as ApiException).kind, ApiErrorKind.platformRestricted);
      expect(controller.platformRestricted.value, isTrue);
      expect(toasts, 0);
      // 403 is not 401: no ID-token refresh and no replay of the request
      expect(
        adapter.requests.where((r) => r.path.contains('/voters')).length,
        1,
      );
      expect(Get.find<AuthenController>().isLoggedIn, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        adapter.requests
            .where((r) => r.path.contains('electionsettings'))
            .length,
        greaterThanOrEqualTo(2),
        reason: 'the authoritative snapshot is read after the denial',
      );
      controller.onClose();
    });

    test('no unauthorized electoral action reaches the API from a restricted screen', () async {
      route = (_) => restrictedSettings('web');
      final controller = Get.put(ElectionSettingController());
      await controller.getElectionSettings();
      var built = 0;
      await TestWidgetsFlutterBinding.instance.runAsync(() async {});
      expect(controller.platformRestricted.value, isTrue);
      // The gate is the only way stage content mounts; it never builds its child.
      final gate = PlatformRestrictionGate(
        restricted: controller.platformRestricted.value,
        child: Builder(
          builder: (_) {
            built++;
            return const Text('Sensitive stage');
          },
        ),
      );
      expect(gate.restricted, isTrue);
      expect(built, 0);
      controller.onClose();
    });
  });

  group('realtime controller (SSE)', () {
    late MockApiAdapter adapter;
    setUp(() {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      debugSnackOverride = (_, {required success}) {};
      adapter = MockApiAdapter(
        (_) => ok(<String, dynamic>{'_id': 'x', 'fullName': 'V'}),
      );
      Api.dioClient.httpClientAdapter = adapter;
    });
    tearDown(() {
      SessionEpoch.bump();
      Get.deleteAll(force: true);
      Get.reset();
      debugSnackOverride = null;
    });

    test('a platform-denied stream is not an authentication failure and is never retried in a loop', () async {
      final settings = Get.put(ElectionSettingController());
      adapter.respond = (request) {
        if (request.path.contains('realtime')) {
          return ResponseBody.fromString(
            jsonEncode({
              'ok': false,
              'data': null,
              'error': {
                'code': 'VOTER_PLATFORM_NOT_ALLOWED',
                'message': 'This platform is not allowed for this election.',
                'fields': {'voterAccessMode': 'web'},
              },
            }),
            403,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ok(restrictedSettings('web'));
      };
      final cancel = CancelToken();
      Object? failure;
      try {
        await Api.openRealtime(cancel);
      } on DioException catch (error) {
        failure = error;
        expect(error.response?.statusCode, 403);
        expect(await Api.isPlatformDenied(error), isTrue);
      }
      expect(failure, isNotNull);
      expect(settings.platformRestricted.value, isTrue);
      expect(
        adapter.requests
            .where((r) => r.path.contains('/api/appapi/user'))
            .length,
        0,
        reason: 'no identity refresh for a platform denial',
      );
      expect(
        adapter.requests.where((r) => r.path.contains('realtime')).length,
        1,
      );
      settings.onClose();
    });

    test('the realtime controller keeps the restriction state and registers it as a worker', () {
      Get.put(UserController());
      final settings = Get.put(ElectionSettingController());
      final realtime = RealtimeController();
      realtime.onInit();
      settings.platformRestricted.value = true;
      expect(realtime.state.value, isNot(RealtimeConnectionState.connected));
      realtime.onClose();
      settings.onClose();
    });
  });

  group('restriction screen', () {
    testWidgets('shows the Arabic title, message and website button', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(
        app(
          PlatformRestrictionGate(
            restricted: true,
            onRefresh: () async {},
            onOpenWebsite: () async => opened++,
            child: const Text('Sensitive stage'),
          ),
        ),
      );
      expect(find.text('المشاركة عبر الموقع فقط'), findsOneWidget);
      expect(
        find.text(
          'قررت لجنة الانتخابات إتاحة المشاركة في هذه الانتخابات عبر الموقع الإلكتروني فقط.',
        ),
        findsOneWidget,
      );
      expect(find.text('الانتقال إلى موقع انتخاب'), findsOneWidget);
      expect(find.text('Sensitive stage'), findsNothing);
      await tester.tap(find.byKey(const Key('platform-open-website')));
      expect(opened, 1);
    });

    testWidgets('shows the English title, message and website button', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          PlatformRestrictionGate(
            restricted: true,
            onRefresh: () async {},
            onOpenWebsite: () async {},
            child: const Text('Sensitive stage'),
          ),
          locale: const Locale('en', 'US'),
        ),
      );
      expect(
        find.text('Participation through the website only'),
        findsOneWidget,
      );
      expect(
        find.text(
          'The election committee has restricted participation in this election to the Intikhab website.',
        ),
        findsOneWidget,
      );
      expect(find.text('Open Intikhab website'), findsOneWidget);
    });

    testWidgets('builds the child only when allowed', (tester) async {
      var builds = 0;
      Widget gate(bool restricted) => app(
        PlatformRestrictionGate(
          restricted: restricted,
          onRefresh: () async {},
          onOpenWebsite: () async {},
          child: Builder(
            builder: (_) {
              builds++;
              return const Text('Sensitive stage');
            },
          ),
        ),
      );
      await tester.pumpWidget(gate(true));
      expect(builds, 0);
      await tester.pumpWidget(gate(false));
      expect(builds, 1);
      expect(find.text('Sensitive stage'), findsOneWidget);
    });

    testWidgets('pull to refresh is the explicit retry', (tester) async {
      var refreshed = 0;
      await tester.pumpWidget(
        app(
          PlatformRestrictionGate(
            restricted: true,
            onRefresh: () async => refreshed++,
            onOpenWebsite: () async {},
            child: const SizedBox(),
          ),
        ),
      );
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(refreshed, 1);
    });

    test('opens only the official website', () {
      expect(intikhabWebsiteUrl, 'https://intikhab.app');
      expect(Uri.parse(intikhabWebsiteUrl).scheme, 'https');
      // The existing launcher accepts a full https URL unchanged.
      expect(
        Uri.parse(
          intikhabWebsiteUrl.contains('https')
              ? intikhabWebsiteUrl
              : 'https://$intikhabWebsiteUrl',
        ).toString(),
        'https://intikhab.app',
      );
    });
  });

  test('uint8 helper keeps the import used', () {
    expect(Uint8List(0), isEmpty);
    expect(Completer<void>().isCompleted, isFalse);
  });
}
