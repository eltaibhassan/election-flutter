import 'package:material_ui/material_ui.dart';
// import 'package:google_fonts/google_fonts.dart';
import 'package:election/utils/constants/color.dart';

class TextFormFieldTheme {
  TextFormFieldTheme._();

  static InputDecorationTheme lightInputDecorationTheme = InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    prefixIconColor: myPrimary,
    floatingLabelStyle: const TextStyle(color: myPrimary),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(width: 2, color: myPrimary),
    ),
    suffixIconColor: Colors.black45,
  );

  static InputDecorationTheme darkInputDecorationTheme = InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    prefixIconColor: Colors.white,
    floatingLabelStyle: const TextStyle(color: Colors.white),
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(width: 2, color: Colors.white),
    ),
    suffixIconColor: Colors.white,
  );
}
