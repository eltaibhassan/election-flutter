import 'package:election/state/snapshot_refresh.dart';
// ignore_for_file: avoid_print

import 'dart:async';

import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/models/polls.dart';
import 'package:get/get.dart';

class PollController extends GetxController {
  static PollController get instance => Get.find();

  final fetchState = SnapshotRefresh();
  final _reads = ReadRequests();
  Map<String, dynamic>? _query;
  RxBool get _isLoading => fetchState.loading;
  bool get isRefreshing => fetchState.refreshing.value;
  bool get isLoading => _isLoading.value;

  final RxBool _isSubmitting = false.obs;
  bool get isSubmitting => _isSubmitting.value;

  final Rx<PollResponse?> _polls = Rx<PollResponse?>(null);
  PollResponse? get polls => _polls.value;

  PollModel? get poll => _polls.value?.data;
  bool get hasParticipated => poll?.hasParticipated == true;

  RxnString get errorKey => fetchState.error;
  int _generation = 0;

  /// Earliest time the poll may be requested again after a 429. Refreshing
  /// sooner shows the wait instead of spending more of the budget.
  DateTime? _retryNotBefore;

  void resetSession() {
    fetchState.reset();
    _reads.reset();
    _query = null;
    _generation++;
    _retryNotBefore = null;
    _polls.value = null;
    _isLoading.value = false;
    _isSubmitting.value = false;
    errorKey.value = null;
  }

  Future<bool> getActivePoll({
    Map<String, dynamic>? query,
    bool fresh = false,
  }) {
    final parameters = Map<String, dynamic>.from(query ?? _query ?? const {});
    final key = '${SessionEpoch.value}:${readQueryKey(parameters)}';
    if (fetchState.selectContext(key)) {
      _polls.value = null;
      _generation++;
      _reads.reset();
    }
    _query = parameters;
    return _reads.run(key, () => _load(query: parameters), fresh: fresh);
  }

  Future<bool> _load({Map<String, dynamic>? query}) async {
    final epoch = SessionEpoch.value;
    final notBefore = _retryNotBefore;
    if (notBefore != null && DateTime.now().isBefore(notBefore)) {
      final wait = notBefore.difference(DateTime.now());
      fetchState.fail(
        ApiException('RATE_LIMIT', status: 429, retryAfter: wait),
        hasData: _polls.value != null,
      );
      return false;
    }
    final generation = ++_generation;
    errorKey.value = null;
    try {
      fetchState.begin(hasData: _polls.value != null);
      final res = await Api.getApi(path: Paths.polls, query: query);
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      if (res.data is Map &&
          res.data['ok'] == true &&
          res.data['data'] != null &&
          res.data['data'] is Map) {
        _polls.value = PollResponse.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
      } else {
        _polls.value = null;
      }

      fetchState.succeed();
      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        final ex = Api.toApiException(e);
        final wait = ex.retryAfter;
        if (ex.kind == ApiErrorKind.rateLimited && wait != null) {
          _retryNotBefore = DateTime.now().add(wait);
        }
        if (!fetchState.fail(ex, hasData: _polls.value != null)) {
          _polls.value = null;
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

  Future<bool> submitPoll(Map<String, dynamic> payload) async {
    if (_isSubmitting.value) return false;
    if (hasParticipated) return false;
    final epoch = SessionEpoch.value;

    try {
      _isSubmitting.value = true;
      final res = await Api.postApi(path: Paths.pollresponse, data: payload);
      if (epoch != SessionEpoch.value) return false;
      if (res.data is Map && res.data['ok'] == true) {
        _generation++;
        _reads.reset();
        fetchState.succeed();
        fetchState.finish();
        final current = poll;
        if (current != null) {
          _polls.value = PollResponse(
            data: current.copyWith(hasParticipated: true),
          );
        }
        return true;
      }

      return false;
    } catch (e) {
      if (epoch != SessionEpoch.value) return false;
      final ex = Api.toApiException(e);
      Api.showApiError(ex);
      // Never resubmitted automatically. The server's view replaces ours:
      // an earlier answer counts, and a poll that closed is reloaded.
      if (ex.code == 'POLL_ALREADY_ANSWERED') {
        final current = poll;
        if (current != null) {
          _polls.value = PollResponse(
            data: current.copyWith(hasParticipated: true),
          );
        }
      } else if (ex.code == 'POLL_UNAVAILABLE') {
        _isSubmitting.value = false;
        unawaited(getActivePoll());
      }
      return false;
    } finally {
      if (epoch == SessionEpoch.value) _isSubmitting.value = false;
    }
  }

  @override
  void onClose() {
    resetSession();
    super.onClose();
  }
}
