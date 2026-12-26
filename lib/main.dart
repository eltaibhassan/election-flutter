import 'dart:async';

import 'package:election/app_check.dart';
import 'package:election/controllers/notification.dart';
import 'package:election/push_notifications.dart';
import 'package:election/push_environment.dart';
import 'package:election/push_registration.dart';
import 'package:election/push_topic.dart';
import 'package:election/enjection.dart';
import 'package:election/firebase_options.dart';
import 'package:election/screens/landing/splash_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:get/get.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/localization/translate.dart';
import 'package:election/utils/style/locale.dart';
import 'package:get_storage/get_storage.dart';

@pragma('vm:entry-point')
Future<void> backgroundHandler(RemoteMessage message) async {
  // FCM displays notification payloads itself in the background.
  if (message.notification != null) return;
  try {
    WidgetsFlutterBinding.ensureInitialized();
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await GetStorage.init();
    await PushNotifications.initializeReceipts();
    await PubController.initializeLocalNotifications().timeout(
      const Duration(seconds: 5),
    );
    await PushNotifications.displayPolicy().receive(message.data);
  } catch (_) {
    debugPrint('Background push unavailable');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await PubController.initializeLocalNotifications().timeout(
      const Duration(seconds: 5),
    );
  } catch (_) {
    debugPrint('Local notifications unavailable');
  }
  FirebaseMessaging.onBackgroundMessage(backgroundHandler);
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Attests API requests (X-Firebase-AppCheck). Never blocks start-up.
  await AppCheckTokens.instance.activate();

  await GetStorage.init();

  DependencyInjection.init();
  // Streams are process-wide and active before any election screen is built.
  // A plugin failure must never prevent startup or access to the profile.
  try {
    await PushNotifications.instance.initialize().timeout(
      const Duration(seconds: 5),
    );
  } catch (_) {
    debugPrint('Push setup unavailable');
  }
  runApp(const MyApp());
  // General notifications reach every installation, signed in or not.
  if (!kIsWeb && PushEnvironment.enabled) {
    unawaited(BroadcastSubscription.instance.start());
    unawaited(
      PushRegistration.requestPermission().catchError((Object _) => false),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final locale = ThemeSettingController.instance.locale.value;
      return GetMaterialApp(
        translations: LocaleString(),
        locale: locale,
        // English is incomplete; fall back to Arabic instead of raw keys.
        fallbackLocale: AppLocale.arabicLocale,
        supportedLocales: AppLocale.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          flutter_l10n.GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          // GetMaterialApp still resolves Flutter Material localizations.
          // ignore: deprecated_member_use
          flutter_l10n.GlobalMaterialLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalCupertinoLocalizations.delegate,
        ],
        title: 'app_name'.tr,
        // GetMaterialApp is built on package:flutter/material.dart, whose
        // ThemeData, MaterialLocalizations and ScaffoldMessenger differ from
        // package:material_ui's. Provide the material_ui ones to the app here.
        builder: (context, child) => Theme(
          data: ThemeSettingController.instance.theme.value,
          child: Localizations.override(
            context: context,
            delegates: const [GlobalMaterialLocalizations.delegate],
            child: Directionality(
              textDirection: AppLocale.textDirectionOf(locale),
              child: ScaffoldMessenger(child: child!),
            ),
          ),
        ),
        debugShowCheckedModeBanner: false,
        defaultTransition: Transition.leftToRightWithFade,
        transitionDuration: const Duration(milliseconds: 500),
        home: const SplashScreen(),
      );
    });
  }
}
