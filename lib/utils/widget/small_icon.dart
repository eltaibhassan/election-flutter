import 'package:material_ui/material_ui.dart';

class SmallIcon extends StatelessWidget {
  final IconData? icon;
  final Widget? iconWidget;
  final Color? iconColor;
  final Color? bgColor;
  final double? iconSize;
  final VoidCallback? onPressed;
  const SmallIcon({
    super.key,
    this.icon,
    this.iconWidget,
    this.iconColor,
    this.bgColor,
    this.iconSize,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(iconSize ?? 20),
          color: bgColor ?? Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey[900]!,
              offset: const Offset(.7, .7),
              blurRadius: 4,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child:
              iconWidget ??
              Icon(
                icon ?? Icons.save,
                color: iconColor ?? Colors.black,
                size: iconSize ?? 20,
              ),
        ),
      ),
    );
  }
}
