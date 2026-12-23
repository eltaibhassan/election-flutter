import 'package:election/state/snapshot_refresh.dart';
// ignore_for_file: avoid_print
import 'package:election/api.dart';
import 'package:election/models/app_setting.dart';
import 'package:get/get.dart';

class AppSettingController extends GetxController {
  static AppSettingController get instance => Get.find();

  final fetchState = SnapshotRefresh();
  RxBool get _isLoading => fetchState.loading;
  bool get isLoading => _isLoading.value;

  final Rxn<AppSettingModel> _appSetting = Rxn<AppSettingModel>();
  AppSettingModel? get appSetting => _appSetting.value;

  @override
  void onInit() {
    getAppSettings();
    super.onInit();
  }

  RxnString get errorKey => fetchState.error;
  Future<bool>? _pending;

  Future<bool> getAppSettings() =>
      _pending ??= _load().whenComplete(() => _pending = null);

  Future<bool> _load({bool retryCancelled = true}) async {
    fetchState.begin(hasData: _appSetting.value != null);
    errorKey.value = null;
    try {
      final res = await Api.getApi(path: Paths.appsetting);
      final data = res.data['data'];
      if (data is! Map) throw ApiException('INVALID_RESPONSE');
      _appSetting.value = AppSettingModel.fromJson(
        Map<String, dynamic>.from(data),
      );
      fetchState.succeed();
      return true;
    } catch (e) {
      final key = Api.toApiException(e).message;
      if (key == 'REQUEST_CANCELLED' && retryCancelled) {
        return await _load(retryCancelled: false);
      }
      if (!fetchState.fail(
        Api.toApiException(e),
        hasData: _appSetting.value != null,
      )) {
        _appSetting.value = null;
      }
      return false;
    } finally {
      fetchState.finish();
    }
  }
}
