import 'dart:math' as math;

import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/screens/more/notification.dart';
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/style/icon_theme.dart';

class MyAppHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final bool main;
  final bool home;
  final Widget? icon;
  final bool enableSearch;
  final double width;

  const MyAppHeader({
    super.key,
    this.title = "Home",
    this.subtitle,
    this.main = false,
    this.home = false,
    this.icon,
    this.enableSearch = false,
    required this.width,
  });

  @override
  Size get preferredSize {
    final baseHeight = main && home ? width * .24 : width * .17;
    final extraHeight =
        enableSearch && VoterController.instance.isSearching == true ? 50 : 7;
    final height = baseHeight + extraHeight;
    if (main) return Size.fromHeight(height);
    // A header with a close button must also hold that icon and the title on
    // narrow screens and with large system text. 1.34 is the title's line
    // height; 42 is the padding and spacing around the row (5 + 15 + 10 + 12).
    final title =
        WidgetsBinding.instance.platformDispatcher.scaleFontSize(width * .05) *
        1.34;
    final row = math.max(
      MyIconTheme.lightIconTheme.size!,
      title.ceilToDouble(),
    );
    return Size.fromHeight(math.max(height, row + 42));
  }

  bool get _isLight => ThemeSettingController.instance.isLightTheme;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Container(
      padding: const EdgeInsets.only(bottom: 15, top: 5),
      decoration: buildHeaderBoxDecoration(),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 10.0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(width: hPadding),
                  main && home
                      ? Image.asset(
                          logoAssImage,
                          height: size.width * .15,
                          width: size.width * .15,
                        )
                      : const SizedBox(width: 0),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: Theme.of(context).textTheme.bodyMedium!
                                .copyWith(
                                  fontSize: size.width * .04,
                                  color: main && home && _isLight
                                      ? myPrimary
                                      : Colors.white,
                                ),
                          ),
                        Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: Theme.of(context).textTheme.headlineSmall!
                              .copyWith(
                                fontSize: size.width * .05,
                                color: main && home && _isLight
                                    ? myPrimary
                                    : Colors.white,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      icon ?? const SizedBox(width: 0),
                      !main ? closeButomn() : const SizedBox(width: 5),
                      main && home
                          ? Row(
                              children: [
                                if (enableSearch == true) ...[
                                  _CircleButton(
                                    iconData: Icons.search,
                                    tooltip: 'Search',
                                    size: size.width * .056,
                                    onTap: () => VoterController.instance
                                        .setSearch(true),
                                    bg: _isLight
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: .08),
                                    fg: _isLight ? myPrimary : Colors.white,
                                  ),
                                  SizedBox(width: 10),
                                ],
                                // Electoral profile switcher: only for voters with an
                                // approved delegation (nothing otherwise).
                                ProfileAvatarButton(size: size.width * .09),
                                const SizedBox(width: 10),
                                _CircleButton(
                                  iconWidget: FaIcon(
                                    FontAwesomeIcons.bell,
                                    size: size.width * .056,
                                    color: _isLight ? myPrimary : Colors.white,
                                  ),
                                  tooltip: 'Notifications',
                                  size: size.width * .056,
                                  onTap: () =>
                                      Get.to(() => const NotificationsScreen()),
                                  bg: _isLight
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: .08),
                                  fg: _isLight ? myPrimary : Colors.white,
                                  badge: true,
                                ),
                              ],
                            )
                          : const SizedBox(width: 0),
                    ],
                  ),
                  const SizedBox(width: 20),
                ],
              ),

              Obx(() {
                return VoterController.instance.isSearching == true
                    ? Padding(
                        padding: const EdgeInsets.only(
                          left: 16,
                          right: 16,
                          top: 8,
                        ),
                        child: TextFormField(
                          controller: VoterController.instance.searchController,
                          decoration: InputDecoration(
                            hintText: "search".tr,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.cancel),
                              onPressed: () =>
                                  VoterController.instance.setSearch(
                                    !VoterController.instance.isSearching,
                                  ),
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 0,
                              horizontal: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: VoterController.instance.search,
                        ),
                      )
                    : const SizedBox(height: 12);
              }),

              // if () ...[
              //   const SizedBox(height: 12),
              //   ,
              // ],
            ],
          ),
        ),
      ),
    );
  }

  Widget closeButomn() {
    return InkWell(
      onTap: () => Get.back(),
      child: const Icon(Icons.close, color: Colors.white),
    );
  }

  BoxDecoration buildHeaderBoxDecoration() {
    if (home) {
      return const BoxDecoration();
    }
    return BoxDecoration(
      borderRadius: const BorderRadius.only(
        bottomRight: Radius.circular(20.0),
        bottomLeft: Radius.circular(20.0),
      ),
      color: ThemeSettingController.instance.isLightTheme
          ? myPrimary
          : DarkThemeColor.primaryLight,
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData? iconData;
  final Widget? iconWidget;
  final String? tooltip;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final bool badge;
  final double size;

  const _CircleButton({
    this.iconData,
    this.iconWidget,
    this.tooltip,
    required this.onTap,
    required this.bg,
    required this.fg,
    this.badge = false,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final childIcon = iconData ?? Icons.circle;

    return Tooltip(
      message: tooltip ?? '',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeInOut,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: iconWidget ?? Icon(childIcon, size: size, color: fg),
            ),
          ),
          if (badge)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                height: 10,
                width: 10,
                decoration: BoxDecoration(
                  color: Colors.redAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
