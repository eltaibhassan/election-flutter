import 'package:election/controllers/user_controller.dart';
import 'package:election/screens/more/profile/profile_header.dart';
import 'package:election/screens/more/profile/title.dart';
import 'package:election/screens/more/profile/uploader.dart';
import 'package:election/utils/function/validator.dart';
import 'package:election/utils/widget/header.dart';
import 'package:election/utils/widget/shimmer_list.dart';
import 'package:election/utils/widget/input.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class UserSettings extends StatefulWidget {
  const UserSettings({super.key});
  @override
  State<UserSettings> createState() => _UserSettingsState();
}

class _UserSettingsState extends State<UserSettings> {
  @override
  void initState() {
    super.initState();
    UserController.instance.loadInitialData();
  }

  @override
  Widget build(BuildContext context) {
    final controller = UserController.instance;

    return Scaffold(
      appBar: MyAppHeader(
        title: 'user_settings'.tr,
        width: MediaQuery.of(context).size.width,
      ),
      body: Obx(
        () => controller.isInitializingProfile.value
            ? const LoadingList()
            : SafeArea(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProfileHeaderCard(controller: controller),
                      const SizedBox(height: 10),
                      SectionTitle(title: 'personal_information'.tr),
                      const SizedBox(height: 10),

                      MyInputTextFeild(
                        focus: true,
                        controller: controller.bioController,
                        validator: MyValidator.mixLong,
                        labelText: 'write_short_bio'.tr,
                        prefixIcon: const Icon(Icons.description_outlined),
                        maxLines: 6,
                        suffixIcon: Obx(
                          () => controller.bioText.value.trim().isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  onPressed: controller.bioController.clear,
                                  icon: const Icon(Icons.close),
                                ),
                        ),
                      ),

                      const SizedBox(height: 20),
                      SectionTitle(title: 'attachments'.tr),
                      const SizedBox(height: 10),
                      CvUploader(controller: controller),
                      const SizedBox(height: 24),
                      _SaveButton(controller: controller),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  final UserController controller;

  const _SaveButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed:
                  controller.isSaving.value ||
                      controller.isLoading ||
                      controller.isInitializingProfile.value
                  ? null
                  : () async {
                      await controller.updateUserProfile();
                    },
              icon: controller.isSaving.value
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                controller.isSaving.value ? 'saving'.tr : 'save_changes'.tr,
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
