// profile_header.dart
import 'package:election/controllers/user_controller.dart';
import 'package:election/media_url.dart';
import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class ProfileHeaderCard extends StatelessWidget {
  final UserController controller;

  const ProfileHeaderCard({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Obx(() {
      final hasLocalImage = controller.avatarFile.value != null;
      // Uploads return a path relative to the API origin when the backend has
      // no public URL configured; resolve it like every other media widget.
      final networkUrl = resolveMediaUrl(controller.avatarUrl.value);
      final hasNetworkImage = networkUrl.isNotEmpty;

      ImageProvider? imageProvider;
      if (hasLocalImage) {
        imageProvider = FileImage(controller.avatarFile.value!);
      } else if (hasNetworkImage) {
        imageProvider = NetworkImage(networkUrl);
      }

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              myPrimary.withValues(alpha: .55),
              myPrimary.withValues(alpha: 0),
            ],
          ),
          border: Border.all(color: c.outlineVariant.withValues(alpha: .4)),
        ),
        child: Column(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: c.surface,
                  backgroundImage: imageProvider,
                  child: imageProvider == null
                      ? Icon(Icons.person_outline, size: 50, color: c.outline)
                      : null,
                ),
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: Material(
                    color: myPrimary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: controller.showAvatarOptions,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.edit, color: Colors.white, size: 15),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'personal_profile'.tr,
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'manage_your_basic_profile_information'.tr,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      );
    });
  }
}
