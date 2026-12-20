import 'package:election/utils/constants/image_string.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:material_ui/material_ui.dart';

class FormHeader extends StatelessWidget {
  final Color? imageColor;
  final double imageHeigh;
  final double? heighBetween;
  final String? image;
  final String? title;
  final String? subTitle;

  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;

  final TextAlign? textAlign;
  const FormHeader({
    super.key,
    this.imageColor,
    this.heighBetween,
    this.image,
    this.title,
    this.subTitle,
    this.imageHeigh = 0.3,
    this.mainAxisAlignment = MainAxisAlignment.center,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    var size = MediaQuery.of(context).size;

    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: mainAxisAlignment,
        crossAxisAlignment: crossAxisAlignment,
        children: [
          image != null && image!.contains("https")
              ? SizedBox(
                  height: size.height * imageHeigh,
                  width: size.height * imageHeigh,
                  child: cachedHightWidthNetworkImage(
                    mediaUrl: image!,
                    radiusL: 40,
                    radiusR: 40,
                  ),
                )
              : Image(
                  image: AssetImage(image ?? logoAssImage),
                  color: imageColor,
                  height: size.height * imageHeigh,
                ),
          const SizedBox(height: 20),
          Text(
            title ?? "",
            style: Theme.of(context).textTheme.headlineMedium!
                .copyWith(fontSize: size.width * .05),
          ),
          const SizedBox(height: 20),
          subTitle != null
              ? Text(
                  subTitle ?? "",
                  style: Theme.of(context).textTheme.bodyLarge!
                      .copyWith(fontSize: size.width * .05),
                )
              : const SizedBox(height: 0),
        ],
      ),
    );
  }
}
// style: Theme.of(context)
//                     .textTheme
//                     .headlineMedium!
//                     .copyWith(fontSize: size.width * .05),
