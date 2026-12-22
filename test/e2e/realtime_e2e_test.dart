import 'dart:io';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/realtime_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;

final environment = Platform.environment;
final base = environment['REALTIME_E2E_URL'];

class _Auth extends AuthenController {
  @override
  void onReady() {}
  @override
  bool get isLoggedIn => true;
  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async =>
      environment['REALTIME_E2E_TOKEN']!;
}

Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 25));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Realtime condition timed out');
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'real Flutter GetX/Dio: nomination, endorsement, draft preservation and lifecycle reconnection',
    () async {
      HttpOverrides.global = null;
      if (base == null ||
          !base!.startsWith('http://127.0.0.1:') ||
          Api.dioClient.options.baseUrl != base) {
        throw StateError('Isolated backend required');
      }
      Get.testMode = true;
      debugSnackOverride = (_, {required success}) {};
      final auth = Get.put<AuthenController>(_Auth());
      auth.uid.value = environment['REALTIME_E2E_UID'];
      final user = Get.put(UserController());
      final settings = Get.put(ElectionSettingController());
      final voters = Get.put(VoterController());
      Get.put(DelegationController());
      Get.put(ElectoralProfileController());
      Get.put(VoitingController());
      Get.put(PollController());
      Get.put(NotificationController());
      try {
        await user.getUserProfile(force: true);
        await settings.getElectionSettings();
        await voters.getVoters();
        final candidateId = environment['REALTIME_E2E_CANDIDATE']!;
        final realtime = Get.put(RealtimeController());
        await until(
          () =>
              realtime.state.value == RealtimeConnectionState.connected &&
              !voters.isLoading,
        );
        voters.selectedVoters.add(candidateId);
        final control = Dio(BaseOptions(baseUrl: base!));
        await control.post('/control/nominate');
        await until(
          () =>
              voters.voters?.data.any(
                    (v) =>
                        v.id == candidateId &&
                        v.vCandidateStatus == VCandidateStatus.nominated,
                  ) ==
                  true &&
              voters.ballotReviewRequired.value,
        );
        expect(voters.selectedVoters, [candidateId]);
        expect(voters.ballotReviewRequired.value, true);
        await Api.dioClient.patch(
          Paths.voters,
          data: {'_id': candidateId, 'secondedBy': user.userInfo.value!.id},
        );
        await until(() => voters.participationAllowance?.endorsementCount == 1);
        expect(voters.participationAllowance?.remainingCount, 1);
        realtime.didChangeAppLifecycleState(AppLifecycleState.paused);
        expect(realtime.state.value, RealtimeConnectionState.disconnected);
        realtime.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await until(
          () => realtime.state.value == RealtimeConnectionState.connected,
        );
        await Get.delete<RealtimeController>(force: true);
        control.close(force: true);
      } finally {
        SessionEpoch.bump();
        Get.reset();
        debugSnackOverride = null;
        Api.dioClient.close(force: true);
      }
    },
    skip: base == null
        ? 'Requires disposable backend from tests/realtime/mobile.test.ts'
        : null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
