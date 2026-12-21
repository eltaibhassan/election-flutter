import 'package:material_ui/material_ui.dart';

class AppLocale {
  AppLocale._();

  static const Locale arabicLocale = Locale("ar", "SD");

  static const Locale englishLocale = Locale("en", "US");

  static const List<Locale> supportedLocales = [arabicLocale, englishLocale];

  static bool isArabic(Locale locale) => locale.languageCode == 'ar';

  static TextDirection textDirectionOf(Locale locale) =>
      isArabic(locale) ? TextDirection.rtl : TextDirection.ltr;
}
