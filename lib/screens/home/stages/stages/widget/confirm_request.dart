// ignore_for_file: avoid_print
import 'package:election/utils/constants/sizes.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class ConfirmRequest extends StatefulWidget {
  final Future<void> Function() onPressed;
  final String title;
  final String content;
  const ConfirmRequest({
    super.key,
    required this.onPressed,
    required this.title,
    required this.content,
  });

  @override
  State<ConfirmRequest> createState() => _ConfirmRequestState();
}

class _ConfirmRequestState extends State<ConfirmRequest> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: const EdgeInsets.all(hPadding),
      title: Text(
        widget.title,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      content: Text(widget.content),
      actions: [
        Obx(
          () => MyElevatedButton(
            loading: VoterController.instance.isUpdating.value,
            onPressed: () async {
              // A fast double tap must neither submit twice nor pop the
              // route underneath the dialog with a second Get.back().
              if (_pressed) return;
              _pressed = true;
              Navigator.of(context).pop();
              await widget.onPressed();
            },
            lable: "confirm".tr,
          ),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text("cancel".tr),
        ),
      ],
    );
  }
}
