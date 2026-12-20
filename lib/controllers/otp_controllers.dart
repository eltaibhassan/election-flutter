import 'package:election/controllers/auth_rep.dart';
import 'package:election/screens/home/root_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:sms_autofill/sms_autofill.dart';

class OTPController extends GetxController {
  static OTPController get instance => Get.find();
  TextEditingController otpEditingController = TextEditingController();
  var isVerifying = false.obs;
  var messageOtpCode = ''.obs;

  @override
  void onInit() async {
    super.onInit();
    SmsAutoFill().getAppSignature;
  }

  @override
  void onClose() async {
    super.onClose();
    otpEditingController.dispose();
    SmsAutoFill().unregisterListener();
  }

  Future<void> verifyOTP(String otp) async {
    if (isVerifying.value) return;
    isVerifying.value = true;
    try {
      final verified = await AuthenController.instance.verifyOTP(otp);
      if (verified) Get.offAll(() => const RootScreen());
    } finally {
      isVerifying.value = false;
    }
  }
}
