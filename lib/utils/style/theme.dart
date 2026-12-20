import 'package:material_ui/material_ui.dart';
import 'package:election/utils/constants/color.dart';
import 'package:election/utils/style/elevated_button.dart';
import 'package:election/utils/style/icon_theme.dart';
import 'package:election/utils/style/input_field_theme.dart';
import 'package:election/utils/style/outline_button.dart';
import 'package:election/utils/style/text_theme.dart';

class AppTheme {
  AppTheme._();

  static ThemeData lightTheme = ThemeData(
    primaryColor: const Color(0xff454548),
    // brightness: Brightness.light,
    scaffoldBackgroundColor: LightThemeColor.primaryLight,
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: myPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      iconTheme: IconThemeData(color: Colors.black45),
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: Colors.black,
      ),
    ),
    elevatedButtonTheme: ElevateButtonTheme.lightElevatedButtonTheme,
    hintColor: Colors.black45,
    inputDecorationTheme: TextFormFieldTheme.lightInputDecorationTheme,
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: myPrimary,
    ),
    textTheme: TTextTheme.lightTextTheme,
    iconTheme: MyIconTheme.lightIconTheme,
    outlinedButtonTheme: OutLineButtonTheme.lightOutLineButtonTheme,
    // bottomAppBarTheme: const BottomAppBarTheme(color: Colors.white),
  );

  static ThemeData darkTheme = ThemeData(
    canvasColor: DarkThemeColor.primaryDark,
    scaffoldBackgroundColor: DarkThemeColor.primaryLight,
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: myPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      toolbarTextStyle: TextStyle(color: Colors.white),
      centerTitle: true,
      iconTheme: IconThemeData(color: Colors.white),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: Colors.black,
      ),
    ),
    elevatedButtonTheme: ElevateButtonTheme.darkElevatedButtonTheme,
    hintColor: Colors.white60,
    inputDecorationTheme: TextFormFieldTheme.darkInputDecorationTheme,
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      type: BottomNavigationBarType.fixed,
      backgroundColor: DarkThemeColor.primaryLight,
      selectedItemColor: myPrimary,
      unselectedItemColor: Colors.white70,
    ),
    textTheme: TTextTheme.darkTextTheme,
    iconTheme: MyIconTheme.darkIconTheme,
    primaryColor: const Color(0xff000000),
    brightness: Brightness.dark,
    outlinedButtonTheme: OutLineButtonTheme.darkOutLineButtonTheme,
    // bottomAppBarTheme:
    //     const BottomAppBarTheme(color: DarkThemeColor.primaryLight),
  );
}
