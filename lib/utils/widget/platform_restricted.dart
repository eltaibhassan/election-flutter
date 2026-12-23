import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Official application website (INTIKHAB-VOTER-ACCESS-CONTROL-01).
const intikhabWebsiteUrl = 'https://intikhab.app';

/// Replaces every protected voter screen while the election does not allow
/// this platform. The child is not built, so no electoral list or action
/// mounts underneath the message. Account controls (language, logout) live
/// outside this widget and stay available.
class PlatformRestrictionGate extends StatelessWidget {
  const PlatformRestrictionGate({
    super.key,
    required this.child,
    this.restricted,
    this.onRefresh,
    this.onOpenWebsite,
  });

  final Widget child;

  /// Overrides the controller state (tests).
  final bool? restricted;
  final Future<void> Function()? onRefresh;
  final Future<void> Function()? onOpenWebsite;

  @override
  Widget build(BuildContext context) {
    final override = restricted;
    if (override != null) {
      return override ? _screen() : child;
    }
    return Obx(
      () => ElectionSettingController.instance.platformRestricted.value
          ? _screen()
          : child,
    );
  }

  Widget _screen() => PlatformRestrictedScreen(
    onRefresh:
        onRefresh ??
        () async {
          await ElectionSettingController.instance.getElectionSettings();
        },
    onOpenWebsite:
        onOpenWebsite ?? () => appLaunchUrl(link: intikhabWebsiteUrl),
  );
}

class PlatformRestrictedScreen extends StatelessWidget {
  const PlatformRestrictedScreen({
    super.key,
    required this.onRefresh,
    required this.onOpenWebsite,
  });

  final Future<void> Function() onRefresh;
  final Future<void> Function() onOpenWebsite;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF1F2A37);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF5B6775);
    final cardColor = isDark ? DarkThemeColor.primaryDark : Colors.white;

    final card = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: myPrimary.withValues(alpha: 0.16)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 40,
                    backgroundColor: myPrimary,
                    child: Icon(Icons.language, color: Colors.white, size: 40),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'platform_web_only_title'.tr,
                    key: const Key('platform-restricted-title'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: titleColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'platform_web_only_message'.tr,
                    key: const Key('platform-restricted-message'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: bodyColor, height: 1.5),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton(
                    key: const Key('platform-open-website'),
                    onPressed: () => onOpenWebsite(),
                    child: Text('platform_open_website'.tr),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // Pull to refresh is the explicit retry: it re-reads the access status. The card is centered in the
    // viewport and scrolls instead of overflowing on a short screen.
    return RefreshIndicator(
      color: myPrimary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: card,
            ),
          ],
        ),
      ),
    );
  }
}
