import 'package:election/controllers/advertise_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/state/snapshot_refresh.dart';
import 'package:election/realtime/config.dart';
import 'package:election/realtime/state.dart';

// ignore_for_file: avoid_print
import 'dart:async';

import 'package:election/api.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/attendance_policy.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class ElectionSettingController extends GetxController
    with WidgetsBindingObserver {
  static ElectionSettingController get instance => Get.find();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final Rxn<ElectionSettingModel> _electionSettings =
      Rxn<ElectionSettingModel>();
  ElectionSettingModel? get electionSettings => _electionSettings.value;

  /// Prefer the server's current stage; older payloads use the same first
  /// enabled stage rule as `validRequest`. The API rechecks every request.
  StageModel? get currentStage {
    final settings = _electionSettings.value;
    final access = settings?.stageAccess;
    if (access != null) {
      final stage = access.stage;
      final elapsed = DateTime.now().millisecondsSinceEpoch - _receivedAt;
      return stage != null && stage.isActiveAt(access.checkedAt + elapsed)
          ? stage
          : null;
    }
    return settings?.currentStage(DateTime.now().millisecondsSinceEpoch);
  }

  int _receivedAt = DateTime.now().millisecondsSinceEpoch;
  final attendanceDenied = false.obs;
  final fetchState = SnapshotRefresh();
  RxnString get errorKey => fetchState.error;
  Timer? _accessRefresh;
  Timer? _stageBoundary;
  bool _fetching = false;
  Completer<void>? _fetchSettled;
  int _requestGeneration = 0;
  int _accessVersion = 0;

  AttendedStatus? get currentAttendance {
    final access = _electionSettings.value?.stageAccess;
    return access != null
        ? access.attendedStatus
        : UserController.instance.userInfo.value?.attendedStatus;
  }

  bool get attendanceBlocked => isAttendanceAccessBlocked(
    stage: currentStage,
    attendedStatus: currentAttendance,
    deniedByServer: attendanceDenied.value,
  );

  void markAttendanceDenied() {
    _accessVersion++;
    attendanceDenied.value = true;
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    Api.onAttendanceRequired = markAttendanceDenied;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _electionSettings.value != null) {
      unawaited(getElectionSettings());
    }
  }

  @override
  void onClose() {
    _accessVersion++;
    _requestGeneration++;
    fetchState.reset();
    _stageBoundary?.cancel();
    _accessRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (Api.onAttendanceRequired == markAttendanceDenied) {
      Api.onAttendanceRequired = null;
    }
    super.onClose();
  }

  bool get isResultsStage {
    final name = currentStage?.name;
    return name == Stages.publicationResultsObjections ||
        name == Stages.publicationFinalResults;
  }

  void resetSession() {
    fetchState.reset();
    _accessVersion++;
    _requestGeneration++;
    if (_fetchSettled?.isCompleted == false) _fetchSettled!.complete();
    _fetchSettled = null;
    _fetching = false;
    _stageBoundary?.cancel();
    _accessRefresh?.cancel();
    _accessRefresh = null;
    attendanceDenied.value = false;
    _electionSettings.value = null;
    _isLoading.value = false;
    errorKey.value = null;
  }

  void _scheduleStageBoundary(ElectionSettingModel settings) {
    _stageBoundary?.cancel();
    final now = DateTime.now().millisecondsSinceEpoch;
    final times = [
      settings.loginStartDate,
      settings.loginEndDate,
      ...settings.stages.expand((stage) => [stage.startDate, stage.endDate]),
    ].where((time) => time >= now).toList()..sort();
    if (times.isNotEmpty) {
      _stageBoundary = Timer(
        Duration(milliseconds: times.first - now + 100),
        () {
          if (WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed) {
            unawaited(getElectionSettings());
          }
        },
      );
    }
  }

  /// An event must observe a snapshot started after it, even if an older read is pending.
  Future<bool> refreshForRealtime() async {
    final epoch = SessionEpoch.value;
    await _fetchSettled?.future;
    if (epoch != SessionEpoch.value) return false;
    return getElectionSettings();
  }

  Future<bool> getElectionSettings() async {
    if (_fetching) return false;
    _fetching = true;
    final settled = _fetchSettled = Completer<void>();
    final requestGeneration = ++_requestGeneration;
    final epoch = SessionEpoch.value;
    final accessVersion = _accessVersion;
    errorKey.value = null;
    try {
      // Only show the full-screen loader on first load; refreshes keep the
      // current stage on screen.
      fetchState.begin(hasData: _electionSettings.value != null);
      _isLoading.value = _electionSettings.value == null;
      var res = await Api.getApi(path: Paths.electionSettings);
      if (epoch != SessionEpoch.value || accessVersion != _accessVersion) {
        return false;
      }

      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is Map<String, dynamic>) {
        try {
          final parsed = (res.data["data"] as Map<String, dynamic>);
          final previous = _electionSettings.value;
          final next = ElectionSettingModel.fromJson(parsed);
          _receivedAt = DateTime.now().millisecondsSinceEpoch;
          _electionSettings.value = next;
          attendanceDenied.value = false;
          if (previous != null &&
              (previous.id != next.id ||
                  previous.stageAccess?.stage?.name !=
                      next.stageAccess?.stage?.name)) {
            if (Get.isRegistered<VoterController>()) {
              if (previous.id != next.id) {
                VoterController.instance.resetSession();
              } else {
                VoterController.instance.invalidateStageData();
              }
              if (!attendanceBlocked && currentStage != null) {
                unawaited(VoterController.instance.getVoters());
              }
            }
            if (previous.id != next.id) {
              if (Get.isRegistered<PollController>()) {
                PollController.instance.resetSession();
              }
              if (Get.isRegistered<NotificationController>()) {
                NotificationController.instance.resetSession();
              }
              if (Get.isRegistered<AdvertiseController>()) {
                AdvertiseController.instance.resetSession();
              }
            }
            if (Get.isRegistered<VoitingController>()) {
              VoitingController.instance.resetSession();
            }
            // A different election: no principal or identity may carry over.
            if (previous.id != next.id &&
                Get.isRegistered<DelegationController>()) {
              DelegationController.instance.resetSession();
            }
            if (previous.id != next.id &&
                Get.isRegistered<ElectoralProfileController>()) {
              ElectoralProfileController.instance.resetSession();
            }
          }
          // Delegation status follows the same cadence as the settings, so an
          // approval, rejection or revocation shows up without a manual fetchState.
          if (next.delegation.enabled &&
              Get.isRegistered<DelegationController>()) {
            unawaited(DelegationController.instance.fetch());
          }
          _scheduleStageBoundary(next);
          _accessRefresh ??= Timer.periodic(const Duration(seconds: 15), (_) {
            if (WidgetsBinding.instance.lifecycleState ==
                    AppLifecycleState.resumed &&
                (!RealtimeStatus.connected ||
                    DateTime.now().millisecondsSinceEpoch - _receivedAt >=
                        RealtimeConfig.safetyRefreshMs)) {
              unawaited(getElectionSettings());
            }
          });
          fetchState.succeed();
          return true;
        } catch (e) {
          throw ApiException('INVALID_RESPONSE');
        }
      }
      throw ApiException('INVALID_RESPONSE');
    } catch (e) {
      if (epoch == SessionEpoch.value &&
          requestGeneration == _requestGeneration) {
        final ex = Api.toApiException(e);
        if (!fetchState.fail(ex, hasData: _electionSettings.value != null)) {
          _electionSettings.value = null;
        }
      }
      return false;
    } finally {
      if (!settled.isCompleted) settled.complete();
      if (requestGeneration == _requestGeneration) {
        _fetching = false;
        fetchState.finish();
        _isLoading.value = false;
      }
    }
  }
}
