import 'dart:async';
import 'dart:convert';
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
import 'package:election/utils/style/locale.dart';
import 'package:election/utils/style/theme.dart';
import 'package:election/utils/widget/header.dart';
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

/// Serves a 1x1 PNG for paths ending in `good*.png` and 404 for everything else,
/// so an image in a test can really load or really fail.
class _ImageClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _ImageRequest(url.pathSegments.last.startsWith('good'));
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _ImageRequest implements HttpClientRequest {
  _ImageRequest(this.found);
  final bool found;
  @override
  final HttpHeaders headers = _ImageHeaders();
  @override
  Future<HttpClientResponse> close() async => _ImageResponse(found);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _ImageHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _ImageResponse extends Stream<List<int>> implements HttpClientResponse {
  _ImageResponse(this.found);
  final bool found;
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );
  @override
  int get statusCode => found ? HttpStatus.ok : HttpStatus.notFound;
  @override
  int get contentLength => found ? _png.length : 0;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.fromIterable([if (found) _png]).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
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
            child: Directionality(
              textDirection: AppLocale.textDirectionOf(Get.locale!),
              child: ScaffoldMessenger(child: child!),
            ),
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
    expect(
      image.imageUrl,
      resolveMediaUrl('/api/storage/notifications/a.webp'),
    );
    expect(image.fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // F8: a failed image must not be carried over to another notice or image.
  const broken = '/api/storage/voters/broken.png';
  const good = '/api/storage/voters/good.png';

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> refresh(
    WidgetTester tester,
    List<Map<String, dynamic>> notices,
  ) async {
    Api.dioClient.httpClientAdapter = MockApiAdapter(
      (_) => jsonResponse({
        'ok': true,
        'data': notices,
        'meta': {'page': 1, 'pages': 1, 'total': notices.length},
      }),
    );
    await tester.runAsync(
      () => NotificationController.instance.getNotifications(fresh: true),
    );
    await settle(tester);
  }

  /// Exactly the named notices show a decoded picture.
  void expectImagesOn(List<String> titles, List<String> all) {
    for (final title in all) {
      final tile = find.ancestor(
        of: find.text(title),
        matching: find.byType(InkWell),
      );
      final decoded = find.descendant(
        of: tile,
        matching: find.byWidgetPredicate(
          (w) => w is RawImage && w.image != null,
        ),
      );
      expect(
        decoded,
        titles.contains(title) ? findsOneWidget : findsNothing,
        reason: title,
      );
    }
  }

  void imageTest(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      debugNetworkImageHttpClientProvider = _ImageClient.new;
      try {
        await body(tester);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        debugNetworkImageHttpClientProvider = null;
        imageCache.clear();
        imageCache.clearLiveImages();
      }
    });
  }

  imageTest('a failed image does not hide another notice image', (
    tester,
  ) async {
    await pumpInbox(
      tester,
      notices: [
        notice(id: 'a', title: 'Broken', img: broken),
        notice(id: 'b', title: 'Good', img: good),
      ],
    );
    expectImagesOn(['Good'], ['Broken', 'Good']);
  });

  imageTest('a refresh that inserts or reorders notices keeps each image', (
    tester,
  ) async {
    final old = notice(id: 'a', title: 'Broken', img: broken);
    final added = notice(id: 'b', title: 'Good', img: good);
    await pumpInbox(tester, notices: [old]);
    expectImagesOn([], ['Broken']);

    await refresh(tester, [added, old]);
    expectImagesOn(['Good'], ['Good', 'Broken']);

    await refresh(tester, [old, added]);
    expectImagesOn(['Good'], ['Good', 'Broken']);

    await refresh(tester, [added, old]);
    expectImagesOn(['Good'], ['Good', 'Broken']);
  });

  imageTest('a new image reference clears the earlier failure', (tester) async {
    await pumpInbox(
      tester,
      notices: [notice(title: 'Notice', img: broken)],
    );
    expectImagesOn([], ['Notice']);

    await refresh(tester, [notice(title: 'Notice', img: good)]);
    expectImagesOn(['Notice'], ['Notice']);

    await refresh(tester, [notice(title: 'Notice', img: broken)]);
    expectImagesOn([], ['Notice']);
  });

  // Small phones: nothing may overflow, whatever the language, theme or text size.
  final longTitle = 'عنوان تنبيه طويل a long notification title ' * 6;
  final longBody = 'وصف تنبيه طويل a long notification description ' * 25;

  Future<void> scrollToEnd(WidgetTester tester, Finder scrollable) async {
    final position = tester.state<ScrollableState>(scrollable).position;
    for (var i = 0; i < 100 && position.extentAfter > 0; i++) {
      await tester.drag(scrollable, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(position.extentAfter, 0);
  }

  for (final language in ['ar', 'en']) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.3, 2.0, 3.0]) {
        imageTest('$language 320x640 dark=$dark textScale=$scale', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          tester.view.padding = const FakeViewPadding(top: 24);
          // A link, a picture; a broken picture, no link; long text, neither.
          // The old one shows a full date, the widest form of the time.
          await pumpInbox(
            tester,
            language: language,
            dark: dark,
            size: const Size(320, 640),
            notices: [
              {
                ...notice(id: 'linked', title: longTitle, img: good),
                'desc': longBody,
                'url': 'https://example.com',
                'urlType': 'external',
                'createdAt': '2025-11-25T12:00:00.000Z',
              },
              notice(id: 'broken', title: 'Short', img: broken),
              notice(id: 'plain', title: longTitle, desc: longBody),
            ],
          );
          final list = find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first;

          final picture = tester.widget<RawImage>(find.byType(RawImage).first);
          expect(picture.fit, BoxFit.contain);
          expect(
            tester.getSize(find.byType(RawImage).first).height,
            lessThanOrEqualTo(180),
          );

          // The list scrolls to its last notice, which has no link.
          await scrollToEnd(tester, list);
          final last = find.text(longTitle).last;
          await tester.ensureVisible(last);
          await tester.pump();
          await tester.tap(last);
          await tester.pumpAndSettle();

          // Its full text can be read in the dialog, and the dialog closes.
          final dialog = find.byType(AlertDialog);
          final body = find.descendant(
            of: dialog,
            matching: find.text(longBody),
          );
          await scrollToEnd(
            tester,
            find
                .descendant(of: dialog, matching: find.byType(Scrollable))
                .first,
          );
          final close = find.descendant(
            of: dialog,
            matching: find.byType(TextButton),
          );
          expect(
            tester.getBottomLeft(body).dy,
            lessThanOrEqualTo(tester.getTopLeft(close).dy),
          );
          await tester.tap(close);
          await tester.pumpAndSettle();
          expect(dialog, findsNothing);
        });
      }
    }
  }

  for (final language in ['ar', 'en']) {
    testWidgets(
      '$language ordinary screen keeps the header and footer layout',
      (tester) async {
        await pumpInbox(
          tester,
          language: language,
          size: const Size(390, 844),
          frames: 2,
          notices: [
            {...notice(), 'urlType': 'external'},
            {
              ...notice(id: 'n2', title: 'No kind'),
              'urlType': '',
              'createdAt': '2025-11-25T12:00:00.000Z',
            },
          ],
        );
        expect(
          tester.getSize(find.byType(MyAppHeader)).height,
          closeTo(390 * .17 + 7, .01),
        );
        final kind = tester.getCenter(
          find.text(language == 'en' ? 'External link' : 'رابط خارجي'),
        );
        final time = tester.getCenter(
          find.text(language == 'en' ? 'Now' : 'الآن'),
        );
        expect(kind.dy, closeTo(time.dy, 1));
        expect(kind.dx < time.dx, language == 'en');
        // Without a kind label the time stays at the end of its line.
        double endEdge(String text) => language == 'en'
            ? tester.getBottomRight(find.text(text)).dx
            : tester.getBottomLeft(find.text(text)).dx;
        expect(
          endEdge('25/11/2025'),
          closeTo(endEdge(language == 'en' ? 'Now' : 'الآن'), .5),
        );
      },
    );
  }
}
