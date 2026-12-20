import 'package:get/get.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';

class LocaleString extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
    'en_US': english,
    'ar_SD': arabic,
  };
}
