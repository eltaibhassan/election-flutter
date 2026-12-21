import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:election/utils/constants/text_strings.dart';
import 'package:election/utils/style/locale.dart';
import 'package:election/utils/style/theme.dart';

class ThemeSettingController extends GetxController {
  static ThemeSettingController get instance => Get.find();

  Rx<Locale> locale = AppLocale.arabicLocale.obs;
  bool isArabic = true;

  TextDirection get textDirection => AppLocale.textDirectionOf(locale.value);

  Rx<ThemeData> theme = AppTheme.lightTheme.obs;
  bool isLightTheme = true;

  @override
  void onInit() async {
    await initSetting();
    super.onInit();
  }

  Future<void> initSetting() async {
    String lang = GetStorage().read(appLang) ?? "ar";
    String mode = GetStorage().read(appMode) ?? "light";

    if (lang == "ar") {
      locale.value = AppLocale.arabicLocale;
      isArabic = true;
    } else {
      locale.value = AppLocale.englishLocale;
      isArabic = false;
    }
    if (mode == "light") {
      theme.value = AppTheme.lightTheme;
      isLightTheme = true;
    } else {
      theme.value = AppTheme.darkTheme;
      isLightTheme = false;
    }
  }

  void changeLocale() async {
    if (locale.value == AppLocale.arabicLocale) {
      locale.value = AppLocale.englishLocale;
      isArabic = false;
      await GetStorage().write(appLang, "en");
      Get.updateLocale(AppLocale.englishLocale);
    } else {
      await GetStorage().write(appLang, "ar");
      locale.value = AppLocale.arabicLocale;
      isArabic = true;
      Get.updateLocale(AppLocale.arabicLocale);
    }
  }

  void changeTheme() async {
    if (theme.value == AppTheme.darkTheme) {
      await GetStorage().write(appMode, "light");
      theme.value = AppTheme.lightTheme;
      isLightTheme = true;
    } else {
      await GetStorage().write(appMode, "dark");
      theme.value = AppTheme.darkTheme;
      isLightTheme = false;
    }
  }
}
