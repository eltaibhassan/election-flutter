import 'dart:io';

import 'package:election/controllers/delegation_controller.dart';
import 'package:election/models/delegation.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/function/delegation_validation.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:election/utils/widget/input.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// "Delegate a Voter" / edit a pending request. Proxy phone + a delegation
/// document image (both mandatory), preview, replacement and a loading state.
void showDelegationSheet(BuildContext context, {MyDelegation? editing}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => DelegationSheet(editing: editing),
  );
}

class DelegationSheet extends StatefulWidget {
  const DelegationSheet({super.key, this.editing, this.picker});

  final MyDelegation? editing;

  /// Overridable in tests (the image picker is a platform channel).
  final Future<XFile?> Function()? picker;

  @override
  State<DelegationSheet> createState() => _DelegationSheetState();
}

class _DelegationSheetState extends State<DelegationSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _phone = TextEditingController(
    text: widget.editing?.proxy?.phone ?? '',
  );
  XFile? _image;
  String? _imageError;
  String? _apiError;
  bool _submitted = false;
  bool _touched = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  bool get _editing => widget.editing != null;

  Future<void> _pick() async {
    final picked =
        await (widget.picker?.call() ??
            ImagePicker().pickImage(
              source: ImageSource.gallery,
              imageQuality: 85,
            ));
    if (picked == null || !mounted) return;
    final error = delegationImageError(
      path: picked.path,
      bytes: await picked.length(),
    );
    setState(() {
      // A rejected file never replaces a previously chosen valid one.
      _imageError = error;
      if (error == null) _image = picked;
    });
  }

  Future<void> _submit() async {
    final controller = DelegationController.instance;
    if (controller.isSubmitting.value) return;
    setState(() {
      _touched = true;
      _apiError = null;
    });
    final formOk = _formKey.currentState?.validate() ?? false;
    final needsImage = !_editing;
    if (!formOk || (needsImage && _image == null) || _imageError != null) {
      if (needsImage && _image == null) {
        setState(() => _imageError ??= 'delegation_document_required');
      }
      return;
    }
    final error = _editing
        ? await controller.editPending(
            id: widget.editing!.id,
            phone: _phone.text.trim() == (widget.editing!.proxy?.phone ?? '')
                ? null
                : _phone.text,
            image: _image,
          )
        : await controller.submit(phone: _phone.text, image: _image);
    if (!mounted) return;
    if (error == null) {
      if (_editing) {
        Get.back();
        buildSnackSuccess(desc: 'delegation_updated'.tr);
      } else {
        setState(() => _submitted = true);
      }
      return;
    }
    setState(() => _apiError = error.tr);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final controller = DelegationController.instance;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.fromLTRB(16, 16, 16, media.viewInsets.bottom + 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
        child: SingleChildScrollView(
          child: _submitted
              ? _success(theme)
              : Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _editing
                                  ? 'delegation_edit_request'.tr
                                  : 'delegate_a_voter'.tr,
                              style: theme.textTheme.headlineMedium,
                            ),
                          ),
                          Obx(
                            () => IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: controller.isSubmitting.value
                                  ? null
                                  : () => Get.back(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_apiError != null) ...[
                        Container(
                          key: const Key('delegation-api-error'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _apiError!,
                            style: TextStyle(color: c.onErrorContainer),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      MyInputTextFeild(
                        controller: _phone,
                        labelText: 'delegation_proxy_phone'.tr,
                        helperText: 'delegation_proxy_phone_hint'.tr,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        validator: (v) {
                          final key = delegationPhoneError(v);
                          return key?.tr;
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${'delegation_document'.tr} *',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _preview(c),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('delegation-pick-image'),
                        onPressed: _pick,
                        icon: const Icon(Icons.image_outlined),
                        label: Text(
                          _image == null
                              ? 'delegation_choose_image'.tr
                              : 'delegation_replace_image'.tr,
                        ),
                      ),
                      if (_imageError != null ||
                          (_touched && _image == null && !_editing))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            (_imageError ?? 'delegation_document_required').tr,
                            key: const Key('delegation-image-error'),
                            style: TextStyle(color: c.error, fontSize: 12),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'delegation_image_help'.tr,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      const SizedBox(height: 20),
                      Obx(
                        () => MyElevatedButton(
                          key: const Key('delegation-submit'),
                          loading: controller.isSubmitting.value,
                          iconData: Icons.send_rounded,
                          lable: _editing ? 'save'.tr : 'delegation_submit'.tr,
                          onPressed: _submit,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Obx(
                        () => TextButton(
                          key: const Key('delegation-cancel'),
                          onPressed: controller.isSubmitting.value
                              ? null
                              : () => Get.back(),
                          child: Text('cancel'.tr),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _preview(ColorScheme c) {
    if (_image == null) {
      return Container(
        height: 120,
        decoration: BoxDecoration(
          color: c.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: Icon(Icons.image_outlined, color: c.outline, size: 36),
      );
    }
    return ClipRRect(
      key: const Key('delegation-preview'),
      borderRadius: BorderRadius.circular(14),
      child: Image.file(
        File(_image!.path),
        height: 180,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Container(
          height: 120,
          alignment: Alignment.center,
          child: Text(_image!.name),
        ),
      ),
    );
  }

  Widget _success(ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        const Icon(Icons.check_circle_rounded, color: myPrimary, size: 56),
        const SizedBox(height: 12),
        Text(
          'delegation_submitted'.tr,
          key: const Key('delegation-success'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 20),
        ElevatedButton(onPressed: () => Get.back(), child: Text('close'.tr)),
      ],
    );
  }
}
