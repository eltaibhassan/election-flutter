import 'dart:ui';

import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/small_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

class ContactUsAuthWidget extends StatelessWidget {
  final double? iconSize;
  final Color? iconColor;
  final Color? bgColor;

  const ContactUsAuthWidget({
    super.key,
    this.iconSize,
    this.iconColor,
    this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (AppSettingController.instance.isLoading) {
        return _ShimmerRow(
          itemCount: 5,
          height: (iconSize ?? 22) + 12,
          width: (iconSize ?? 22) + 36,
        );
      }
      final setting = AppSettingController.instance.appSetting;
      if (setting == null) {
        return _ErrorBox(
          message: "تعذر تحميل بيانات التواصل",
          onRetry: () =>
              AppSettingController.instance.getAppSettings(), // إن توفرت
        );
      }

      // بطاقة شبه شفافة + تدرّج خفيف
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SmallIcon(
                  icon: Icons.call,
                  iconSize: iconSize ?? 22,
                  iconColor: iconColor ?? Colors.white,
                  bgColor: bgColor ?? Colors.black,
                  onPressed: () => _call(setting.phone),
                ),
                SizedBox(width: 2),
                SmallIcon(
                  iconWidget: FaIcon(
                    FontAwesomeIcons.whatsapp,
                    size: iconSize ?? 22,
                    color: iconColor ?? Colors.white,
                  ),
                  iconSize: iconSize ?? 22,
                  iconColor: iconColor ?? Colors.white,
                  bgColor: bgColor ?? const Color(0xFF25D366),
                  onPressed: () => _whats(setting.whatsapp),
                ),
                SizedBox(width: 2),
                SmallIcon(
                  iconWidget: FaIcon(
                    FontAwesomeIcons.globe,
                    size: iconSize ?? 20,
                    color: iconColor ?? Colors.white,
                  ),
                  iconSize: iconSize ?? 20,
                  iconColor: iconColor ?? Colors.white,
                  bgColor: bgColor ?? Colors.black,
                  onPressed: () => _go(setting.website),
                ),
                SizedBox(width: 2),

                SmallIcon(
                  iconWidget: FaIcon(
                    FontAwesomeIcons.facebookF,
                    size: iconSize ?? 20,
                    color: iconColor ?? Colors.white,
                  ),
                  iconSize: iconSize ?? 20,
                  iconColor: iconColor ?? Colors.white,
                  bgColor: bgColor ?? const Color(0xFF1877F2),
                  onPressed: () => _go(setting.facebook),
                ),
                SizedBox(width: 2),
                SmallIcon(
                  iconWidget: FaIcon(
                    FontAwesomeIcons.xTwitter,
                    size: iconSize ?? 18,
                    color: iconColor ?? Colors.white,
                  ),
                  iconSize: iconSize ?? 18,
                  iconColor: iconColor ?? Colors.white,
                  bgColor: bgColor ?? Colors.black,
                  onPressed: () => _go(setting.twitter),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  // === Actions ===
  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    await appLaunchPhone(phone: phone);
  }

  Future<void> _whats(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final encoded = Uri.encodeComponent("السلام عليكم\n");
    await appLaunchUrl(link: 'whatsapp://send?phone=$phone&text=$encoded');
  }

  Future<void> _go(String? url) async {
    if (url == null || url.isEmpty) return;
    await appLaunchUrl(link: url);
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const _ErrorBox({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.errorContainer.withValues(alpha: .25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.errorContainer),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.info_outline, color: c.error),
          const SizedBox(width: 8),
          Text(message, style: t.bodySmall),
          if (onRetry != null) ...[
            const SizedBox(width: 10),
            TextButton(onPressed: onRetry, child: const Text("إعادة المحاولة")),
          ],
        ],
      ),
    );
  }
}

/// وميض تحميل بسيط لعناصر أفقية
class _ShimmerRow extends StatelessWidget {
  final int itemCount;
  final double height;
  final double width;
  const _ShimmerRow({this.itemCount = 4, this.height = 42, this.width = 56});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 12,
      children: List.generate(
        itemCount,
        (_) => _ShimmerBox(
          width: width,
          height: height,
          color: c.surfaceContainerHighest.withValues(alpha: .5),
        ),
      ),
    );
  }
}

class _ShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final Color color;
  const _ShimmerBox({
    required this.width,
    required this.height,
    required this.color,
  });

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();
  late final Animation<double> _a = Tween(
    begin: .25,
    end: .85,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: widget.color.withValues(alpha: _a.value),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
