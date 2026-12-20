import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:election/media_url.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/session.dart';
import 'package:material_ui/material_ui.dart';

Widget cachedAspectRatioNetworkImage({
  required String mediaUrl,
  double? aspectRatio,
  double? radiusR,
  double? radiusL,
}) {
  try {
    return AspectRatio(
      aspectRatio: aspectRatio ?? 1,
      child: CachedNetworkImage(
        imageUrl: resolveMediaUrl(mediaUrl),
        imageBuilder: (context, imageProvider) => Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(radiusR ?? 0.0),
              topLeft: Radius.circular(radiusL ?? 0.0),
              bottomRight: Radius.circular(radiusR ?? 0.0),
              bottomLeft: Radius.circular(radiusL ?? 0.0),
            ),
            image: DecorationImage(image: imageProvider, fit: BoxFit.fill),
          ),
        ),
        placeholder: (context, url) => const CupertinoActivityIndicator(
          radius: 20.0,
          color: CupertinoColors.systemGrey,
        ),
        errorWidget: (context, url, error) =>
            Image.asset(logoAssImage, fit: BoxFit.fill),
      ),
    );
  } catch (e) {
    return Image.asset(logoAssImage, fit: BoxFit.fill);
  }
}

Widget builder(
  ImageProvider imageProvider, {
  double? w,
  double? h,
  Color? bgColor,
  required bool circle,
  double? radiusR,
  double? radiusL,
  BoxFit? fit,
}) {
  return Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: bgColor,
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle
          ? null
          : BorderRadius.only(
              topRight: Radius.circular(radiusR ?? 0),
              topLeft: Radius.circular(radiusL ?? 0),
              bottomRight: Radius.circular(radiusR ?? 0),
              bottomLeft: Radius.circular(radiusL ?? 0),
            ),
      image: DecorationImage(
        image: imageProvider,
        fit: fit, // ← مهم: contain لعدم القص
        filterQuality: FilterQuality.medium,
      ),
    ),
  );
}

Widget cachedHightWidthNetworkImage({
  required String mediaUrl,
  double? width,
  double? height,
  double? radiusR,
  double? radiusL,
  bool circle = false,
  BoxFit fit = BoxFit.cover, // جديد
  Color bgColor = Colors.white, // خلفية للفراغ
}) {
  try {
    final url = resolveMediaUrl(mediaUrl);
    if (isPrivateMedia(url)) {
      final epoch = SessionEpoch.value;
      return FutureBuilder<String>(
        future: AuthenController.instance.refreshTokenIfNeeded(),
        builder: (context, snapshot) {
          if (!snapshot.hasData ||
              snapshot.data!.isEmpty ||
              epoch != SessionEpoch.value) {
            return Image.asset(personAvatar, width: width, height: height);
          }
          return Image.network(
            url,
            headers: {'Authorization': 'Bearer ${snapshot.data}'},
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, _, _) => Image.asset(personAvatar),
          );
        },
      );
    }
    final w = width ?? 300, h = height ?? 300;

    return SizedBox(
      width: w,
      height: h,
      child: url.isNotEmpty
          ? CachedNetworkImage(
              imageUrl: url,
              imageBuilder: (_, provider) => builder(
                provider,
                w: w,
                h: h,
                bgColor: bgColor,
                circle: circle,
                radiusR: radiusR,
                radiusL: radiusL,
                fit: fit,
              ),
              placeholder: (_, _) => const CupertinoActivityIndicator(),
              errorWidget: (_, _, _) =>
                  Image.asset(logoAssImage, fit: BoxFit.contain),
            )
          : Image.asset(personAvatar, width: w, height: h, fit: BoxFit.contain),
    );
  } catch (_) {
    return Image.asset(logoAssImage, fit: BoxFit.contain);
  }
}
