import 'dart:io';

import 'package:election/controllers/image_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/screens/home/stages/stages/widget/name_status.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/widget/cach_network.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

class ProcessImageScreen extends StatelessWidget {
  final double? width;
  final String? lableName;
  ProcessImageScreen({super.key, this.width, this.lableName});

  final ImagePicker picker = ImagePicker();
  @override
  Widget build(BuildContext context) {
    double size = MediaQuery.of(context).size.width * .3;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TitleAndStatus(
          name: ' ',
          statusText: lableName ?? "صورة",
          statusColor: Colors.red,
        ),
        Expanded(
          child: InkWell(
            onTap: () {
              _showSelectPhotoOptions(context);
            },
            child: GetBuilder<PackageInfoController>(
              builder: (imgCont) {
                final images = imgCont.images;
                return Container(
                  height: size,
                  width: size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(myRadius),
                    color: ThemeSettingController.instance.isLightTheme
                        ? Colors.grey.shade200
                        : DarkThemeColor.primaryDark,
                  ),
                  child: buildImgBudy(
                    size: size,
                    images: images,
                    url: imgCont.imgUrl,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget buildImgBudy({
    required double size,
    required List<XFile> images,
    String? url,
  }) {
    if (images.isNotEmpty) {
      return ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8),
        itemBuilder: (context, index) => SizedBox(
          width: size,
          child: Stack(
            children: [
              Positioned.fill(child: displayImage(images[index])),
              Positioned(
                top: 4,
                right: 4,
                child: InkWell(
                  onTap: () =>
                      PackageInfoController.instance.removeImageAt(index),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(4),
                    child: const Icon(
                      Icons.close,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemCount: images.length,
      );
    } else if (url != null) {
      return builImgFromUrl(size, url);
    }
    return avitor(size);
  }

  Widget builImgFromUrl(double size, String url) {
    return SizedBox(
      height: size,
      width: size,
      child: cachedHightWidthNetworkImage(
        mediaUrl: url,
        radiusL: 15,
        radiusR: 15,
      ),
    );
  }

  Widget avitor(double size) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(myRadius),
        border: Border.all(
          color: ThemeSettingController.instance.isLightTheme
              ? Colors.grey
              : Colors.white,
        ),
        color: ThemeSettingController.instance.isLightTheme
            ? Colors.white
            : DarkThemeColor.primaryDark,
      ),
      child: const Icon(Icons.camera_enhance, size: 50, color: myPrimary),
    );
  }

  Widget displayImage(XFile imgFile) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(myRadius),
        image: DecorationImage(
          image: FileImage(File(imgFile.path)),
          fit: BoxFit.cover,
        ),
      ),
      child: null,
    );
  }

  void _showSelectPhotoOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25.0)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.28,
        maxChildSize: 0.4,
        minChildSize: 0.28,
        expand: false,
        builder: (context, scrollController) {
          return SingleChildScrollView(
            controller: scrollController,
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Stack(
                alignment: AlignmentDirectional.topCenter,
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: 0,
                    child: Container(
                      width: 70,
                      height: 6,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2.5),
                        color: Colors.grey,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Column(
                    children: [
                      buildModelOption(
                        iconData: Icons.image,
                        onPressed: () =>
                            _pickImage(context, ImageSource.gallery),
                        lable: "browse_gallery".tr,
                      ),
                      const SizedBox(height: 10),
                      buildModelOption(
                        iconData: Icons.camera_alt_outlined,
                        onPressed: () =>
                            _pickImage(context, ImageSource.camera),
                        lable: "use_a_camera".tr,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future _pickImage(BuildContext context, ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final imgs = await picker.pickMultiImage(
          maxHeight: 480,
          maxWidth: 640,
          imageQuality: 100,
        );
        if (imgs.isNotEmpty) {
          for (final img in imgs) {
            PackageInfoController.instance.addImage(img);
          }
        }
      } else {
        XFile? img = await picker.pickImage(
          source: source,
          maxHeight: 480,
          maxWidth: 640,
          imageQuality: 100,
        );
        if (img != null) {
          PackageInfoController.instance.addImage(img);
        }
      }
      // إغلاق bottom sheet الخاص باختيار مصدر الصور بعد الإرفاق
      Get.back();
    } on PlatformException catch (_) {
      if (context.mounted) {
        Get.back();
      }
    }
  }

  Widget buildModelOption({
    required IconData iconData,
    required VoidCallback onPressed,
    required String lable,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [Icon(iconData), const SizedBox(width: 10), Text(lable)],
          ),
        ),
      ),
    );
  }
}
