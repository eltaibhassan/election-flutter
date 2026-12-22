import 'package:election/controllers/realtime_controller.dart';
import 'package:election/controllers/advertise_controller.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/connect_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/otp_controllers.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/root_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/signup_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';

import 'package:get/get.dart';

class DependencyInjection {
  static void init() {
    Get.put<ThemeSettingController>(ThemeSettingController(), permanent: true);
    Get.put<PackageInfoController>(PackageInfoController(), permanent: true);
    Get.put<AuthenController>(AuthenController(), permanent: true);
    Get.put<ElectionSettingController>(
      ElectionSettingController(),
      permanent: true,
    );
    Get.put<VoterController>(VoterController(), permanent: true);
    Get.put<AdvertiseController>(AdvertiseController(), permanent: true);
    Get.put<UserController>(UserController(), permanent: true);
    Get.put<ConnectionController>(ConnectionController(), permanent: true);
    Get.put<OTPController>(OTPController(), permanent: true);
    Get.put<SignUpController>(SignUpController(), permanent: true);
    Get.put<WelcomeController>(WelcomeController(), permanent: true);
    Get.put<VoitingController>(VoitingController(), permanent: true);
    Get.put<NotificationController>(NotificationController(), permanent: true);
    Get.put<PollController>(PollController(), permanent: true);
    Get.put<AppSettingController>(AppSettingController(), permanent: true);
    Get.put<DelegationController>(DelegationController(), permanent: true);
    Get.put<ElectoralProfileController>(
      ElectoralProfileController(),
      permanent: true,
    );
    Get.put<RealtimeController>(RealtimeController(), permanent: true);
  }
}
