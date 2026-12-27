import 'dart:io';

import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/screens/more/notification.dart';
import 'package:election/session.dart';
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

  Map<String, dynamic> notice({
    required String id,
    required String title,
    Object? img,
  }) => {
    '_id': id,
    'title': title,
    'desc': 'Body',
    'createdAt': DateTime.now().toIso8601String(),
    'urlType': 'internal',
    'img': ?img,
  };

  testWidgets('failed image state is reused after a refresh inserts a new first notice', (
    tester,
  ) async {
    Future<void> load(List<Map<String, dynamic>> notices) async {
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
    }

    await load([
      notice(
        id: 'broken',
        title: 'Broken first',
        img: 'https://example.invalid/missing-hide.png',
      ),
    ]);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: LocaleString(),
        locale: const Locale('en', 'US'),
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 25; i++) {
      if (find.byKey(const ValueKey('notification-image')).evaluate().isEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Broken first'), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-image')), findsNothing);

    await load([
      notice(
        id: 'valid',
        title: 'Valid replacement',
        img: '/api/storage/notifications/a.webp',
      ),
    ]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final images = find.byKey(const ValueKey('notification-image')).evaluate().length;
    expect(find.text('Valid replacement'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await load([
      notice(
        id: 'valid',
        title: 'Valid replacement',
        img: '/api/storage/notifications/a.webp',
      ),
    ]);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: LocaleString(),
        locale: const Locale('en', 'US'),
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final reopened = find.byKey(const ValueKey('notification-image')).evaluate().length;
    // ignore: avoid_print
    print('F8 afterRefresh=$images afterReopen=$reopened');
    expect(
      images,
      1,
      reason: 'observed notification-image count after refresh: $images; after reopen: $reopened',
    );
  });
}
