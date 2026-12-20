// ignore_for_file: avoid_print

import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/utils/constants/color.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:country_pickers/country.dart';
import 'package:country_pickers/country_pickers.dart';

class PubFuntion {
  static int minutesSinceMidnight([DateTime? dt]) {
    final d = dt ?? DateTime.now();
    return d.hour * 60 + d.minute;
  }

  static int miliTominutesSinceMidnightQatar(int ms) {
    final qatar = DateTime.fromMillisecondsSinceEpoch(
      ms,
      isUtc: true,
    ).add(const Duration(hours: 3)); // UTC+03:00
    return qatar.hour * 60 + qatar.minute;
  }

  static String toHhmm12(int mins) {
    final total = ((mins % 1440) + 1440) % 1440;
    final h24 = total ~/ 60;
    final m = total % 60;
    final isPM = h24 >= 12;
    final h12 = (h24 % 12 == 0) ? 12 : (h24 % 12);
    final suffix = isPM ? 'م' : 'ص';
    return '$h12:${m.toString().padLeft(2, '0')} $suffix';
  }

  // static String toHHmm(int mins) =>
  //     '${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';

  static int addMinutesWrap(int mins, int delta) =>
      ((mins + delta) % 1440 + 1440) % 1440;

  static bool minuteInRange(int nowMin, int startMin, int endMin) {
    if (startMin == endMin) return false; // مدى فارغ
    if (startMin < endMin) {
      return nowMin >= startMin && nowMin < endMin;
    } else {
      return nowMin >= startMin || nowMin < endMin;
    }
  }

  static String _lastFcmToken = '';
  static void clearDeviceToken() => _lastFcmToken = '';

  /// FCM registration token, or the last known one. On iOS `getToken()`
  /// throws when no APNs token is available (simulator, push disabled), which
  /// previously aborted the whole profile load.
  static Future<String> getToken() async {
    try {
      // Backend direct-send still requires FCM tokens; FID migration is separate.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 8),
      );
      if (token != null && token.isNotEmpty) _lastFcmToken = token;
    } catch (e) {
      debugPrint('FCM getToken unavailable: ${e.runtimeType}');
    }
    return _lastFcmToken;
  }
}

Future<void> appLaunchUrl({required String link}) async {
  try {
    final Uri url = Uri.parse(link.contains("https") ? link : "https://$link");
    await launchUrl(url);
  } catch (e) {
    buildSnackError(desc: "no_data_available".tr);
  }
}

Future<void> appLaunchPhone({required String phone}) async {
  try {
    final Uri launchUri = Uri(scheme: 'tel', path: phone);
    await launchUrl(launchUri);
  } catch (e) {
    buildSnackError(desc: "no_data_available".tr);
  }
}

Future<void> onShare(BuildContext context, subject) async {
  try {
    SharePlus.instance.share(ShareParams(text: subject));
  } on Exception {
    buildSnackError(desc: "no_data_available".tr);
  }
}

/// Test seam: when set, snack helpers report here instead of rendering
/// (rendering needs an overlay and network fonts, unavailable in unit tests).
@visibleForTesting
void Function(String desc, {required bool success})? debugSnackOverride;

void buildSnackSuccess({required String desc, int? duration}) {
  if (debugSnackOverride != null) {
    return debugSnackOverride!(desc, success: true);
  }
  Get.showSnackbar(
    GetSnackBar(
      titleText: Text(
        "success".tr,
        style: GoogleFonts.amiri(color: Colors.white, fontSize: 20),
      ),
      messageText: Text(
        desc.tr,
        style: GoogleFonts.amiri(color: Colors.white, fontSize: 20),
      ),
      icon: const Icon(Icons.check, color: Colors.white),
      borderRadius: 30,
      margin: const EdgeInsets.all(20),
      duration: Duration(seconds: duration ?? 3),
      backgroundColor: Colors.green,
    ),
  );
}

void buildSnackError({required String desc}) {
  if (debugSnackOverride != null) {
    return debugSnackOverride!(desc, success: false);
  }
  Get.showSnackbar(
    GetSnackBar(
      titleText: Text(
        "error".tr,
        style: GoogleFonts.amiri(color: Colors.white, fontSize: 20),
      ),
      messageText: Text(
        desc.tr,
        style: GoogleFonts.amiri(color: Colors.white, fontSize: 20),
      ),
      icon: const Icon(Icons.check, color: Colors.white),
      borderRadius: 30,
      margin: const EdgeInsets.all(20),
      duration: const Duration(seconds: 3),
      backgroundColor: Colors.red,
    ),
  );
}

void openFilteredCupertinoCountryPicker(
  BuildContext parentContext, {
  required Country initialCountry,
  required onValuePicked,
}) => showCupertinoModalPopup<void>(
  context: parentContext,
  builder: (BuildContext context) {
    return CountryPickerCupertino(
      backgroundColor: Colors.white,
      pickerSheetHeight: 200.0,
      initialCountry: initialCountry,
      onValuePicked: onValuePicked,
      itemFilter: (c) => ['QA'].contains(c.isoCode),
    );
  },
);

Widget buildCupertinoSelectedItem(
  BuildContext context,
  Country? country, {
  double margin = 0,
}) {
  return Container(
    height: 45,
    alignment: Alignment.center,
    // margin: EdgeInsets.only(top: margin),
    decoration: BoxDecoration(
      border: Border.all(
        width: 1,
        color: ThemeSettingController.instance.isLightTheme
            ? DarkThemeColor.primaryDark
            : Colors.white,
      ),
      borderRadius: BorderRadius.circular(10),
      color: ThemeSettingController.instance.isLightTheme
          ? Colors.white
          : DarkThemeColor.primaryDark,
    ),
    child: Row(
      children: <Widget>[
        const SizedBox(width: 3.0),
        Text(
          "${country!.phoneCode}+",
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(width: 2.0),
        CountryPickerUtils.getDefaultFlagImage(country),
      ],
    ),
  );
}
