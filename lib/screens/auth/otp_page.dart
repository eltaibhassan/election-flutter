import 'dart:async';

import 'package:election/controllers/otp_controllers.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/utils/constants/image_string.dart';
import 'package:election/utils/constants/sizes.dart';
import 'package:election/utils/widget/form_header.dart';
import 'package:election/utils/widget/icon_button_save.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:modal_progress_hud_nsn/modal_progress_hud_nsn.dart';
import 'package:sms_autofill/sms_autofill.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  Timer? _timer;
  int _seconds = 60;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _seconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds--);
      }
    });
  }

  Future<void> _verifyNow() async {
    final code = OTPController.instance.messageOtpCode.value;
    if (code.length != 6) {
      HapticFeedback.heavyImpact();
      Get.snackbar('', '${'please_enter_the_verification_code'.tr} (6)');
      return;
    }
    HapticFeedback.selectionClick();
    OTPController.instance.verifyOTP(code);
  }

  Future<void> _resend() async {
    if (_seconds > 0) return;
    if (AuthenController.instance.isRequestingCode.value) return;
    final sent = await AuthenController.instance.resendOTP();
    if (!mounted || !sent) return;
    OTPController.instance.otpEditingController.clear();
    OTPController.instance.messageOtpCode.value = '';
    _startCountdown();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: Obx(
        () => ModalProgressHUD(
          inAsyncCall: OTPController.instance.isVerifying.value,
          child: SafeArea(
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  // AppBar خفيف
                  // Padding(
                  //   padding: const EdgeInsets.symmetric(
                  //     horizontal: 12,
                  //     vertical: 8,
                  //   ),
                  //   child: Row(
                  //     children: [
                  //       IconButton(
                  //         onPressed: () => Get.back(),
                  //         icon: const Icon(
                  //           Icons.arrow_back,
                  //           color: Colors.white,
                  //         ),
                  //       ),
                  //       const Spacer(),
                  //     ],
                  //   ),
                  // ),

                  // بطاقة بيضاء للمحتوى
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: hPadding,
                          vertical: 28,
                        ),
                        child: Column(
                          children: [
                            FormHeader(
                              image: otpAssImage,
                              title: 'phone_auth'.tr,
                              subTitle: 'please_enter_the_verification_code'.tr,
                              imageHeigh: .28,
                            ),
                            const SizedBox(height: 24),

                            // حقول OTP
                            PinFieldAutoFill(
                              codeLength: 6,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              controller:
                                  OTPController.instance.otpEditingController,
                              currentCode:
                                  OTPController.instance.messageOtpCode.value,
                              onCodeChanged: (code) {
                                OTPController.instance.messageOtpCode.value =
                                    code ?? '';
                                if ((code ?? '').length == 6) _verifyNow();
                              },
                              onCodeSubmitted: (_) => _verifyNow(),
                              decoration: BoxLooseDecoration(
                                gapSpace: 12,
                                strokeWidth: 1.5,
                                radius: const Radius.circular(12),
                                bgColorBuilder: FixedColorBuilder(
                                  const Color(0xFFF3F4F6),
                                ),
                                strokeColorBuilder: FixedColorBuilder(
                                  const Color(0xFFE5E7EB),
                                ),
                                textStyle: theme.textTheme.headlineMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: size.width * .07,
                                    ),
                              ),
                            ),

                            const SizedBox(height: 20),

                            // عدّاد إعادة الإرسال
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _seconds > 0
                                      ? '${'resend_code_in'.tr} 00:${_seconds.toString().padLeft(2, '0')}'
                                      : 'didnt_receive_code'.tr,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: const Color(0xFF6B7280),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: _seconds == 0 ? _resend : null,
                                  child: Text('resend'.tr),
                                ),
                              ],
                            ),

                            const SizedBox(height: 24),

                            // زر التحقق
                            SizedBox(
                              width: double.infinity,
                              child: MyElevatedButton(
                                vpadding: 4,
                                iconData: Icons.verified_rounded,
                                onPressed: _verifyNow,
                                lable: 'verify'.tr,
                              ),
                            ),

                            const SizedBox(height: 12),

                            // ملاحظة لصق الكود
                            Opacity(
                              opacity: .7,
                              child: Text(
                                'you_can_paste_the_SMS_code_if_detected_automatically'
                                    .tr,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
