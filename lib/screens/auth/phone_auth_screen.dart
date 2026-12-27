import 'package:election/controllers/otp_controllers.dart';
import 'package:election/controllers/signup_controller.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/screens/home/root_screen.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/screens/auth/otp_page.dart';
import 'package:election/screens/more/contact_us_home.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/function/validator.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:election/utils/widget/input.dart';
import 'package:country_pickers/country.dart';
import 'package:country_pickers/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

class PhoneAuthScreen extends StatefulWidget {
  const PhoneAuthScreen({super.key});

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final _shellKey = GlobalKey<FormState>();
  final _phoneKey = GlobalKey<FormState>();

  Country _selectedCountry = CountryPickerUtils.getCountryByIsoCode('QA');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final size = MediaQuery.of(context).size;
    final isArabic = ThemeSettingController.instance.isArabic;

    return Scaffold(
      backgroundColor: myPrimary,
      body: SafeArea(
        bottom: false,
        child: Column(
          // crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: ContactUsAuthWidget(
                  iconColor: Colors.white,
                  bgColor: const Color(0xFF025860),
                ),
              ),
            ),

            SizedBox(height: size.height * .14),
            // App name centered at bottom of colored header
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              child: Text(
                'app_name'.tr,
                textAlign: TextAlign.center,
                style: t.textTheme.headlineLarge?.copyWith(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .4,
                ),
              ),
            ),

            // Body card
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Form(
                      key: _shellKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Title
                          Text(
                            'login'.tr,
                            style: t.textTheme.headlineMedium?.copyWith(
                              color: myPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Segmented switch
                          const SizedBox(height: 20),

                          AnimatedCrossFade(
                            secondChild: Container(),
                            crossFadeState: CrossFadeState.showFirst,
                            duration: const Duration(milliseconds: 220),
                            firstCurve: Curves.easeOut,
                            secondCurve: Curves.easeOut,
                            sizeCurve: Curves.easeOut,
                            firstChild: Form(
                              key: _phoneKey,
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              child: _buildPhoneLogin(isArabic),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // CTA
                          Obx(() {
                            return MyElevatedButton(
                              loading:
                                  UserController.instance.isLoading ||
                                  AuthenController
                                      .instance
                                      .isRequestingCode
                                      .value,
                              vpadding: 4,
                              iconData: Icons.login_rounded,
                              onPressed: _onSubmit,
                              lable: 'next'.tr,
                            );
                          }),

                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // PHONE LOGIN
  Widget _buildPhoneLogin(bool isArabic) {
    final phoneField = Expanded(
      child: Padding(
        padding: EdgeInsetsGeometry.only(top: 5),
        child: MyInputTextFeild(
          focus: true,
          textDirection: TextDirection.ltr,
          controller: SignUpController.instance.phoneNo,
          validator: MyValidator.phoneValidator,
          labelText: 'phone_no'.tr,
          prefixIcon: const Icon(Icons.phone_android),
          keyboardType: TextInputType.number,
        ),
      ),
    );

    final picker = InkWell(
      onTap: () {
        openFilteredCupertinoCountryPicker(
          context,
          initialCountry: _selectedCountry,
          onValuePicked: (Country c) => setState(() => _selectedCountry = c),
        );
      },
      child: _buildCountryChip(_selectedCountry),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: isArabic
          ? [phoneField, const SizedBox(width: 6), picker]
          : [picker, const SizedBox(width: 6), phoneField],
    );
  }

  // COUNTRY CHIP
  Widget _buildCountryChip(Country c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CountryPickerUtils.getDefaultFlagImage(c),
          const SizedBox(width: 8),
          Text(
            '+${c.phoneCode}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 18),
        ],
      ),
    );
  }

  Future<void> _onSubmit() async {
    if (UserController.instance.isLoading ||
        AuthenController.instance.isRequestingCode.value) {
      return;
    }
    final valid = _phoneKey.currentState?.validate() ?? false;

    if (!valid) {
      HapticFeedback.heavyImpact();
      return;
    }

    final phoneNumber =
        '+${_selectedCountry.phoneCode}${SignUpController.instance.phoneNo.text.trim()}';
    final q = phoneNumber;

    final status = await UserController.instance.checkUser(q: q);
    if (status == null) return;
    if (status == 'NOT_FOUND') {
      buildSnackError(desc: 'number_is_not_registered'.tr);
      return;
    }
    if (status == 'LOGIN_PERIOD_NOT_ACTIVE') {
      buildSnackError(desc: 'login_period_not_active'.tr);
      return;
    }
    if (status == 'LOGIN_PERIOD_ENDED') {
      buildSnackError(desc: 'LOGIN_PERIOD_ENDED'.tr);
      return;
    }
    if (status != 'Ok') {
      buildSnackError(desc: 'unknown_error_occurred'.tr);
      return;
    }
    if (phoneNumber.length > 5) {
      final sent = await SignUpController.instance.phoneAuthentication(
        phoneNumber,
      );
      if (!mounted || !sent) return;
      OTPController.instance.otpEditingController.clear();
      OTPController.instance.messageOtpCode.value = '';
      if (AuthenController.instance.isLoggedIn) {
        Get.offAll(() => const RootScreen());
      } else {
        Get.to(() => const OtpScreen());
      }
      return;
    }
  }
}
