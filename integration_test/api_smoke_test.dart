import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
import 'package:election/utils/widget/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;

import '../test/support/mock_api.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'device: mocked settings recover and protected stage never mounts',
    (tester) async {
      Get.testMode = true;
      Get.put<AuthenController>(MockAuth());
      debugSnackOverride = (_, {required success}) {};
      final adapter = MockApiAdapter(
        (_) => denied(503, 'SERVICE_UNAVAILABLE', 'Unavailable'),
      );
      Api.dioClient.httpClientAdapter = adapter;
      final settings = Get.put(AppSettingController());
      expect(await settings.getAppSettings(), isFalse);
      var retry = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApiFailure(
              message: settings.errorKey.value!,
              onRetry: () {
                retry = true;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('retry'));
      expect(retry, isTrue);
      adapter.respond = (_) => ok({'name': 'Mock election app'});
      expect(await settings.getAppSettings(), isTrue);
      expect(settings.appSetting!.name, 'Mock election app');
      var mounts = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: StageAttendanceGuard(
            stage: StageModel(
              name: 'Voting',
              startDate: 0,
              endDate: 9999999999999,
              enabled: true,
              attendRequired: true,
            ),
            attendedStatus: AttendedStatus.notAttended,
            builder: (_) {
              mounts++;
              return const Text('Ballot');
            },
          ),
        ),
      );
      expect(mounts, 0);
      expect(find.text('Ballot'), findsNothing);
      expect(find.text('attend_required'), findsOneWidget);
      Get.reset();
      debugSnackOverride = null;
    },
  );

  testWidgets(
    'device: original port refuses, configured backend returns HTTP 401',
    (tester) async {
      final client = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 15),
          validateStatus: (_) => true,
        ),
      );
      try {
        try {
          await client.get('http://localhost:3001/api/appapi/appsetting/');
          fail('Unexpected service on original port');
        } on DioException catch (e) {
          expect(e.response, isNull);
          expect(e.type, DioExceptionType.connectionError);
        }
        // No credentials are sent. Authentication rejects before database access.
        final response = await client.get(
          'http://localhost:3000/api/appapi/appsetting/',
        );
        expect(response.statusCode, 401);
        expect(response.data['error']['code'], 'UNAUTHORIZED');
      } finally {
        client.close(force: true);
      }
    },
    skip: !const bool.fromEnvironment('RUN_LOCAL_CONNECTIVITY_PROBE'),
  );
}
