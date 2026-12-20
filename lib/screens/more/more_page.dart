import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/app_setting_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/screens/more/aboutapp.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/screens/more/privacy.dart';
import 'package:election/screens/more/terms_and_conditions.dart';
import 'package:election/screens/more/profile/user_setting.dart';
import 'package:election/utils/widget/header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import 'dart:io' show Platform;

import 'package:share_plus/share_plus.dart';

class MorePage extends StatefulWidget {
  const MorePage({super.key});
  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> with TickerProviderStateMixin {
  String appVersion = "1.0.1";

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final size = MediaQuery.of(context).size;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: MyAppHeader(title: "menu_more".tr, main: true, width: size.width),
      body: Stack(
        children: [
          // _HeaderGradient(colorScheme: c),
          SafeArea(
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        _SectionTitle(title: "settings".tr),
                        const SizedBox(height: 10),
                        _Tile(
                          icon: Icons.info_outline,
                          title: "user_settings".tr,
                          subtitle: "setup_your_user_personal_info".tr,
                          onTap: () => Get.to(() => const UserSettings()),
                        ),
                        _Tile(
                          icon: Icons.language,
                          trailing: _LanguageMenu(),
                          title: "change_language".tr,
                          subtitle:
                              "${"current_language".tr} ${ThemeSettingController.instance.isArabic ? "arabic".tr : "english".tr}",
                          onTap: null,
                        ),
                        _Tile(
                          iconWidget: FaIcon(
                            FontAwesomeIcons.lightbulb,
                            size: 22,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                          trailing: _ThemeSwitch(),
                          title: "night_mode".tr,
                          subtitle: "change_night_mode".tr,
                          onTap: null,
                        ),

                        const SizedBox(height: 18),
                        _SectionTitle(title: "about_the_app".tr),
                        const SizedBox(height: 10),
                        _Tile(
                          icon: Icons.info_outline,
                          title: '${"about_app".tr} ${"app_name".tr}',
                          subtitle: '${"what_is".tr} ${"app_name".tr}',
                          onTap: () => Get.to(() => const AboutApp()),
                        ),
                        _Tile(
                          icon: Icons.share,
                          title: "share_app".tr,
                          subtitle: "share_app_des".tr,
                          onTap: _shareApp,
                        ),

                        const SizedBox(height: 18),
                        _SectionTitle(title: "legal".tr),
                        const SizedBox(height: 10),
                        _InlineLinks(
                          leftLabel: "privacy_policy".tr,
                          rightLabel: "terms_and_conditions".tr,
                          onLeft: () => Get.to(() => const PrivacyPage()),
                          onRight: () =>
                              Get.to(() => const TermsAndConditions()),
                        ),

                        const SizedBox(height: 24),
                        _LogoutButton(onTap: AuthenController.instance.logout),

                        const SizedBox(height: 40),
                        Text(
                          _versionText(),
                          style: t.bodySmall?.copyWith(color: c.outline),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _versionText() {
    final v = PackageInfoController.instance.packageInfo?.version ?? appVersion;
    return "${"version_no".tr}  $v";
  }

  // ===== helpers =====
  void _shareApp() async {
    try {
      final msg = Platform.isAndroid
          ? "يمكن تحميل تطبيق انصراف الطلاب من قوقل بلاي: ${AppSettingController.instance.appSetting?.googlePlay}"
          : "يمكن تحميل تطبيق انصراف الطلاب من App Store: ${AppSettingController.instance.appSetting?.appStore}";

      SharePlus.instance.share(ShareParams(text: msg));
    } catch (_) {
      /* ignore */
    }
  }
}

// ===== widgets =====

// class _HeaderGradient extends StatelessWidget {
//   final ColorScheme colorScheme;
//   const _HeaderGradient({required this.colorScheme});

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       height: 260,
//       decoration: BoxDecoration(
//         gradient: LinearGradient(
//           begin: Alignment.topCenter,
//           end: Alignment.bottomCenter,
//           colors: [
//             colorScheme.primaryContainer.withValues(alpha: .55),
//             colorScheme.surface,
//           ],
//         ),
//       ),
//     );
//   }
// }

// class _ProfileCard extends StatelessWidget {
//   final String version;
//   final ColorScheme colorScheme;
//   const _ProfileCard({required this.version, required this.colorScheme});

//   @override
//   Widget build(BuildContext context) {
//     final t = Theme.of(context).textTheme;
//     return Container(
//       decoration: BoxDecoration(
//         color: colorScheme.surface.withValues(alpha: .9),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(
//           color: colorScheme.outlineVariant.withValues(alpha: .5),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black12,
//             blurRadius: 14,
//             offset: const Offset(0, 6),
//           ),
//         ],
//       ),
//       padding: const EdgeInsets.all(16),
//       child: Row(
//         children: [
//           CircleAvatar(
//             radius: 28,
//             backgroundColor: colorScheme.primary.withValues(alpha: .1),
//             child: Icon(
//               Icons.shield_moon_outlined,
//               color: colorScheme.primary,
//               size: 28,
//             ),
//           ),
//           const SizedBox(width: 12),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   "app_name".tr,
//                   style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
//                 ),
//                 const SizedBox(height: 4),
//                 Text("حافظ على خروج آمن ومنظم للطلاب", style: t.bodySmall),
//               ],
//             ),
//           ),
//           Container(
//             padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//             decoration: BoxDecoration(
//               color: colorScheme.primaryContainer.withValues(alpha: .45),
//               borderRadius: BorderRadius.circular(12),
//             ),
//             child: Text(version, style: t.labelMedium),
//           ),
//         ],
//       ),
//     );
//   }
// }

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          width: 6,
          height: 18,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData? icon;
  final Widget? iconWidget;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _Tile({
    this.icon,
    this.iconWidget,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.outlineVariant.withValues(alpha: .5)),
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.secondaryContainer.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      iconWidget ??
                      Icon(
                        icon ?? Icons.info_outline,
                        size: 22,
                        color: c.onSecondaryContainer,
                      ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: t.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                          color: t.bodySmall?.color?.withValues(alpha: .85),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    FaIcon(
                      Get.find<ThemeSettingController>().isArabic
                          ? FontAwesomeIcons.angleLeft
                          : FontAwesomeIcons.angleRight,
                      size: 18,
                      color: c.outline,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineLinks extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final VoidCallback onLeft;
  final VoidCallback onRight;
  const _InlineLinks({
    required this.leftLabel,
    required this.rightLabel,
    required this.onLeft,
    required this.onRight,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final linkStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(decoration: TextDecoration.underline, color: c.secondary);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          onPressed: onLeft,
          child: Text(leftLabel, style: linkStyle),
        ),
        const SizedBox(height: 20, child: VerticalDivider(width: 16)),
        TextButton(
          onPressed: onRight,
          child: Text(rightLabel, style: linkStyle),
        ),
      ],
    );
  }
}

class _LanguageMenu extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ctrl = ThemeSettingController.instance;
    return PopupMenuButton<String>(
      tooltip: "change_language".tr,
      onSelected: (_) => ctrl.changeLocale(),
      itemBuilder: (_) => [
        PopupMenuItem(value: "ar", child: Text('arabic'.tr)),
        PopupMenuItem(value: "en", child: Text('english'.tr)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer
              .withValues(alpha: .4),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(ctrl.isArabic ? "arabic".tr : "english".tr),
      ),
    );
  }
}

class _ThemeSwitch extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ctrl = ThemeSettingController.instance;
    return Switch(
      value: !ctrl.isLightTheme,
      onChanged: (_) => ctrl.changeTheme(),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final VoidCallback onTap;
  const _LogoutButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    // final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: 180,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          "logout".tr,
          style: t.bodyMedium?.copyWith(color: Colors.white),
        ),
      ),
    );
  }
}
