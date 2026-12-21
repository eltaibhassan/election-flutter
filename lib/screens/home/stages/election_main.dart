import 'package:election/controllers/auth_rep.dart';
import 'package:election/utils/widget/api_failure.dart';
// ignore_for_file: avoid_print
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/notification.dart';
import 'package:election/controllers/upgrader.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/screens/home/stages/stages/02_publication_final_voter_list/publication_final_voter_list.dart';
import 'package:election/screens/home/stages/stages/08_publication_results_objections/publication_results_objections.dart';
import 'package:election/screens/home/stages/stages/01_voter_list_display_objections/publication_candidates_list_objections.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/widget/blank_screen_center.dart';
import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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

    PubController.checkNotificationPermisstion();
    _registerMessagingOnce();
  }

  /// ElectionMain is rebuilt on navigation; FCM streams are app-wide, so
  /// listening in every initState stacked duplicate listeners (and duplicate
  /// local notifications). Register once per process.
  static bool _messagingRegistered = false;

  static void _registerMessagingOnce() {
    FirebaseMessaging.instance
        .subscribeToTopic('studenExitNotification')
        .catchError(
          (Object _) => debugPrint('Notification subscription unavailable'),
        );
    if (_messagingRegistered) return;
    _messagingRegistered = true;
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      if (!AuthenController.instance.isLoggedIn) return;
      final title = message.notification?.title;
      final body = message.notification?.body;
      if (title == null || body == null) return; // data-only message
      try {
        await PubController.createNotification(title: title, body: body);
      } catch (_) {
        debugPrint('Local notification unavailable');
      }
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
            title: UserController.instance.userInfo.value?.fullName ?? "",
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
                : buildSettingLoading();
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

    return StageAttendanceGuard(
      stage: stage,
      attendedStatus: controller.currentAttendance,
      deniedByServer: controller.attendanceDenied.value,
      onRefresh: VoterController.instance.refreshApp,
      builder: (_) => stage == null
          ? BlankScreen(subTitle: "no_stage_found".tr)
          : buildStage(stage),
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
