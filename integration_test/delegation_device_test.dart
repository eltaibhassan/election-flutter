// Device-level check of the delegation UI on an emulator/simulator. The API is
// a local mock (no network, no production backend, no Firebase): it verifies
// the real rendering, RTL layout, bottom sheet, keyboard input and the
// submit flow on a device.
//
//   flutter test integration_test/delegation_device_test.dart -d <device>
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/delegation.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/screens/delegations/delegation_sheet.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:image_picker/image_picker.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart' as mui;
// GetMaterialApp's shell requires Flutter Material, not material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../test/support/mock_api.dart';

class _Theme extends ThemeSettingController {
  @override
  Future<void> initSetting() async {}
}

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Widget _app(Widget home, Locale locale) => GetMaterialApp(
  translations: LocaleString(),
  locale: locale,
  supportedLocales: const [Locale('ar', 'SD'), Locale('en', 'US')],
  localizationsDelegates: const [
    mui.GlobalMaterialLocalizations.delegate,
    flutter_l10n.GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    // ignore: deprecated_member_use
    flutter_l10n.GlobalMaterialLocalizations.delegate,
    // ignore: deprecated_member_use
    flutter_l10n.GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, page) => mui.Theme(
    data: mui.ThemeData(),
    child: Localizations.override(
      context: context,
      delegates: const [mui.GlobalMaterialLocalizations.delegate],
      child: Directionality(
        textDirection: locale.languageCode == 'ar'
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: mui.ScaffoldMessenger(child: page!),
      ),
    ),
  ),
  home: mui.Scaffold(body: home),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('ar', 'SD'), Locale('en', 'US')]) {
    testWidgets('device (${locale.languageCode}): blocked voter delegates', (
      tester,
    ) async {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      Get.put<ThemeSettingController>(_Theme());
      Get.put(UserController());
      Get.put(ElectionSettingController());
      Get.put(VoterController());
      final delegations = Get.put(DelegationController());
      Get.updateLocale(locale);
      debugSnackOverride = (_, {required success}) {};

      final calls = <String>[];
      Api.dioClient.httpClientAdapter = MockApiAdapter((o) {
        calls.add('${o.method} ${o.path}');
        if (o.path.endsWith('/storage/')) {
          return jsonResponse({
            'ok': true,
            'fileUrl': '/api/storage/delegations/doc.webp',
          });
        }
        if (o.method == 'POST') return ok({'_id': 'n', 'status': 'pending'});
        return ok({
          'asPrincipal': [],
          'asProxy': [],
          'settings': {'enabled': true},
          'access': {'canRequest': false},
        });
      });

      final stage = StageModel(
        name: 'Voting',
        startDate: 0,
        endDate: 9999999999999,
        enabled: true,
        attendRequired: true,
      );
      final file = File('${Directory.systemTemp.path}/delegation-device.png')
        ..writeAsBytesSync(Uint8List.fromList(_png));

      await tester.pumpWidget(
        _app(
          StageAttendanceGuard(
            stage: stage,
            attendedStatus: AttendedStatus.notAttended,
            blockedAction: const DelegateVoterButton(),
            builder: (_) => const Text('Ballot'),
          ),
          locale,
        ),
      );
      expect(find.text('Ballot'), findsNothing);
      expect(find.text('attend_required'.tr), findsOneWidget);
      expect(find.text('delegate_a_voter'.tr), findsOneWidget);

      // The real button opens the real sheet; drive it with the picker stubbed.
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => mui.ElevatedButton(
              onPressed: () => mui.showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) =>
                    DelegationSheet(picker: () async => XFile(file.path)),
              ),
              child: const Text('open'),
            ),
          ),
          locale,
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(mui.TextFormField), '55123456');
      await tester.tap(find.byKey(const Key('delegation-pick-image')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('delegation-preview')), findsOneWidget);
      await tester.tap(find.byKey(const Key('delegation-submit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('delegation-success')), findsOneWidget);
      expect(find.text('delegation_submitted'.tr), findsOneWidget);
      expect(calls.where((c) => c.startsWith('POST')).length, 2);
      expect(delegations.isSubmitting.value, isFalse);

      Get.reset();
      debugSnackOverride = null;
    });
  }

  testWidgets('device: participation identity and statuses render', (
    tester,
  ) async {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    Get.put<ThemeSettingController>(_Theme());
    Get.put(UserController());
    Get.put(ElectionSettingController());
    final c = Get.put(DelegationController());
    Get.put(ElectoralProfileController());
    Get.updateLocale(const Locale('ar', 'SD'));
    c.data.value = MyDelegationsResponse.fromJson({
      'asPrincipal': [
        {
          '_id': 'd1',
          'status': 'rejected',
          'createdAt': '2026-12-20T10:00:00.000Z',
          'rejectionReason': 'صورة غير واضحة',
          'revocationReason': '',
          'documentUrl': '',
          'proxy': {'_id': 'p', 'fullName': 'علي', 'phone': '+97455123456'},
        },
      ],
      'asProxy': [
        {
          '_id': 'dA',
          'status': 'approved',
          'availability': {'usable': true, 'reason': null},
          'principal': {'_id': 'pa', 'fullName': 'سارة'},
        },
      ],
      'settings': {'enabled': true},
      'access': {'canRequest': true, 'proxyCanActNow': true},
    });
    await tester.pumpWidget(
      _app(
        const Column(children: [ElectoralProfileSheet(), DelegationsSection()]),
        const Locale('ar', 'SD'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ملفي الشخصي'), findsOneWidget);
    expect(find.text('ملف بالوكالة'), findsOneWidget);
    expect(find.text('سارة'), findsWidgets);
    expect(find.textContaining('صورة غير واضحة'), findsOneWidget);
    expect(find.byKey(const Key('delegation-new-request')), findsOneWidget);
    Get.reset();
  });

  // -------------------------------------------------------------------------
  // INTIKHAB-DELEGATIONS-02: the complete workflow on a device, against a
  // stateful in-memory server that applies the same rules as the backend:
  // approved status is never changed by attendance; the delegation is usable
  // only while the principal is absent and the proxy present; a completed
  // ballot is preserved and cannot be repeated.
  for (final locale in const [Locale('ar', 'SD'), Locale('en', 'US')]) {
    testWidgets(
      'device (${locale.languageCode}): delegation lifecycle with attendance changes',
      (tester) async {
        Get.testMode = true;
        Get.put<AuthenController>(MockAuth());
        Get.put<ThemeSettingController>(_Theme());
        Get.put(UserController());
        Get.put(ElectionSettingController());
        Get.put(VoterController());
        final c = Get.put(DelegationController());
        final p = Get.put(ElectoralProfileController());
        Get.updateLocale(locale);
        final snacks = <String>[];
        debugSnackOverride = (d, {required success}) => snacks.add(d);

        // ---- the fake server ------------------------------------------------
        var viewer = 'principal'; // who is signed in on this device
        var principalAttended = false;
        var proxyAttended = false;
        String? status; // null | pending | approved
        var ballots = 0;
        final posts = <String>[];

        Map<String, dynamic> availability() {
          if (principalAttended) {
            return {'usable': false, 'reason': 'DELEGATION_PRINCIPAL_PRESENT'};
          }
          if (!proxyAttended) {
            return {'usable': false, 'reason': 'DELEGATION_PROXY_NOT_ATTENDED'};
          }
          return {'usable': true, 'reason': null};
        }

        Api.dioClient.httpClientAdapter = MockApiAdapter((o) {
          if (o.path.endsWith('/storage/')) {
            return jsonResponse({
              'ok': true,
              'fileUrl': '/api/storage/delegations/doc.webp',
            });
          }
          if (o.path.endsWith('/delegations/') && o.method == 'POST') {
            posts.add('delegation');
            status = 'pending';
            return ok({'_id': 'd1', 'status': 'pending'});
          }
          if (o.path.endsWith('/delegations/') && o.method == 'GET') {
            final mine = viewer == 'principal' && status != null;
            final assigned = viewer == 'proxy' && status == 'approved';
            return ok({
              'asPrincipal': mine
                  ? [
                      {
                        '_id': 'd1',
                        'status': status,
                        'createdAt': '2026-12-20T10:00:00.000Z',
                        'rejectionReason': '',
                        'revocationReason': '',
                        'documentUrl': '',
                        if (status == 'approved')
                          'availability': availability(),
                        'proxy': {
                          '_id': 'x',
                          'fullName': 'Proxy',
                          'phone': '+97455123456',
                        },
                      },
                    ]
                  : [],
              'asProxy': assigned
                  ? [
                      {
                        '_id': 'd1',
                        'status': 'approved',
                        'availability': availability(),
                        'principal': {'_id': 'p', 'fullName': 'Alice'},
                      },
                    ]
                  : [],
              'settings': {'enabled': true, 'open': true},
              'access': {'canRequest': false, 'proxyCanActNow': proxyAttended},
            });
          }
          if (o.path.endsWith('/voting/') && o.method == 'POST') {
            posts.add('vote');
            final body = (o.data as Map).cast<String, dynamic>();
            if (body.containsKey('delegationId')) {
              if (status != 'approved') {
                return denied(
                  403,
                  'DELEGATION_NOT_USABLE',
                  'delegation_not_usable',
                );
              }
              if (principalAttended) {
                return denied(
                  403,
                  'DELEGATION_PRINCIPAL_PRESENT',
                  'delegation_principal_present',
                );
              }
              if (!proxyAttended) {
                return denied(
                  403,
                  'DELEGATION_PROXY_NOT_ATTENDED',
                  'delegation_proxy_not_attended',
                );
              }
            }
            if (ballots >= 1) {
              return denied(400, 'ALREADY_VOTED', 'you_have_already_voted');
            }
            ballots++;
            return jsonResponse({
              'ok': true,
              'data': {'_id': 'b'},
            }, status: 201);
          }
          return denied(404, 'NOT_FOUND', 'unexpected ${o.method} ${o.path}');
        });

        final file = File('${Directory.systemTemp.path}/delegation-flow.png')
          ..writeAsBytesSync(Uint8List.fromList(_png));

        // 1. The absent principal submits a delegation request.
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => mui.ElevatedButton(
                onPressed: () => mui.showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) =>
                      DelegationSheet(picker: () async => XFile(file.path)),
                ),
                child: const Text('open'),
              ),
            ),
            locale,
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(mui.TextFormField), '55123456');
        await tester.tap(find.byKey(const Key('delegation-pick-image')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('delegation-submit')));
        // Upload + request go through the mocked HTTP layer; a slower device needs a moment.
        for (var i = 0; i < 20 && status != 'pending'; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('delegation-success')), findsOneWidget);
        expect(status, 'pending');

        // 2-3. The committee approves; the proxy is still absent.
        status = 'approved';
        c.resetSession();
        p.resetSession();
        viewer = 'proxy';
        await c.fetch();
        await tester.pumpWidget(
          _app(
            const Column(
              children: [ElectoralProfileSheet(), ActiveProfileBanner()],
            ),
            locale,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('delegation_unavailable_proxy_absent'.tr),
          findsOneWidget,
        );
        // 4. Delegated participation is blocked: the profile cannot be chosen.
        await tester.tap(
          find.byKey(const Key('profile-d1')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(p.selectedDelegationId.value, isNull);

        // 5-6. The proxy becomes present: the profile becomes available.
        proxyAttended = true;
        await c.fetch();
        await tester.pumpAndSettle();
        expect(
          find.text('delegation_unavailable_proxy_absent'.tr),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('profile-d1')));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(p.selectedDelegationId.value, 'd1');
        expect(p.blocked, isFalse);
        // The persistent banner names the voter and offers the way back.
        expect(find.byKey(const Key('active-profile-banner')), findsOneWidget);
        expect(
          find.text('electoral_profile_banner'.trParams({'name': 'Alice'})),
          findsOneWidget,
        );

        // 7. The proxy completes the action for the principal.
        final voted = await VoterController.instance.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            ...p.delegationFields,
          },
        );
        expect(voted, VoteSubmitOutcome.recorded);
        expect(ballots, 1);
        expect(p.selectedDelegationId.value, 'd1'); // not switched afterwards

        // 8-9. The principal becomes present: delegated participation stops,
        // the profile stays selected but blocked, with the reason.
        principalAttended = true;
        await c.fetch();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('active-profile-reason')), findsOneWidget);
        expect(
          find.textContaining('delegation_unavailable_principal_present'.tr),
          findsWidgets,
        );
        final sentBefore = posts.length;
        expect(p.selectedDelegationId.value, 'd1');
        expect(p.blocked, isTrue);
        final refused = await VoterController.instance.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            'delegationId': 'd1',
          },
        );
        expect(refused, VoteSubmitOutcome.rejected);
        expect(
          posts.length,
          sentBefore,
          reason: 'nothing is sent while blocked',
        );

        // 10. The completed ballot is intact and the status is untouched.
        expect(ballots, 1);
        expect(status, 'approved');

        // 11-12. Principal absent again: usable again, but the right was
        // already exercised: the duplicate is refused by the server.
        principalAttended = false;
        await c.fetch();
        await tester.pumpAndSettle();
        expect(p.blocked, isFalse);
        final duplicate = await VoterController.instance.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            ...p.delegationFields,
          },
        );
        expect(duplicate, VoteSubmitOutcome.alreadyVoted);
        expect(ballots, 1);

        // The voter returns to their own profile only by choosing to.
        await tester.tap(find.byKey(const Key('profile-return')));
        await tester.pumpAndSettle();
        expect(p.selectedDelegationId.value, isNull);

        Get.reset();
        debugSnackOverride = null;
      },
    );
  }
}
