import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/models/app_setting.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:get/get.dart';
import 'package:election/utils/widget/header.dart';

class AboutApp extends StatelessWidget {
  const AboutApp({super.key});
  // static const String idScreen = "privacy";

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      appBar: MyAppHeader(title: "about_the_app".tr, width: size.width),
      body: Obx(() {
        return AppSettingController.instance.isLoading
            ? const LoadingList()
            : buildBody(context, AppSettingController.instance.appSetting);
      }),
    );
  }

  Widget buildBody(BuildContext context, AppSettingModel? settings) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: hPadding,
        vertical: vPadding + 10,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 50),
          child: HtmlWidget(settings?.aboutApp ?? ''),
        ),
      ),
    );
  }
}

// class AboutApp extends StatefulWidget {
//   const AboutApp({super.key});
//   static const String idScreen = "aboutApp";
//   @override
//   AboutAppState createState() => AboutAppState();
// }

// class AboutAppState extends State<AboutApp> {
//   String versionNo = "";

//   @override
//   Widget build(BuildContext context) {
//     final size = MediaQuery.of(context).size;

//     return Scaffold(
//       appBar: MyAppHeader(title: "about_the_app".tr, width: size.width),
//       body: Padding(
//         padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 20),
//         child: SingleChildScrollView(
//           child: Column(
//             mainAxisAlignment: MainAxisAlignment.start,
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(
//                 "تطبيق ${"app_name".tr} ",
//                 style: Theme.of(context).textTheme.headlineMedium,
//               ),
//               Padding(
//                 padding: const EdgeInsets.only(top: 15.0),
//                 child: Text(
//                   "about1".tr,
//                   style: Theme.of(context).textTheme.bodyMedium,
//                   textAlign: TextAlign.justify,
//                 ),
//               ),
//               const SizedBox(height: 13),
//               Text(
//                 "about2".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               const SizedBox(height: 13),
//               Text(
//                 "about3".tr,
//                 style: Theme.of(context).textTheme.headlineMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about4".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about5".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about6".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about7".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about8".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about9".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//               Text(
//                 "about10".tr,
//                 style: Theme.of(context).textTheme.bodyMedium,
//                 textAlign: TextAlign.justify,
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }
