import 'package:upgrader/upgrader.dart';

class MySpanishMessages extends UpgraderMessages {
  /// Override the message function to provide custom language localization.
  @override
  String? message(UpgraderMessage messageKey) {
    if (languageCode == 'ar') {
      switch (messageKey) {
        case UpgraderMessage.body:
          return 'يوجد إصدار جديد من التطبيق.';
        case UpgraderMessage.buttonTitleIgnore:
          return 'تجاهل';
        case UpgraderMessage.buttonTitleLater:
          return 'لاحقًا';
        case UpgraderMessage.buttonTitleUpdate:
          return 'ترقية';
        case UpgraderMessage.prompt:
          return 'هل تود التحديث';
        case UpgraderMessage.releaseNotes:
          return 'ملاحظات الإصدار';
        case UpgraderMessage.title:
          return 'ترقية متاحة';
      }
    }
    // Messages that are not provided above can still use the default values.
    return super.message(messageKey);
  }
}
