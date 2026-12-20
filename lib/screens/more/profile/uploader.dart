// uploader.dart
import 'package:election/controllers/user_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class CvUploader extends StatelessWidget {
  final UserController controller;
  const CvUploader({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Obx(() {
      final file = controller.cvFile.value;
      final hasRemoteCv = controller.cvUrl.value.isNotEmpty;
      final hasCv = file != null || hasRemoteCv;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest.withValues(alpha: .35),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: c.outlineVariant.withValues(alpha: .45),
              ),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              leading: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: c.primaryContainer.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.picture_as_pdf_outlined, color: c.primary),
              ),
              title: Text(
                hasCv ? (file?.name ?? 'uploaded_cv'.tr) : 'no_cv_uploaded'.tr,
                style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                hasCv
                    ? 'you_can_replace_or_delete_this_file'.tr
                    : 'supported_files_pdf_doc_docx'.tr,
              ),
              trailing: hasCv
                  ? PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'open') controller.openCv();
                        if (value == 'replace') controller.pickCvFile();
                        if (value == 'delete') controller.removeCv();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'open', child: Text('open'.tr)),
                        PopupMenuItem(
                          value: 'replace',
                          child: Text('replace'.tr),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('delete'.tr),
                        ),
                      ],
                    )
                  : TextButton.icon(
                      onPressed: controller.pickCvFile,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text('upload'.tr),
                    ),
            ),
          ),
        ],
      );
    });
  }
}
