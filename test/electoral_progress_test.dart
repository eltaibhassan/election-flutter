import 'dart:ui' show SemanticsRole;

import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/delegation.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/electoral_progress.dart';
import 'package:election/screens/home/stages/stages/07-voting/voting_progress.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/electoral_progress.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
// GetMaterialApp uses Flutter's Material shell.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as f;
import 'package:flutter_localizations/flutter_localizations.dart' as l10n;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' as mui;

class _Settings extends ElectionSettingController {
  final value = Rxn<ElectionSettingModel>();
  final loading = false.obs;
  @override
  ElectionSettingModel? get electionSettings => value.value;
  @override
  bool get isLoading => loading.value;
}

f.Widget app(
  f.Widget child, {
  bool dark = false,
  String language = 'en',
  bool reduceMotion = false,
}) => GetMaterialApp(
  translations: LocaleString(),
  locale: f.Locale(language, language == 'ar' ? 'SD' : 'US'),
  supportedLocales: const [f.Locale('ar', 'SD'), f.Locale('en', 'US')],
  localizationsDelegates: const [
    mui.GlobalMaterialLocalizations.delegate,
    l10n.GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    // ignore: deprecated_member_use
    l10n.GlobalMaterialLocalizations.delegate,
    // ignore: deprecated_member_use
    l10n.GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, page) => mui.Theme(
    data: mui.ThemeData(
      brightness: dark ? mui.Brightness.dark : mui.Brightness.light,
      colorScheme: mui.ColorScheme.fromSeed(
        seedColor: const mui.Color(0xff478cb5),
        brightness: dark ? mui.Brightness.dark : mui.Brightness.light,
      ),
    ),
    child: f.MediaQuery(
      data: f.MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: f.Directionality(
        textDirection: language == 'ar'
            ? f.TextDirection.rtl
            : f.TextDirection.ltr,
        child: page!,
      ),
    ),
  ),
  home: mui.Scaffold(body: f.SingleChildScrollView(child: child)),
);

/// Profile switches re-fetch the delegations: no network in widget tests.
class _NoNetworkDelegations extends DelegationController {
  @override
  Future<bool> refreshNow() async => true;
}

