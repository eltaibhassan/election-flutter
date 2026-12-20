import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:election/utils/constants/color.dart';

class OutLineButtonTheme {
  OutLineButtonTheme._();

  static final lightOutLineButtonTheme = OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      foregroundColor: myPrimary,
      side: const BorderSide(color: myPrimary),
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
      textStyle: GoogleFonts.cairo(fontSize: 16),
    ),
  );

  static final darkOutLineButtonTheme = OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      foregroundColor: whiteColor,
      side: const BorderSide(color: whiteColor),
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 5),
      textStyle: GoogleFonts.cairo(fontSize: 16),
    ),
  );
}
