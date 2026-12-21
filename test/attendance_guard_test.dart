import 'package:election/api_error.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/attendance_policy.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
// GetMaterialApp's shell requires Flutter Material, not material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

StageModel stage(String name, bool required) => StageModel(
  name: name,
  startDate: 0,
  endDate: 9999999999999,
  enabled: true,
  attendRequired: required,
);

void main() {
  for (final name in Stages.keys) {
    for (final required in [true, false]) {
      for (final attendance in [
        'Attended',
        'NotAttended',
        null,
        '',
        'Voted',
        'attended',
        true,
      ]) {
        for (final vote in ['Voted', 'NotVoted']) {
          test(
            '$name required=$required attendance=$attendance vote=$vote',
            () {
              final voter = VotersModel.fromJson({
                'attendedStatus': attendance,
                'voteStatus': vote,
              });
              expect(
                isStageAttendanceBlocked(
                  stage(name, required),
                  voter.attendedStatus,
                ),
                required && attendance != 'Attended',
              );
            },
          );
        }
      }
      test('$name required=$required handles a missing voter profile', () {
        expect(isStageAttendanceBlocked(stage(name, required), null), required);
      });
      for (final status in AttendedStatus.values) {
        testWidgets(
          '$name required=$required attendance=$status builds only authorized content',
          (tester) async {
            var builds = 0;
            await tester.pumpWidget(
              GetMaterialApp(
                translations: LocaleString(),
                locale: const Locale('ar', 'SD'),
                home: Scaffold(
                  body: StageAttendanceGuard(
                    stage: stage(name, required),
                    attendedStatus: status,
                    builder: (_) {
                      builds++;
                      return const Text('Sensitive stage');
                    },
                  ),
                ),
              ),
            );
            final blocked = required && status != AttendedStatus.attended;
            expect(builds, blocked ? 0 : 1);
            expect(
              find.text('الحضور مطلوب'),
              blocked ? findsOneWidget : findsNothing,
            );
            expect(
              find.text('Sensitive stage'),
              blocked ? findsNothing : findsOneWidget,
            );
            if (blocked) {
              expect(
                find.text(
                  'سجّل حضورك لدى لجنة الانتخابات لتتمكن من متابعة المرحلة الحالية.',
                ),
                findsOneWidget,
              );
              expect(find.byType(Image), findsNothing);
              expect(find.text('عفوا'), findsNothing);
              expect(find.byType(ElevatedButton), findsNothing);
              expect(find.text('لا توجد مرحلة متاحة حاليا'), findsNothing);
            }
          },
        );
      }
    }
  }

  testWidgets(
    'a server denial hides stale cached content and restoration remounts it',
    (tester) async {
      var builds = 0;
      Future<void> render(bool denied) => tester.pumpWidget(
        GetMaterialApp(
          translations: LocaleString(),
          locale: const Locale('ar', 'SD'),
          home: Scaffold(
            body: StageAttendanceGuard(
              stage: stage(Stages.candidateNominations, true),
              attendedStatus: AttendedStatus.attended,
              deniedByServer: denied,
              builder: (_) {
                builds++;
                return const Text('Sensitive stage');
              },
            ),
          ),
        ),
      );
      await render(true);
      expect(builds, 0);
      expect(find.text('الحضور مطلوب'), findsOneWidget);
      await render(false);
      expect(builds, 1);
      expect(find.text('Sensitive stage'), findsOneWidget);
    },
  );

  testWidgets(
    'an early server denial shows only the message before the stage loads',
    (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: LocaleString(),
          locale: const Locale('ar', 'SD'),
          home: Scaffold(
            body: StageAttendanceGuard(
              stage: null,
              attendedStatus: null,
              deniedByServer: true,
              builder: (_) => const Text('No stage found'),
            ),
          ),
        ),
      );
      expect(find.text('الحضور مطلوب'), findsOneWidget);
      expect(find.text('No stage found'), findsNothing);
      expect(find.text('لا توجد مرحلة متاحة حاليا'), findsNothing);
    },
  );

  testWidgets(
    'a missing stage still shows only the attendance alert when not attended',
    (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: LocaleString(),
          locale: const Locale('ar', 'SD'),
          home: Scaffold(
            body: StageAttendanceGuard(
              stage: null,
              attendedStatus: AttendedStatus.notAttended,
              builder: (_) => const Text('لا توجد مرحلة متاحة حاليا'),
            ),
          ),
        ),
      );
      expect(find.text('الحضور مطلوب'), findsOneWidget);
      expect(
        find.text(
          'سجّل حضورك لدى لجنة الانتخابات لتتمكن من متابعة المرحلة الحالية.',
        ),
        findsOneWidget,
      );
      expect(find.text('لا توجد مرحلة متاحة حاليا'), findsNothing);
    },
  );

  test('missing stage blocks access until attendance is confirmed', () {
    expect(
      isAttendanceAccessBlocked(
        stage: null,
        attendedStatus: AttendedStatus.notAttended,
      ),
      isTrue,
    );
    expect(
      isAttendanceAccessBlocked(
        stage: null,
        attendedStatus: AttendedStatus.attended,
      ),
      isFalse,
    );
  });

  test('parses authoritative stage/attendance independently of legacy election flags', () {
    final settings = ElectionSettingModel.fromJson({
      'attendRequired': false,
      'stages': [stage(Stages.candidateNominations, false).toJson()],
      'stageAccess': {
        'stage': stage(Stages.candidateNominations, true).toJson(),
        'attendedStatus': 'NotAttended',
        'checkedAt': 123,
      },
    });
    final access = settings.stageAccess!;
    expect(
      isStageAttendanceBlocked(access.stage, access.attendedStatus),
      isTrue,
    );
    expect(access.checkedAt, 123);
    expect(
      StageAccessModel.fromJson({'stage': stage(Stages.voting, true).toJson()})
          .attendedStatus,
      AttendedStatus.notAttended,
    );
  });

  test(
    'a missing stage attendance requirement uses the protected schema default',
    () {
      expect(
        isStageAttendanceBlocked(
          StageModel.fromJson({'name': Stages.voting}),
          null,
        ),
        isTrue,
      );
    },
  );

  test(
    'localizes the API attendance denial using the exact display message',
    () {
      expect(
        parseResponseBody({
          'ok': false,
          'error': {
            'code': 'ATTENDANCE_REQUIRED',
            'message': 'attend_required',
          },
        }, status: 403).messageKey,
        'attend_required',
      );
    },
  );
}
