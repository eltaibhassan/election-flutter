import 'package:election/utils/widget/refresh_notice.dart';
import 'package:election/utils/widget/api_failure.dart';
import 'package:election/push_notifications.dart';
import 'package:election/controllers/connect_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/root_controller.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:election/utils/widget/form_header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/utils/constants/color.dart';

class RootScreen extends StatelessWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      return RefreshNotice(
        offline:
            !ConnectionController.instance.connected.value &&
            UserController.instance.userInfo.value != null,
        child: Scaffold(
          body:
              !ConnectionController.instance.connected.value &&
                  UserController.instance.userInfo.value == null
              ? FormHeader(
                  image: noconnectionAssImage,
                  title: "no_internet".tr,
                  subTitle: "please_check_your_internet_connection".tr,
                  imageHeigh: .3,
                )
              : Obx(() {
                  if (UserController.instance.userInfo.value != null) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => PushNotifications.instance.rootReady(),
                    );
                  }
                  // Only block on the first profile load. Refreshes used to
                  // replace the whole tab (and dispose ElectionMain) each time.
                  return UserController.instance.isLoading &&
                          UserController.instance.userInfo.value == null
                      ? const LoadingList()
                      : UserController.instance.userInfo.value == null
                      ? ApiFailure(
                          message:
                              UserController.instance.errorKey.value ??
                              'UNAUTHORIZED',
                          onRetry: () => UserController.instance.getUserProfile(
                            force: true,
                          ),
                        )
                      : WelcomeController.instance.screens[WelcomeController
                            .instance
                            .currentIndex
                            .value];
                }),
          bottomNavigationBar: BottomNavigationBar(
            type: BottomNavigationBarType.fixed,
            iconSize: 25.0,
            selectedFontSize: 0,
            unselectedFontSize: 0,
            currentIndex: WelcomeController.instance.currentIndex.value,
            backgroundColor: ThemeSettingController.instance.isLightTheme
                ? myPrimary
                : DarkThemeColor.primaryLight,
            items: [
              BottomNavigationBarItem(
                icon: buildIcon(
                  context,
                  icon: Icons.home,
                  lable: "menu_home".tr,
                  index: 0,
                ),
                label: "menu_home".tr,
              ),
              BottomNavigationBarItem(
                icon: buildIcon(
                  context,
                  icon: Icons.poll,
                  lable: "polls".tr,
                  index: 1,
                ),
                // icon: const Icon(Icons.more_vert),
                label: "polls".tr,
              ),
              BottomNavigationBarItem(
                icon: buildIcon(
                  context,
                  icon: Icons.more_vert,
                  lable: "menu_more".tr,
                  index: 2,
                ),
                // icon: const Icon(Icons.more_vert),
                label: "menu_more".tr,
              ),
            ],
            onTap: (index) {
              WelcomeController.instance.currentIndex.value = index;
            },
          ),
        ),
      );
    });
  }

  Color backgroundColor(int index) {
    return WelcomeController.instance.currentIndex.value == index
        ? Colors.white
        : ThemeSettingController.instance.isLightTheme
        ? myPrimary
        : DarkThemeColor.primaryLight;
  }

  Widget buildIcon(
    BuildContext context, {
    required IconData icon,
    required String lable,
    required int index,
  }) {
    final size = MediaQuery.of(context).size;

    return Container(
      margin: const EdgeInsets.only(top: 5, bottom: 5),
      padding: const EdgeInsets.only(top: 7, bottom: 10, left: 5, right: 5),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        color: backgroundColor(index),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            color: WelcomeController.instance.currentIndex.value == index
                ? myPrimary
                : Colors.white,
          ),
          // const SizedBox(height: 5),
          Text(
            lable,
            style: Theme.of(context).textTheme.headlineSmall!.copyWith(
              fontSize: size.width * .04,
              color: WelcomeController.instance.currentIndex.value == index
                  ? myPrimary
                  : Colors.white,
            ),
            // style: TextStyle(fontSize: 12, color: _getTextColor(index)),
          ),
          // const SizedBox(height: 3),
        ],
      ),
    );
  }
}
