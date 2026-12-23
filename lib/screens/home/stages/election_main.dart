import 'package:election/utils/widget/api_failure.dart';
// ignore_for_file: avoid_print
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/controllers/upgrader.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/screens/home/stages/stages/02_publication_final_voter_list/publication_final_voter_list.dart';
import 'package:election/screens/home/stages/stages/08_publication_results_objections/publication_results_objections.dart';
import 'package:election/screens/home/stages/stages/01_voter_list_display_objections/publication_candidates_list_objections.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/widget/blank_screen_center.dart';
import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/platform_restricted.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/screens/home/stages/stages/03_candidate_nominations/candidate_nominations.dart';
import 'package:election/screens/home/stages/stages/04_confirm_and_withdrow/confirm_and_withdrow.dart';
import 'package:election/screens/home/stages/stages/05_publication_candidates_list_objections/publication_candidates_list_objections.dart';
import 'package:election/screens/home/stages/stages/06_publication_final_candidates_list/publication_final_candidates_list.dart';
import 'package:election/screens/home/stages/stages/07-voting/voting.dart';
import 'package:election/screens/home/stages/stages/09_publication_final_results/publication_final_results.dart';
import 'package:upgrader/upgrader.dart';

class ElectionMain extends StatefulWidget {
  const ElectionMain({super.key});

  @override
  State<ElectionMain> createState() => _ElectionMainState();
}

class _ElectionMainState extends State<ElectionMain> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      VoterController.instance.refreshApp();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return UpgradeAlert(
      dialogStyle: UpgradeDialogStyle.cupertino,
      showIgnore: false,
      showLater: false,
      barrierDismissible: false,
      showReleaseNotes: false,
      upgrader: Upgrader(messages: MySpanishMessages()),
      child: Obx(() {
        VoterController.instance.isSearching;
        return Scaffold(
          appBar: MyAppHeader(
            // While a delegated profile is active the header names the represented voter.
            title: ElectoralProfileController.instance.isDelegated
                ? ElectoralProfileController.instance.activeName
                : UserController.instance.userInfo.value?.fullName ?? "",
            subtitle: DateTime.now().hour < 12
                ? "good_morning".tr
                : "good_afternoon".tr,
            main: true,
            home: true,
            width: size.width,
            enableSearch: !ElectionSettingController.instance.attendanceBlocked,
          ),
          body: Obx(() {
            return ElectionSettingController.instance.isLoading
                ? const LoadingList()
                // No stage list or action mounts on a platform the election
                // does not allow; the account header above stays usable.
                : PlatformRestrictionGate(child: buildSettingLoading());
          }),
        );
      }),
    );
  }

  Widget buildSettingLoading() {
    final controller = ElectionSettingController.instance;
    if (controller.errorKey.value != null) {
      return ApiFailure(
        message: controller.errorKey.value!,
        onRetry: VoterController.instance.refreshApp,
      );
    }
    final stage = controller.currentStage;

    final delegation = DelegationController.instance;
    final delegationEnabled =
        controller.electionSettings?.delegation.enabled ?? false;
    return StageAttendanceGuard(
      stage: stage,
      attendedStatus: controller.currentAttendance,
      deniedByServer: controller.attendanceDenied.value,
      onRefresh: VoterController.instance.refreshApp,
      // Under the "Attendance Required" message only: the server snapshot
      // decides (enabled, started, attendance-required stage, voter absent).
      blockedAction: delegation.canRequest ? const DelegateVoterButton() : null,
      blockedExtra: delegationEnabled ? const DelegationsSection() : null,
      builder: (_) => stage == null
          ? BlankScreen(subTitle: "no_stage_found".tr)
          : Column(
              children: [
                // A present principal with an approved delegation is told it is paused.
                if (delegationEnabled) const DelegationPausedNotice(),
                // Slim, persistent: who the voter participates for + the way back.
                const ActiveProfileBanner(),
                Expanded(child: buildStage(stage)),
              ],
            ),
    );
  }

  Widget buildStage(StageModel stage) {
    switch (stage.name) {
      case Stages.voterListDisplayObjections:
        return VoterListDisplayObjections();

      case Stages.publicationFinalVoterList:
        return PublicationFinalVoterList();

      case Stages.candidateNominations:
        return CandidateNominations();

      case Stages.confirmAndWithdrow:
        return ConfirmAndWithdrow();

      case Stages.publicationCandidatesListObjections:
        return PublicationCandidatesListObjections();

      case Stages.publicationFinalCandidatesList:
        return PublicationFinalCandidatesList();

      case Stages.voting:
        return Voting();

      case Stages.publicationResultsObjections:
        return PublicationResultsObjections();

      case Stages.publicationFinalResults:
        return PublicationFinalResults();

      default:
        return BlankScreen(subTitle: "no_stage_found".tr);
    }
  }
}
