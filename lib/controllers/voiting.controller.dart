import 'package:election/state/snapshot_refresh.dart';

// ignore_for_file: avoid_print
import 'dart:async';

import 'package:election/api.dart';
import 'package:election/models/result.dart';
import 'package:get/get.dart';

class VoitingController extends GetxController {
  static VoitingController get instance => Get.find();

  final fetchState = SnapshotRefresh();
  final _reads = ReadRequests();
  Map<String, dynamic>? _query;
  RxBool get _isLoading => fetchState.loading;
  bool get isRefreshing => fetchState.refreshing.value;
  bool get isLoading => _isLoading.value;

  final Rx<ResultResponse?> _results = Rx<ResultResponse?>(null);
  ResultResponse? get results => _results.value;

  RxnString get errorKey => fetchState.error;
  int _generation = 0;
  void resetSession() {
    fetchState.reset();
    _reads.reset();
    _query = null;
    _generation++;
    _results.value = null;
    _isLoading.value = false;
    errorKey.value = null;
  }

  Future<bool> getVoting({Map<String, dynamic>? query, bool fresh = false}) {
    final parameters = Map<String, dynamic>.from(query ?? _query ?? const {});
    final key = '${SessionEpoch.value}:${readQueryKey(parameters)}';
    if (fetchState.selectContext(key)) {
      _results.value = null;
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
      fetchState.begin(hasData: _results.value != null);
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
      fetchState.succeed();
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        final ex = Api.toApiException(e);
        if (!fetchState.fail(ex, hasData: _results.value != null)) {
          _results.value = null;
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
