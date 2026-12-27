import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/env.dart';
import 'package:election/localization/translate.dart';
import 'package:election/media_url.dart';
import 'package:election/screens/more/notification.dart';
import 'package:election/utils/style/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/mock_api.dart';

class _Theme extends ThemeSettingController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    Get.testMode = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );
    Get.put<AuthenController>(MockAuth());
    Get.put<ThemeSettingController>(_Theme());
    Get.put(VoterController());
    Get.put(ElectionSettingController());
    Get.put(NotificationController());
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    SessionEpoch.bump();
    Get.reset();
  });

  Future<void> waitForImageCount(WidgetTester tester, int count) async {
    for (var i = 0; i < 25; i++) {
      if (find.byKey(const ValueKey('notification-image')).evaluate().length ==
          count) {
        return;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final language in ['en', 'ar']) {
    for (final empty in [true, false]) {
      testWidgets('$language inbox ${empty ? 'empty' : 'populated'}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(900, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final english = language == 'en';
        final now = DateTime.now();
        final ages = [
          Duration.zero,
          const Duration(minutes: 10),
          const Duration(hours: 2),
          const Duration(days: 3),
        ];
        final notices = empty
            ? <Map<String, dynamic>>[]
            : List.generate(
                ages.length,
                (index) => {
                  '_id': '$index',
                  'title': '',
                  'desc': '',
                  'createdAt': now.subtract(ages[index]).toIso8601String(),
                  'urlType': index.isEven ? 'internal' : 'external',
                },
              );
        Api.dioClient.httpClientAdapter = MockApiAdapter(
          (_) => jsonResponse({
            'ok': true,
            'data': notices,
            'meta': {'page': 1, 'pages': 1, 'total': notices.length},
          }),
        );
        await tester.runAsync(
          () => NotificationController.instance.getNotifications(),
        );
        await tester.pumpWidget(
          GetMaterialApp(
            translations: LocaleString(),
            locale: english
                ? const Locale('en', 'US')
                : const Locale('ar', 'SD'),
            builder: (context, child) => Theme(
              data: ThemeSettingController.instance.theme.value,
              child: Localizations.override(
                context: context,
                delegates: const [GlobalMaterialLocalizations.delegate],
                child: ScaffoldMessenger(child: child!),
              ),
            ),
            home: const NotificationsScreen(),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.text(english ? 'Notifications' : 'التنبيهات'),
          findsOneWidget,
        );
        if (empty) {
          expect(
            find.text(english ? 'No notifications' : 'لا توجد تنبيهات'),
            findsOneWidget,
          );
          expect(
            find.text(
              english
                  ? 'New notifications will appear here.'
                  : 'عند وصول أي تنبيهات جديدة ستظهر هنا',
            ),
            findsOneWidget,
          );
        } else {
          expect(
            find.text(english ? 'Notifications: 4' : 'لديك 4 تنبيه'),
            findsOneWidget,
          );
          expect(
            find.text(english ? 'Untitled' : 'بدون عنوان'),
            findsNWidgets(4),
          );
          expect(
            find.text(
              english ? 'No notification content' : 'لا يوجد محتوى للتنبيه',
            ),
            findsNWidgets(4),
          );
          for (final label
              in english
                  ? [
                      'Now',
                      '10 min ago',
                      '2 h ago',
                      '3 days ago',
                      'App link',
                      'External link',
                    ]
                  : [
                      'الآن',
                      'منذ 10 دقيقة',
                      'منذ 2 ساعة',
                      'منذ 3 يوم',
                      'رابط داخل التطبيق',
                      'رابط خارجي',
                    ]) {
            expect(find.text(label), findsWidgets);
          }
        }
        expect(find.byKey(const ValueKey('notification-image')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  test('notification storage images stay on the public media path', () {
    final url = resolveMediaUrl('/api/storage/notifications/notice.webp');
    expect(url, '${Env.baseUrl}/api/storage/notifications/notice.webp');
    expect(isPrivateMedia(url), isFalse);
    expect(resolveMediaUrl('javascript:alert(1)'), '');
    expect(resolveMediaUrl(''), '');
  });

  Future<void> pumpInbox(
    WidgetTester tester, {
    required List<Map<String, dynamic>> notices,
    String language = 'en',
    bool dark = false,
    Size size = const Size(900, 2400),
    int frames = 8,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (dark) {
      ThemeSettingController.instance.theme.value = AppTheme.darkTheme;
    }
    Api.dioClient.httpClientAdapter = MockApiAdapter(
      (_) => jsonResponse({
        'ok': true,
        'data': notices,
        'meta': {'page': 1, 'pages': 1, 'total': notices.length},
      }),
    );
    await tester.runAsync(
      () => NotificationController.instance.getNotifications(),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        translations: LocaleString(),
        locale: language == 'en'
            ? const Locale('en', 'US')
            : const Locale('ar', 'SD'),
        builder: (context, child) => Theme(
          data: ThemeSettingController.instance.theme.value,
          child: Localizations.override(
            context: context,
            delegates: const [GlobalMaterialLocalizations.delegate],
            child: ScaffoldMessenger(child: child!),
          ),
        ),
        home: const NotificationsScreen(),
      ),
    );
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Map<String, dynamic> notice({
    String id = 'n1',
    String title = 'Notice title',
    String desc = 'Notice body',
    Object? img,
  }) => {
    '_id': id,
    'title': title,
    'desc': desc,
    'createdAt': DateTime.now().toIso8601String(),
    'urlType': 'internal',
    'img': ?img,
  };

  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      for (final size in [const Size(390, 2400), const Size(1024, 2400)]) {
        testWidgets(
          '$language image inbox dark=$dark ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
            await pumpInbox(
              tester,
              language: language,
              dark: dark,
              size: size,
              notices: [
                notice(id: 'missing'),
                notice(id: 'empty', img: ''),
                notice(id: 'blank', img: '   '),
                notice(id: 'invalid', img: 'javascript:alert(1)'),
              ],
            );

            expect(find.text('Notice title'), findsNWidgets(4));
            expect(find.text('Notice body'), findsNWidgets(4));
            expect(
              find.text(language == 'en' ? 'App link' : 'رابط داخل التطبيق'),
              findsWidgets,
            );
            expect(
              find.byKey(const ValueKey('notification-image')),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }
  }

  testWidgets('hides a notification image that fails to load', (tester) async {
    await pumpInbox(
      tester,
      notices: [
        notice(
          title: 'Broken image notice',
          desc: 'Body stays visible',
          img: 'https://example.invalid/missing-hide.png',
        ),
      ],
    );
    expect(find.text('Broken image notice'), findsOneWidget);
    expect(find.text('Body stays visible'), findsOneWidget);
    await waitForImageCount(tester, 0);
    expect(find.byKey(const ValueKey('notification-image')), findsNothing);
    expect(find.text('Broken image notice'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows a valid notification image reference', (tester) async {
    await pumpInbox(
      tester,
      frames: 1,
      notices: [
        notice(
          title: 'Image notice',
          desc: 'Has a picture',
          img: '/api/storage/notifications/a.webp',
        ),
      ],
    );
    expect(find.text('Image notice'), findsOneWidget);
    expect(find.text('Has a picture'), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-image')), findsOneWidget);
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.imageUrl, resolveMediaUrl('/api/storage/notifications/a.webp'));
    expect(image.fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
