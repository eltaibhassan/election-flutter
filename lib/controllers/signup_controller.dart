import 'package:election/controllers/auth_rep.dart';
import 'package:country_pickers/country.dart';
import 'package:country_pickers/country_pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class SignUpController extends GetxController {
  static SignUpController get instance => Get.find();

  Rx<Country?> selectedCountry = CountryPickerUtils.getCountryByIsoCode('SD')
      .obs;

  final phoneNo = TextEditingController();

  Future<bool> phoneAuthentication(String phoneNo) =>
      AuthenController.instance.phoneAuthentication(phoneNo);

  @override
  void onClose() {
    phoneNo.dispose();
    super.onClose();
  }
}
