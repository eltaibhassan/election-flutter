import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

class MyElevatedButton extends StatelessWidget {
  final String? lable;
  final IconData? iconData;
  final Color? color;
  final VoidCallback? onPressed;
  final double? vpadding;
  final bool loading; // NEW

  const MyElevatedButton({
    super.key,
    this.lable,
    this.iconData,
    this.color,
    required this.onPressed,
    this.vpadding,
    this.loading = false, // NEW
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return ElevatedButton(
      onPressed: loading ? null : onPressed, // disable while loading
      style: color != null
          ? ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
            )
          : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: vpadding ?? 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 5),
            if (!loading) ...[
              Icon(iconData ?? Icons.save),
              const SizedBox(width: 5),
              Text(
                lable ?? "save".tr,
                style: ThemeSettingController.instance.isLightTheme
                    ? Theme.of(context).textTheme.headlineSmall!.copyWith(
                        fontSize: size.width * .04,
                        color: Colors.white,
                      )
                    : Theme.of(context).textTheme.headlineSmall!
                          .copyWith(fontSize: size.width * .04),
              ),
              const SizedBox(width: 5),
            ] else ...[
              // centered spinner with fixed height to avoid layout jump
              SizedBox(
                height: size.width * .05,
                width: size.width * .05,
                child: const CupertinoActivityIndicator(),
              ),
              const SizedBox(width: 8),
              Text(
                "loading".tr, // or leave empty if you want only the spinner
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
            ],
          ],
        ),
      ),
    );
  }
}

class MyOutlinedButton extends StatelessWidget {
  final String? lable;
  final IconData? iconData;
  final Color? color;
  final VoidCallback? onPressed;
  final double? vpadding;
  final bool loading; // NEW
  const MyOutlinedButton({
    super.key,
    this.lable,
    this.iconData,
    this.color,
    required this.onPressed,
    this.vpadding,
    this.loading = false, //
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return OutlinedButton(
      onPressed: loading ? null : onPressed, // disable while loading
      style: color != null
          ? OutlinedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
            )
          : null,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: vpadding ?? 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 5),
            if (!loading) ...[
              Icon(iconData ?? Icons.save),
              const SizedBox(width: 5),
              Text(
                lable ?? "save".tr,
                style: ThemeSettingController.instance.isLightTheme
                    ? Theme.of(context).textTheme.headlineSmall!.copyWith(
                        fontSize: size.width * .03,
                        color: myPrimary,
                      )
                    : Theme.of(context).textTheme.headlineSmall!
                          .copyWith(fontSize: size.width * .03),
              ),
              const SizedBox(width: 5),
            ] else ...[
              // centered spinner with fixed height to avoid layout jump
              SizedBox(
                height: size.width * .05,
                width: size.width * .05,
                child: const CupertinoActivityIndicator(),
              ),
              const SizedBox(width: 8),
              Text(
                "loading".tr, // or leave empty if you want only the spinner
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
            ],
          ],
        ),
      ),
    );
  }
}
