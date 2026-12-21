// INTIKHAB-PROFILE-UPDATE-FIX-01: the profile screen itself (widgets, not just
// the controller): bio validation gate, save button state, avatar URL
// resolution. Backend traffic is a controlled in-memory fake.
import 'dart:async';

import 'package:dio/dio.dart' show RequestOptions;
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/env.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/home/stages/stages/widget/candidate_details_screen.dart';
import 'package:election/screens/more/profile/user_setting.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;

import 'support/mock_api.dart';

class _Theme extends ThemeSettingController {
  // The real controller reads GetStorage here, which tests do not initialise.
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockApiAdapter adapter;
  late List<RequestOptions> patches;
  late Map<String, dynamic> server;
  Completer<void>? gate;
  late List<({String text, bool success})> snacks;

  setUp(() {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    Get.put<ThemeSettingController>(_Theme());
    Get.put<VoterController>(VoterController());
    snacks = [];
    debugSnackOverride = (text, {required success}) =>
        snacks.add((text: text, success: success));
    patches = [];
    gate = null;
    server = {
      '_id': 'member',
      'fullName': 'Member',
      'bio': 'Existing biography',
    };
    adapter = MockApiAdapter((r) async {
      if (r.method == 'PATCH') {
        await gate?.future;
        patches.add(r);
        server = {...server, ...Map<String, dynamic>.from(r.data as Map)};
        return ok({'_id': 'member'});
      }
      return ok(Map<String, dynamic>.of(server));
    });
    Api.dioClient.httpClientAdapter = adapter;
  });
  tearDown(() {
    SessionEpoch.bump();
    Get.reset();
    debugSnackOverride = null;
  });

  /// Lets real async work (the mocked API) and frames alternate; the focused
  /// text field's blinking cursor means `pumpAndSettle` would never settle.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openScreen(
    WidgetTester tester, {
    Widget home = const UserSettings(),
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final user = Get.put(UserController());
    await tester.runAsync(user.getUserProfile);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: LocaleString(),
        locale: const Locale('en', 'US'),
        fallbackLocale: const Locale('ar', 'SD'),
        // Same shell as lib/main.dart: the app's widgets are material_ui's.
        builder: (context, child) => Theme(
          data: ThemeSettingController.instance.theme.value,
          child: Localizations.override(
            context: context,
            delegates: const [GlobalMaterialLocalizations.delegate],
            child: ScaffoldMessenger(child: child!),
          ),
        ),
        home: home,
      ),
    );
    await settle(tester);
  }

  /// The test HTTP stack answers every image request with 400. That is not
  /// what is being tested, so only this exception type is tolerated, and only
  /// until the returned function restores the original handler.
  void Function() tolerateImageErrors() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exception.runtimeType.toString() ==
          'NetworkImageLoadException') {
        return;
      }
      previous?.call(details);
    };
    return () => FlutterError.onError = previous;
  }

  Finder saveButton() => find.byType(ElevatedButton);

  testWidgets(
    'shows the saved biography and resolves the relative avatar URL',
    (tester) async {
      server['photoURL'] = '/api/storage/photos/p.webp';
      final restore = tolerateImageErrors();
      await openScreen(tester);
      expect(find.text('Existing biography'), findsOneWidget);

      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      final image = avatar.backgroundImage as NetworkImage;
      expect(image.url, '${Env.baseUrl}/api/storage/photos/p.webp');
      restore();
    },
  );

  testWidgets('a biography shorter than 10 characters blocks the save', (
    tester,
  ) async {
    await openScreen(tester);
    await tester.enterText(find.byType(TextFormField), 'short');
    await tester.tap(saveButton());
    await settle(tester);
    expect(patches, isEmpty);
    expect(find.byType(TextFormField), findsOneWidget);
    // The field reports the validation error inline.
    expect(
      find.descendant(
        of: find.byType(TextFormField),
        matching: find.byType(Text),
      ),
      findsWidgets,
    );
    expect(UserController.instance.isSaving.value, isFalse);
  });

  testWidgets('a valid edit saves once; the button is disabled while saving', (
    tester,
  ) async {
    await openScreen(tester);
    await tester.enterText(find.byType(TextFormField), 'A brand new biography');
    gate = Completer<void>();

    await tester.tap(saveButton());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    expect(UserController.instance.isSaving.value, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<ElevatedButton>(saveButton()).onPressed, isNull);

    // Further taps while saving do nothing.
    await tester.tap(saveButton(), warnIfMissed: false);
    await tester.pump();

    gate!.complete();
    await settle(tester);

    expect(patches, hasLength(1));
    expect(patches.single.data, {
      '_id': 'member',
      'bio': 'A brand new biography',
    });
    expect(UserController.instance.isSaving.value, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.widget<ElevatedButton>(saveButton()).onPressed, isNotNull);
    expect(snacks.single.success, isTrue);
  });

  testWidgets(
    'the clear button empties the biography, which can then be saved',
    (tester) async {
      server['photoURL'] = '/api/storage/photos/p.webp';
      final restore = tolerateImageErrors();
      await openScreen(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(TextFormField),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pump();
      expect(UserController.instance.bioController.text, isEmpty);
      await tester.tap(saveButton());
      await settle(tester);
      expect(patches.single.data, {'_id': 'member', 'bio': ''});
      expect(server['photoURL'], '/api/storage/photos/p.webp');
      restore();
    },
  );

  testWidgets(
    'a voter without a biography sees an empty editor, not the placeholder',
    (tester) async {
      server.remove('bio');
      await openScreen(tester);
      expect(find.text(kNoBioPlaceholder), findsNothing);
      expect(UserController.instance.bioController.text, isEmpty);
    },
  );

  testWidgets(
    'the photo options sheet opens and its three actions are usable',
    (tester) async {
      await openScreen(tester);
      await tester.tap(find.byIcon(Icons.edit));
      await settle(tester);

      // Regression: the sheet used to throw "No Material widget found" (ListTile).
      expect(tester.takeException(), isNull);
      // The CV tile behind the sheet plus the sheet's three actions.
      expect(find.byType(ListTile), findsNWidgets(4));
      expect(find.byIcon(Icons.photo_library_outlined), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);

      // "Remove photo" closes the sheet and clears the photograph.
      UserController.instance.avatarUrl.value = '/api/storage/photos/p.webp';
      await tester.tap(find.byIcon(Icons.delete_outline));
      await settle(tester);
      expect(find.byType(ListTile), findsOneWidget);
      expect(UserController.instance.avatarUrl.value, isEmpty);
    },
  );

  group('candidate details screen shows the voter\'s CV', () {
    VotersModel candidate(Map<String, dynamic> extra) =>
        VotersModel.fromJson({'_id': 'c1', 'fullName': 'Candidate', ...extra});

    testWidgets('with a CV: the open button, not "no CV"', (tester) async {
      await openScreen(
        tester,
        home: CandidateDetailsScreen(
          voter: candidate({'cv': '/api/storage/c.pdf', 'bio': 'Bio text'}),
        ),
      );
      expect(find.text('open_cv'.tr), findsOneWidget);
      expect(find.text('no_cv_uploaded'.tr), findsNothing);
      expect(find.text('Bio text'), findsOneWidget);
    });

    testWidgets('without a CV: the "no CV" message', (tester) async {
      await openScreen(
        tester,
        home: CandidateDetailsScreen(voter: candidate({'bio': 'Bio text'})),
      );
      expect(find.text('open_cv'.tr), findsNothing);
      expect(find.text('no_cv_uploaded'.tr), findsOneWidget);
    });
  });
}
