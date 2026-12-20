import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

class TTextTheme {
  static TextTheme lightTextTheme = TextTheme(
    headlineLarge: GoogleFonts.cairo(color: Colors.black87, fontSize: 24),
    headlineMedium: GoogleFonts.cairo(color: Colors.black87, fontSize: 18),
    headlineSmall: GoogleFonts.cairo(color: Colors.black87, fontSize: 14),
    bodyLarge: GoogleFonts.amiri(color: Colors.black87, fontSize: 18),
    bodyMedium: GoogleFonts.amiri(color: Colors.black87, fontSize: 16),
    bodySmall: GoogleFonts.amiri(color: Colors.black87, fontSize: 14),
  );
  static TextTheme darkTextTheme = TextTheme(
    headlineLarge: GoogleFonts.cairo(color: Colors.white, fontSize: 24),
    headlineMedium: GoogleFonts.cairo(color: Colors.white, fontSize: 18),
    headlineSmall: GoogleFonts.cairo(color: Colors.white, fontSize: 14),
    bodyLarge: GoogleFonts.amiri(color: Colors.white, fontSize: 18),
    bodyMedium: GoogleFonts.amiri(color: Colors.white, fontSize: 16),
    bodySmall: GoogleFonts.amiri(color: Colors.white, fontSize: 14),
  );
}
