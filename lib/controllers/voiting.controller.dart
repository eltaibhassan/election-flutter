// ignore_for_file: avoid_print
import 'dart:async';

import 'package:election/api.dart';
import 'package:election/models/result.dart';
import 'package:get/get.dart';

class VoitingController extends GetxController {
  static VoitingController get instance => Get.find();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final Rx<ResultResponse?> _results = Rx<ResultResponse?>(null);
  ResultResponse? get results => _results.value;

  final errorKey = RxnString();
  int _generation = 0;
  void resetSession() {
    _generation++;
    _results.value = null;
    _isLoading.value = false;
    errorKey.value = null;
  }

  Future<bool> getVoting({Map<String, dynamic>? query}) async {
    final epoch = SessionEpoch.value;
    final generation = ++_generation;
    errorKey.value = null;
    try {
      _isLoading.value = true;
      var res = await Api.getList(path: Paths.voting, query: query);
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      if (res.data is Map &&
          res.data["ok"] == true &&
          res.data["data"] != null &&
          res.data["data"] is List) {
        _results.value = ResultResponse.fromJson(
          res.data as Map<String, dynamic>,
        );
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        _results.value = null;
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
