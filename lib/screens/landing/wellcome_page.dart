import 'package:election/screens/more/privacy.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/screens/auth/phone_auth_screen.dart';
import 'package:election/screens/more/terms_and_conditions.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:election/utils/widget/icon_button_save.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [const Color(0xFF0F172A), const Color(0xFF111827)]
                : [const Color(0xFFF8FAFC), const Color(0xFFEFF6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Logo
                    Hero(
                      tag: 'app_logo',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Image.asset(
                          logoAssImage,
                          height: size.height * 0.22,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),

                    // Title
                    Text(
                      "${'welcome_to_app'.tr} (${'app_name'.tr})",
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        fontSize: size.width * .055,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Copy
                    _ConsentParagraph(),
                    const SizedBox(height: 24),

                    // Primary CTA
                    SizedBox(
                      width: double.infinity,
                      child: MyElevatedButton(
                        vpadding: 4,
                        iconData: Icons.check_rounded,
                        onPressed: () =>
                            Get.offAll(() => const PhoneAuthScreen()),
                        lable: "agree_and_continue".tr,
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Secondary: language toggle
                    SizedBox(
                      width: 200,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.translate_rounded, size: 18),
                        label: Text(
                          ThemeSettingController.instance.isArabic
                              ? "english".tr
                              : "arabic".tr,
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            vertical: 7,
                            horizontal: 16,
                          ),
                          foregroundColor: myPrimary,
                          side: BorderSide(
                            color: myPrimary.withValues(alpha: .35),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () =>
                            ThemeSettingController.instance.changeLocale(),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConsentParagraph extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(
      height: 1.5,
      fontSize: size.width * .045,
    );

    return Text.rich(
      TextSpan(
        text: "${'read_our'.tr} ",
        style: baseStyle,
        children: [
          TextSpan(
            text: "${'privacy_policy'.tr}. ",
            style: baseStyle?.copyWith(
              color: myPrimary,
              fontWeight: FontWeight.w600,
            ),
            recognizer: TapGestureRecognizer()
              ..onTap = () => Get.to(() => const PrivacyPage()),
          ),
          TextSpan(text: '${'tap_agree_and_continue'.tr} ', style: baseStyle),
          TextSpan(
            text: 'terms_and_conditions'.tr,
            style: baseStyle?.copyWith(
              color: myPrimary,
              fontWeight: FontWeight.w600,
            ),
            recognizer: TapGestureRecognizer()
              ..onTap = () => Get.to(() => const TermsAndConditions()),
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
