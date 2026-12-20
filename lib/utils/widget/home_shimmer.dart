import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class HomeShimmer extends StatelessWidget {
  const HomeShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      appBar: MyAppHeader(
        title: "userloading".tr,
        subtitle: DateTime.now().hour < 12
            ? "good_morning".tr
            : "good_afternoon".tr,
        main: true,
        home: true,
        width: size.width,
      ),
      body: LoadingList(),
    );
  }
}
