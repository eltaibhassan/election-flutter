// ignore_for_file: avoid_print

import 'package:election/api.dart';
import 'package:election/models/polls.dart';
import 'package:get/get.dart';

class PollController extends GetxController {
  static PollController get instance => Get.find();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final RxBool _isSubmitting = false.obs;
  bool get isSubmitting => _isSubmitting.value;

  final Rx<PollResponse?> _polls = Rx<PollResponse?>(null);
  PollResponse? get polls => _polls.value;

  PollModel? get poll => _polls.value?.data;
  bool get hasParticipated => poll?.hasParticipated == true;

  final errorKey = RxnString();
  int _generation = 0;
  void resetSession() {
    _generation++;
    _polls.value = null;
    _isLoading.value = false;
    _isSubmitting.value = false;
    errorKey.value = null;
  }

  Future<bool> getActivePoll({Map<String, dynamic>? query}) async {
    final epoch = SessionEpoch.value;
    final generation = ++_generation;
    errorKey.value = null;
    try {
      _isLoading.value = true;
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

      return true;
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        _polls.value = null;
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

  Future<bool> submitPoll(Map<String, dynamic> payload) async {
    if (_isSubmitting.value) return false;
    if (hasParticipated) return false;
    final epoch = SessionEpoch.value;

    try {
      _isSubmitting.value = true;
      final res = await Api.postApi(path: Paths.pollresponse, data: payload);
      if (epoch != SessionEpoch.value) return false;
      if (res.data is Map && res.data['ok'] == true) {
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
      if (epoch == SessionEpoch.value) Api.showApiError(e);
      return false;
    } finally {
      if (epoch == SessionEpoch.value) _isSubmitting.value = false;
    }
  }
}
