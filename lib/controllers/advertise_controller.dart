// ignore_for_file: avoid_print

import 'package:election/api.dart';
import 'package:election/models/advertise.dart';
import 'package:get/get.dart';

class AdvertiseController extends GetxController {
  static AdvertiseController get instance => Get.find();

  final Rx<List<AdvertiseModel>> _advertises = Rx<List<AdvertiseModel>>([]);
  List<AdvertiseModel> get advertises => _advertises.value;

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  void resetSession() {
    _advertises.value = [];
    _isLoading.value = false;
  }

  Future<bool> getAdvertise() async {
    final epoch = SessionEpoch.value;
    try {
      _isLoading.value = true;
      final res = await Api.getList(
        path: Paths.advertises,
        query: {'limit': 100},
      );
      if (epoch != SessionEpoch.value) return false;
      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is List) {
        AdvertiseResponse resdata = AdvertiseResponse.fromJson(res.data);
        _advertises.value = resdata.data;
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value) Api.showApiError(e);
      return false;
    } finally {
      if (epoch == SessionEpoch.value) _isLoading.value = false;
    }
  }
}
