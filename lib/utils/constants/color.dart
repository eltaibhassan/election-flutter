import 'package:material_ui/material_ui.dart';
import 'package:election/controllers/theme_setting_controller.dart';

class LightThemeColor {
  LightThemeColor._();
  static const primaryDark = Color(0xFFFFFFFF);
  static const primaryLight = Color(0xFFf3f6fa);
}

class DarkThemeColor {
  const DarkThemeColor._();
  static const primaryDark = Color(0xFF18172B);
  static const primaryLight = Color(0xFF1F1F30);
}

const whiteColor = Color(0xffffffff);
const myPrimary = Color(0xff478cb5);
const mySecoundry = Color(0xffd5b46e);

Color getColor(Set<WidgetState> states) {
  const Set<WidgetState> interactiveStates = <WidgetState>{
    WidgetState.pressed,
    WidgetState.hovered,
    WidgetState.focused,
  };
  if (states.any(interactiveStates.contains)) {
    return Colors.blue;
  }

  return whiteColor;
}

Color getmyColor() {
  return ThemeSettingController.instance.isLightTheme
      ? DarkThemeColor.primaryLight
      : Colors.white;
}
