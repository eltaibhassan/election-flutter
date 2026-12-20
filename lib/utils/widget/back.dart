import 'package:election/utils/widget/small_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

Widget buildBack({double? top, double? right}) {
  return Positioned(
    top: top ?? 70,
    right: right ?? 10,
    child: SmallIcon(
      icon: Icons.close,
      onPressed: () {
        Get.back();
      },
    ),
  );
}
