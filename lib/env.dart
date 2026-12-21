import 'package:flutter/foundation.dart';

class Env {
  Env._();
  static String get baseUrl => resolveBaseUrl(
    const String.fromEnvironment('BASE_URL'),
    production: isProduction,
    android: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );

  static bool get isProduction =>
      kReleaseMode ||
      const bool.fromEnvironment('PRODUCTION', defaultValue: false);

  static String resolveBaseUrl(
    String configured, {
    required bool production,
    bool android = false,
  }) {
    final value = "https://intikhab.app";
    // TODOO: Uncomment this when we have a production URL
    // final value = configured.trim().isEmpty
    //     ? (production
    //           ? 'https://intikhab.app'
    //           : android
    //           ? 'http://10.0.2.2:3000'
    //           : 'http://localhost:3000')
    //     : configured.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        (production && uri.scheme != 'https')) {
      throw StateError(
        'BASE_URL must be an HTTP(S) origin; production requires HTTPS',
      );
    }
    return uri.replace(path: '').toString();
  }

  static String get appToken => const String.fromEnvironment(
    'APP_TOKEN',
    defaultValue:
        '1ef0ab2e905ad2c0e9586bfc90e36bf752df197881846500d68d07ffbc484487',
  ).trim();
}
