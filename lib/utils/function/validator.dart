import 'package:form_validator/form_validator.dart';
import 'package:get/get.dart';

class MyValidator {
  static final RegExp validText = RegExp(
    r"^[\s+|\u0600-\u065F\u066A-\u06EF\u06FA-\u06FFa-zA-Z]+[\u0600-\u065F\u066A-\u06EF\u06FA-\u06FFa-zA-Z-_]*$",
  );

  static final RegExp validNumber = RegExp(r'^[0-9]+$');

  static final RegExp oneNameExp = RegExp(r"^[a-zA-Z\u0600-\u06FF]*$");

  // final validNumber = RegExp();
  //912264167

  static final local = Get.locale;

  static final phoneValidator = ValidationBuilder(
    localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
  ).phone().minLength(8).maxLength(12).build();

  static final noShort =
      ValidationBuilder(
            localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
          )
          .regExp(validNumber, "enter_valid_number".tr)
          .minLength(1)
          .maxLength(10)
          .build();

  static final noLong =
      ValidationBuilder(
            localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
          )
          .regExp(validNumber, "enter_valid_number".tr)
          .minLength(3)
          .maxLength(30)
          .build();

  static final textOnly =
      ValidationBuilder(
            localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
          )
          .regExp(validText, "enter_valid_letter".tr)
          .minLength(3)
          .maxLength(30)
          .build();

  static final mixShort = ValidationBuilder(
    localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
  ).minLength(3).maxLength(30).build();

  static final mixLong = ValidationBuilder(
    localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
  ).minLength(10).maxLength(140).build();

  static final email = ValidationBuilder(
    localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
  ).email().build();

  static final oneName =
      ValidationBuilder(
            localeName: Get.locale.toString() == "ar_SD" ? "ar" : "en",
          )
          .regExp(oneNameExp, "enter_first_name_only".tr)
          .minLength(2)
          .maxLength(12)
          .build();
}
