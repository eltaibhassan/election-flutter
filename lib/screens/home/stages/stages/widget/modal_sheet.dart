import 'dart:async';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/models/appeal.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/screens/home/stages/stages/widget/new_feature_image.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/function/validator.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:election/utils/widget/input.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

void showAppealBottomSheet(
  BuildContext context, {
  required String type,
  required String title,
  String? filedAgainst,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) =>
        AppealBottomSheet(type: type, title: title, filedAgainst: filedAgainst),
  );
}

class AppealBottomSheet extends StatefulWidget {
  final String type;
  final String title;
  final String? filedAgainst;

  const AppealBottomSheet({
    super.key,
    required this.type,
    required this.title,
    this.filedAgainst,
  });

  @override
  State<AppealBottomSheet> createState() => _AppealBottomSheetState();
}

class _AppealBottomSheetState extends State<AppealBottomSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _textCtrl = TextEditingController();

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    PackageInfoController.instance.clearImages();
    // An unsent appeal belongs to the profile it was written for; a submission
    // in flight locks the profile switcher.
    ElectoralProfileController.instance.registerGuard(
      this,
      ProfileGuard(
        dirty: () =>
            _textCtrl.text.trim().isNotEmpty ||
            PackageInfoController.instance.images.isNotEmpty,
        busy: () => _isSubmitting,
        discard: () {
          _textCtrl.clear();
          PackageInfoController.instance.clearImages();
        },
      ),
    );
  }

  @override
  void dispose() {
    if (Get.isRegistered<ElectoralProfileController>()) {
      ElectoralProfileController.instance.unregisterGuard(this);
    }
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // The appeal is bound to the profile that was active when Send was pressed:
    // the represented voter is derived by the server from the delegation, and
    // nothing is sent for an unusable profile.
    final profile = ElectoralProfileController.instance;
    if (profile.blocked) {
      buildSnackError(
        desc: (profile.blockedReasonKey ?? 'delegation_not_usable').tr,
      );
      return;
    }
    final delegationFields = profile.delegationFields;

    final epoch = SessionEpoch.value;
    try {
      setState(() => _isSubmitting = true);

      final fileUrls = <String>[];

      for (final image in List.of(PackageInfoController.instance.images)) {
        final formData = dio.FormData.fromMap({
          'file': await dio.MultipartFile.fromFile(image.path),
          // As on the web: the appeals folder is what appeal reviewers may open.
          'directory': 'appeals',
        });

        final fileUrl = await Api.uploadFile(
          path: Paths.storage,
          formData: formData,
        );

        if (fileUrl != null && fileUrl.toString().trim().isNotEmpty) {
          fileUrls.add(fileUrl);
        }
      }

      if (!mounted || epoch != SessionEpoch.value) return;
      final appeal = AppealModel(
        type: widget.type,
        filedAgainst: widget.filedAgainst,
        summary: _textCtrl.text.trim(),
        attachments: fileUrls,
      );
      // final data = {
      //   'type': widget.type,
      //   'filedAgainst': widget.filedAgainst,
      //   'summary': _textCtrl.text.trim(),
      //   'attachments': fileUrls,
      // };

      final res = await Api.postApi(
        path: Paths.appeal,
        data: {...appeal.toJson(), ...delegationFields},
      );

      if (!mounted || epoch != SessionEpoch.value) return;

      if (res.data is Map && res.data['ok'] == true) {
        PackageInfoController.instance.clearImages();
        _textCtrl.clear();
        if (delegationFields.isNotEmpty) {
          unawaited(DelegationController.instance.fetch());
        }
        Get.back();
        buildSnackSuccess(desc: "appeal_sent_successfully".tr);
        return;
      }

      buildSnackError(desc: "something_went_wrong".tr);
    } catch (e) {
      if (epoch == SessionEpoch.value) Api.showApiError(e);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: media.viewInsets.bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: theme.textTheme.headlineMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: _isSubmitting ? null : () => Get.back(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                MyInputTextFeild(
                  focus: true,
                  controller: _textCtrl,
                  validator: MyValidator.mixLong,
                  labelText: "summary".tr,
                  maxLines: 5,
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: c.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                  child: ProcessImageScreen(
                    width: 100,
                    lableName: "attachments".tr,
                  ),
                ),
                const SizedBox(height: 16),
                const DelegatedSummaryLine(action: DelegatedAction.appeal),
                SizedBox(
                  width: double.infinity,
                  child: _isSubmitting
                      ? SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: null,
                            child: const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      : Obx(
                          () => MyElevatedButton(
                            // An unusable delegated identity can never be submitted.
                            onPressed:
                                ElectoralProfileController.instance.blocked
                                ? null
                                : _submit,
                            lable: "save".tr,
                          ),
                        ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
