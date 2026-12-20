import 'package:election/controllers/voters_controller.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class BlankScreen extends StatelessWidget {
  final Color? imageColor;
  final double? imageHeigh;
  final double? heighBetween;
  final String? image;

  final String? title;
  final String? subTitle;

  final TextAlign? textAlign;

  const BlankScreen({
    super.key,
    this.imageColor,
    this.heighBetween,
    this.image,
    this.title,
    this.subTitle,
    this.imageHeigh = 0.2,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return RefreshIndicator(
      onRefresh: VoterController.instance.refreshApp,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20.0),
        children: [
          SizedBox(
            height: size.height * 0.75,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Image.asset(
                  image ?? logoAssImage,
                  height: size.height * (imageHeigh ?? 0.2),
                  color: imageColor,
                ),
                SizedBox(height: heighBetween ?? 20),
                Text(
                  title ?? "sorry".tr,
                  textAlign: textAlign ?? TextAlign.center,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 20),
                Text(
                  subTitle ?? "no_data".tr,
                  textAlign: textAlign ?? TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 50),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
