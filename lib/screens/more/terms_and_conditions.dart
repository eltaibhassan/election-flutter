import 'package:election/models/app_setting.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/utils/widget/header.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:election/controllers/app_setting_controller.dart';

class TermsAndConditions extends StatelessWidget {
  const TermsAndConditions({super.key});
  static const String idScreen = "termsAndConditions";

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: MyAppHeader(title: "terms_and_conditions".tr, width: size.width),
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
        child: HtmlWidget(settings?.termsAndConditions ?? ''),
      ),
    );
  }
}
