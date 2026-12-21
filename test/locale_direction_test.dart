import 'package:election/utils/style/locale.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  test('Arabic is RTL and English is LTR', () {
    expect(AppLocale.textDirectionOf(AppLocale.arabicLocale).name, 'rtl');
    expect(AppLocale.textDirectionOf(AppLocale.englishLocale).name, 'ltr');
  });

  testWidgets('Arabic locale lays the app out from right to left', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: AppLocale.arabicLocale,
        supportedLocales: AppLocale.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          flutter_l10n.GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalMaterialLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) {
            return Text(Directionality.of(context).name);
          },
        ),
      ),
    );
    expect(find.text('rtl'), findsOneWidget);
  });

  testWidgets('English locale lays the app out from left to right', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: AppLocale.englishLocale,
        supportedLocales: AppLocale.supportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          flutter_l10n.GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalMaterialLocalizations.delegate,
          // ignore: deprecated_member_use
          flutter_l10n.GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) {
            return Text(Directionality.of(context).name);
          },
        ),
      ),
    );
    expect(find.text('ltr'), findsOneWidget);
  });
}
