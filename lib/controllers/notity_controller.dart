import 'package:election/api.dart';
import 'package:election/models/notification.dart';
import 'package:get/get.dart';

class NotificationController extends GetxController {
  static NotificationController get instance => Get.find();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final Rx<NotificationResponse?> _notifications = Rx<NotificationResponse?>(
    null,
  );
  NotificationResponse? get notifications => _notifications.value;

  final errorKey = RxnString();
  int _generation = 0;
  void resetSession() {
    _generation++;
    _notifications.value = null;
    _isLoading.value = false;
    errorKey.value = null;
  }

  Future<bool> getNotifications({Map<String, dynamic>? query}) async {
    final epoch = SessionEpoch.value;
    final generation = ++_generation;
    errorKey.value = null;
    try {
      _isLoading.value = true;
      var res = await Api.getList(path: Paths.notifications, query: query);
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is List) {
        _notifications.value = NotificationResponse.fromJson(
          res.data as Map<String, dynamic>,
        );
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        _notifications.value = null;
        errorKey.value = Api.toApiException(e).message;
        Api.showApiError(e);
      }
      return false;
    } finally {
      if (epoch == SessionEpoch.value && generation == _generation) {
        _isLoading.value = false;
      }
    }
  }
}
