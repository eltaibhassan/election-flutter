import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:election/utils/constants/color.dart';

class ElevateButtonTheme {
  ElevateButtonTheme._();

  static ElevatedButtonThemeData _buildTheme(Color backgroundColor) {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        // minimumSize: const Size(120, 40),
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 3),
        textStyle: GoogleFonts.cairo(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }

  static final lightElevatedButtonTheme = _buildTheme(myPrimary);

  static final darkElevatedButtonTheme = _buildTheme(
    DarkThemeColor.primaryDark,
  );
}
