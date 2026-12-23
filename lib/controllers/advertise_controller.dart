import 'package:election/state/snapshot_refresh.dart';
// ignore_for_file: avoid_print

import 'package:election/api.dart';
import 'package:election/models/advertise.dart';
import 'package:get/get.dart';

class AdvertiseController extends GetxController {
  static AdvertiseController get instance => Get.find();

  final Rx<List<AdvertiseModel>> _advertises = Rx<List<AdvertiseModel>>([]);
  List<AdvertiseModel> get advertises => _advertises.value;

  final fetchState = SnapshotRefresh();
  final _reads = ReadRequests();
  RxBool get _isLoading => fetchState.loading;
  bool get isLoading => _isLoading.value;

  void resetSession() {
    fetchState.reset();
    _reads.reset();
    _generation++;
    _advertises.value = [];
    _isLoading.value = false;
  }

  int _generation = 0;
  Future<bool> getAdvertise({bool fresh = false}) =>
      _reads.run('${SessionEpoch.value}', _load, fresh: fresh);

  Future<bool> _load() async {
    final generation = ++_generation;
    final epoch = SessionEpoch.value;
    try {
      fetchState.begin();
      final res = await Api.getList(
        path: Paths.advertises,
        query: {'limit': 100},
      );
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is List) {
        AdvertiseResponse resdata = AdvertiseResponse.fromJson(res.data);
        _advertises.value = resdata.data;
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
      fetchState.succeed();
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        final ex = Api.toApiException(e);
        if (!fetchState.fail(ex)) {
          _advertises.value = [];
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
