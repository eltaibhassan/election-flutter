import 'package:election/utils/constants/color.dart';
import 'package:material_ui/material_ui.dart';

class CheckListTile extends StatelessWidget {
  final bool value;
  final String lable; // ملاحظة: الأفضل label
  final ValueChanged<bool?> onChanged;
  final bool? enabled;

  const CheckListTile({
    super.key,
    required this.value,
    required this.lable,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: enabled == true ? onChanged : null,
      title: Text(lable, style: Theme.of(context).textTheme.bodyMedium),
      activeColor: myPrimary,
      enabled: enabled ?? true,
      controlAffinity:
          ListTileControlAffinity.leading, // << يظهر صندوق الشيك قبل العنوان
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      visualDensity: VisualDensity.compact,
    );
  }
}