void main() {
  setUp(() {
    Get.reset();
    debugSnackOverride = (_, {required bool success}) {};
  });
  tearDown(() {
    debugSnackOverride = null;
    Get.reset();
  });

  group('progress calculations and localization', () {
    for (final counts in const [
      [0, 10, 0],
      [4, 10, 40],
      [10, 10, 100],
      [14, 10, 100],
    ]) {
      test('${counts[0]} of ${counts[1]} is clamped to ${counts[2]}%', () {
        final progress = ElectoralProgressValue.fromCounts(
          counts[0],
          counts[1],
        )!;
        expect(progress.fraction * 100, counts[2]);
        expect(progress.used, counts[0]);
        expect(progress.complete, counts[0] >= counts[1]);
      });
    }
    test(
      'missing, zero, negative, fractional and non-finite data stays unknown',
      () {
        for (final counts in <List<num?>>[
          [null, 10],
          [4, null],
          [0, 0],
          [1, -1],
          [-1, 10],
          [1, 2.5],
          [double.nan, 10],
          [1, double.infinity],
        ]) {
          expect(
            ElectoralProgressValue.fromCounts(counts[0], counts[1]),
            isNull,
          );
        }
      },
    );
    test('Arabic and English digits', () {
      expect(progressNumber(1234, 'ar'), '١٢٣٤');
      expect(progressNumber(1234, 'en'), '1234');
    });
  });

  group('progress UI', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets(
          '$language, dark=$dark: count, direction, theme color and progress semantics',
          (tester) async {
            final semantics = tester.ensureSemantics();
            await tester.pumpWidget(
              app(
                const ElectoralProgress(
                  label: 'Allowance',
                  usedCount: 4,
                  maxCount: 10,
                ),
                dark: dark,
                language: language,
              ),
            );
            await tester.pumpAndSettle();
            final label = language == 'ar' ? '٤ من ١٠' : '4 of 10';
            expect(find.text(label), findsOneWidget);
            final bar = tester.widget<mui.LinearProgressIndicator>(
              find.byType(mui.LinearProgressIndicator),
            );
            expect(bar.value, 0.4);
            expect(bar.minHeight, 7);
            final context = tester.element(find.byType(ElectoralProgress));
            expect(bar.color, mui.Theme.of(context).colorScheme.primary);
            expect(
              f.Directionality.of(context),
              language == 'ar' ? f.TextDirection.rtl : f.TextDirection.ltr,
            );
            final data = tester
                .getSemantics(find.byType(mui.LinearProgressIndicator))
                .getSemanticsData();
            expect(data.label, 'Allowance: $label');
            expect(data.value, '40');
            expect(data.role, SemanticsRole.progressBar);
            semantics.dispose();
          },
        );
      }
    }
    testWidgets(
      'maximum and legacy over-limit values turn green while keeping the actual count',
      (tester) async {
        for (final used in [10, 14]) {
          await tester.pumpWidget(
            app(
              ElectoralProgress(
                label: 'Allowance',
                usedCount: used,
                maxCount: 10,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final bar = tester.widget<mui.LinearProgressIndicator>(
            find.byType(mui.LinearProgressIndicator),
          );
          expect(bar.value, 1);
          expect(bar.color, mui.Colors.green.shade700);
          expect(find.text('$used of 10'), findsOneWidget);
        }
      },
    );
    testWidgets(
      'loading and unavailable metadata do not display stale numeric counts',
      (tester) async {
        await tester.pumpWidget(
          app(
            const ElectoralProgress(
              label: 'Allowance',
              usedCount: 4,
              maxCount: 10,
              loading: true,
            ),
          ),
        );
        expect(find.text('Loading…'), findsOneWidget);
        expect(
          tester
              .widget<mui.LinearProgressIndicator>(
                find.byType(mui.LinearProgressIndicator),
              )
              .value,
          isNull,
        );
        for (final widget in const [
          ElectoralProgress(label: 'Allowance'),
          ElectoralProgress(label: 'Allowance', usedCount: 0, maxCount: 0),
          ElectoralProgress(
            label: 'Allowance',
            usedCount: 4,
            maxCount: 10,
            unavailable: true,
          ),
        ]) {
          await tester.pumpWidget(app(widget));
          expect(find.text('Progress unavailable'), findsOneWidget);
          expect(find.byType(mui.LinearProgressIndicator), findsNothing);
          expect(find.text('4 of 10'), findsNothing);
        }
      },
    );
    testWidgets('animates progress and respects reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const ElectoralProgress(
            label: 'Allowance',
            usedCount: 4,
            maxCount: 10,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        app(
          const ElectoralProgress(
            label: 'Allowance',
            usedCount: 9,
            maxCount: 10,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 125));
      final value = tester
          .widget<mui.LinearProgressIndicator>(
            find.byType(mui.LinearProgressIndicator),
          )
          .value!;
      expect(value, greaterThan(0.4));
      expect(value, lessThan(0.9));
      expect(find.text('9 of 10'), findsOneWidget);
      await tester.pumpWidget(
        app(
          const ElectoralProgress(
            label: 'Allowance',
            usedCount: 10,
            maxCount: 10,
          ),
          reduceMotion: true,
        ),
      );
      await tester.pump();
      expect(
        tester
            .widget<mui.LinearProgressIndicator>(
              find.byType(mui.LinearProgressIndicator),
            )
            .value,
        1,
      );
    });
  });

  group('voting selection and identity progress', () {
    late _Settings settings;
    late VoterController voters;
    late DelegationController delegation;
    late ElectoralProfileController profile;
    setUp(() {
      settings = Get.put<ElectionSettingController>(_Settings()) as _Settings;
      settings.value.value = ElectionSettingModel.fromJson({'voteCount': 2});
      voters = Get.put(VoterController());
      delegation = Get.put<DelegationController>(_NoNetworkDelegations());
      profile = Get.put(ElectoralProfileController());
      delegation.data.value = MyDelegationsResponse.fromJson({
        'asPrincipal': [],
        'settings': {},
        'access': {},
        'serverTime': 1,
        'asProxy': [
          for (final id in ['a', 'b'])
            {
              '_id': id,
              'status': 'approved',
              'principal': {'_id': 'p-$id', 'fullName': id},
              'availability': {'usable': true, 'reason': null},
            },
        ],
      });
    });
    testWidgets(
      'selection, deselection at maximum, and profile switches update without combining voters',
      (tester) async {
        await tester.pumpWidget(app(const VotingProgress()));
        expect(find.text('0 of 2'), findsOneWidget);
        expect(voters.toggleVoter('one'), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);
        voters.toggleVoter('two');
        await tester.pumpAndSettle();
        expect(find.text('2 of 2'), findsOneWidget);
        expect(voters.toggleVoter('three'), isFalse);
        expect(voters.toggleVoter('one'), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('1 of 2'), findsOneWidget);
        for (final id in ['a', 'b', null]) {
          // Unsent selections: the switch needs confirmation, nothing moves yet.
          expect(profile.select(id), ProfileSwitchOutcome.needsConfirmation);
          expect(voters.selectedVoters, isNotEmpty);
          // Confirmed: the draft is discarded, never transferred.
          expect(profile.confirmSwitch(id), ProfileSwitchOutcome.switched);
          await tester.pumpAndSettle();
          expect(voters.selectedVoters, isEmpty);
          expect(find.text('0 of 2'), findsOneWidget);
          voters.toggleVoter('one');
          await tester.pumpAndSettle();
        }
      },
    );
    testWidgets(
      'unknown settings and unavailable identities do not fabricate an allowance',
      (tester) async {
        settings.value.value = null;
        await tester.pumpWidget(app(const VotingProgress()));
        expect(find.text('Progress unavailable'), findsOneWidget);
        settings.loading.value = true;
        await tester.pump();
        expect(find.text('Loading…'), findsOneWidget);
        settings.loading.value = false;
        settings.value.value = ElectionSettingModel.fromJson({'voteCount': 2});
        profile.selectedDelegationId.value = 'missing';
        await tester.pumpAndSettle();
        expect(find.text('Progress unavailable'), findsOneWidget);
      },
    );
    testWidgets(
      'uses the existing voting fallback without turning the maximum into a required count',
      (tester) async {
        settings.value.value = ElectionSettingModel.fromJson({'voteCount': 0});
        await tester.pumpWidget(app(const VotingProgress()));
        expect(find.text('0 of 13'), findsOneWidget);
        voters.toggleVoter('one');
        await tester.pumpAndSettle();
        expect(find.text('1 of 13'), findsOneWidget);
      },
    );
  });
}
