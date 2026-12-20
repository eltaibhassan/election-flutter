import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class MyInputTextFeild extends StatelessWidget {
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String labelText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final TextInputType? keyboardType;
  final bool enabled;
  final int? maxLines;
  final bool? focus;

  final TextDirection? textDirection;
  final List<TextInputFormatter>? formatter;
  final ValueChanged<String?>? onChanged;
  final bool? obscureText;

  const MyInputTextFeild({
    super.key,
    required this.controller,
    this.validator,
    required this.labelText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.keyboardType,
    this.enabled = true,
    this.maxLines,
    this.focus,
    this.textDirection,
    this.formatter,
    this.onChanged,
    this.obscureText,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return TextFormField(
      inputFormatters: formatter ?? [],
      controller: controller,
      autofocus: focus ?? false,
      textDirection: textDirection,
      validator: validator,
      keyboardType: keyboardType ?? TextInputType.text,
      onChanged: onChanged ?? (val) {},
      obscureText: obscureText ?? false,
      decoration: InputDecoration(
        label: Text(labelText),
        labelStyle: Theme.of(context).textTheme.bodyMedium!
            .copyWith(fontSize: size.width * .05),
        prefixIcon: prefixIcon,
        helperText: helperText,
        suffixIcon: suffixIcon,
        enabled: enabled,
      ),
      maxLines: maxLines ?? 1,
    );
  }
}
