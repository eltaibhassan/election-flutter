import 'package:election/state/snapshot_refresh.dart';
import 'package:election/api.dart';
import 'package:election/models/notification.dart';
import 'package:get/get.dart';

class NotificationController extends GetxController {
  static NotificationController get instance => Get.find();

  final fetchState = SnapshotRefresh();
  final _reads = ReadRequests();
  Map<String, dynamic>? _query;
  RxBool get _isLoading => fetchState.loading;
  bool get isRefreshing => fetchState.refreshing.value;
  bool get isLoading => _isLoading.value;

  final Rx<NotificationResponse?> _notifications = Rx<NotificationResponse?>(
    null,
  );
  NotificationResponse? get notifications => _notifications.value;

  RxnString get errorKey => fetchState.error;
  int _generation = 0;
  void resetSession() {
    fetchState.reset();
    _reads.reset();
    _query = null;
    _generation++;
    _notifications.value = null;
    _isLoading.value = false;
    errorKey.value = null;
  }

  Future<bool> getNotifications({
    Map<String, dynamic>? query,
    bool fresh = false,
  }) {
    final parameters = Map<String, dynamic>.from(query ?? _query ?? const {});
    final key = '${SessionEpoch.value}:${readQueryKey(parameters)}';
    if (fetchState.selectContext(key)) {
      _notifications.value = null;
      _generation++;
      _reads.reset();
    }
    _query = parameters;
    return _reads.run(key, () => _load(query: parameters), fresh: fresh);
  }

  Future<bool> _load({Map<String, dynamic>? query}) async {
    final epoch = SessionEpoch.value;
    final generation = ++_generation;
    errorKey.value = null;
    try {
      fetchState.begin(hasData: _notifications.value != null);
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
      fetchState.succeed();
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        final ex = Api.toApiException(e);
        if (!fetchState.fail(ex, hasData: _notifications.value != null)) {
          _notifications.value = null;
          Api.showApiError(ex);
        }
      }
      return false;
    } finally {
      if (epoch == SessionEpoch.value && generation == _generation) {
        fetchState.finish();
      }
    }
  }

  @override
  void onClose() {
    resetSession();
    super.onClose();
  }
}
