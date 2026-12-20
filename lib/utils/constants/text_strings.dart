import 'package:election/env.dart';

// class UsersRole {
//   static const String perent = "Parent";
//   static const String screen = "Screen";
// }

// import 'package:get/get.dart';

class BaseUrl {
  static String get url => Env.baseUrl;
  // static const String url = "http://192.168.100.3:80";
  // static const String url = "http://172.21.185.45:80";
  // static const String url = "election-app-rosy.vercel.app",
  static String get appToken => Env.appToken;
}

// const String behalf = "behalf";
// const String pendingString = "Pending";
// const String activeString = "Active";

const String appMode = "app_mode";
const String appLang = "app_lang";

// const String playStoreUrl = 'https://shorturl.at/pVX25';
// const String iosStoreUrl = "https://shorturl.at/gnyJM";

// String messageFrom = "رسالة من تطبيق ${"app_name".tr} بخصوص:";
// const String installAppFrom =
//     "\n يمكن تحميل التطبيق من \nGoogle Paly:  $playStoreUrl \nApple Store:  $iosStoreUrl";

class AppealType {
  static const String candidate = 'Candidate';
  static const String result = 'Result';
  static const String member = 'Member';
}
