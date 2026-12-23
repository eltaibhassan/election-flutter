import 'package:election/state/snapshot_refresh.dart';

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/models/delegation.dart';
import 'package:election/utils/function/delegation_validation.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

/// Election delegations: the voter's own requests (principal) and the approvals
/// that name them as proxy, with their operational availability. WHICH of them
/// is used right now is the business of `ElectoralProfileController`.
/// Everything is cleared on logout, account switch and when the election
/// changes, so a principal is never carried over between sessions.
class DelegationController extends GetxController {
  static DelegationController get instance => Get.find();

  final data = Rxn<MyDelegationsResponse>();
  final isLoading = false.obs;
  final isSubmitting = false.obs;
  final fetchState = SnapshotRefresh();
  RxnString get errorKey => fetchState.error;

  int _generation = 0;
  bool _fetching = false;

  List<AssignedDelegation> get assigned =>
      data.value?.asProxy ?? const <AssignedDelegation>[];
  MyDelegation? get latest => data.value?.latest;

  /// Server decision (server clock) from the election settings snapshot.
  /// Falls back to the delegations response; false when neither is known.
  DelegationAccess get access {
    final fromSettings = Get.isRegistered<ElectionSettingController>()
        ? ElectionSettingController.instance.electionSettings?.delegation.access
        : null;
    return fromSettings ??
        data.value?.snapshot.access ??
        const DelegationAccess();
  }

  bool get canRequest => access.canRequest;

  /// The proxy is present in an attendance-required stage (a precondition; the
  /// per-delegation [AssignedDelegation.availability] also needs the
  /// principal to be absent).
  bool get proxyCanActNow =>
      (data.value?.snapshot.access.proxyCanActNow ?? false) ||
      access.proxyCanActNow;

  void resetSession() {
    fetchState.reset();
    _generation++;
    _fetching = false;
    data.value = null;
    isLoading.value = false;
    isSubmitting.value = false;
    errorKey.value = null;
  }

  Future<bool>? _inflight;

  Future<bool> fetch() {
    if (_fetching) return Future.value(false);
    final run = _run();
    _inflight = run;
    return run.whenComplete(() {
      if (identical(_inflight, run)) _inflight = null;
    });
  }

  /// Fresh data, awaited: waits for a request already in flight (its answer may
  /// predate the caller's reason to refresh) and then fetches again.
  Future<bool> refreshNow() async {
    while (_fetching) {
      final pending = _inflight;
      if (pending == null) break;
      await pending.catchError((_) => false);
    }
    return fetch();
  }

  Future<bool> _run() async {
    _fetching = true;
    final generation = ++_generation;
    final epoch = SessionEpoch.value;
    errorKey.value = null;
    try {
      fetchState.begin(hasData: data.value != null);
      isLoading.value = data.value == null;
      final res = await Api.getApi(path: Paths.delegations);
      if (epoch != SessionEpoch.value || generation != _generation) {
        return false;
      }
      final body = res.data;
      if (body is Map && body['ok'] == true && body['data'] is Map) {
        final next = MyDelegationsResponse.fromJson(
          Map<String, dynamic>.from(body['data'] as Map),
        );
        data.value = next;
        fetchState.succeed();
        return true;
      }
      throw ApiException('INVALID_RESPONSE');
    } catch (e) {
      if (epoch == SessionEpoch.value && generation == _generation) {
        final ex = Api.toApiException(e);
        if (!fetchState.fail(ex, hasData: data.value != null)) {
          data.value = null;
        }
      }
      return false;
    } finally {
      if (generation == _generation) {
        _fetching = false;
        fetchState.finish();
        isLoading.value = false;
      }
    }
  }

  Future<String> _upload(XFile image) async {
    final form = dio.FormData.fromMap({
      'file': await dio.MultipartFile.fromFile(image.path),
      'directory': 'delegations',
    });
    final url = await Api.uploadFile(path: Paths.storage, formData: form);
    if (url == null || url.trim().isEmpty) {
      throw ApiException('INVALID_RESPONSE');
    }
    return url;
  }

  /// Returns null on success, otherwise the translation key of the problem.
  /// A second tap while a request is running is ignored.
  Future<String?> submit({required String phone, required XFile? image}) async {
    if (isSubmitting.value) return 'loading';
    final phoneError = delegationPhoneError(phone);
    if (phoneError != null) return phoneError;
    final bytes = image == null ? null : await File(image.path).length();
    final imageError = delegationImageError(path: image?.path, bytes: bytes);
    if (imageError != null) return imageError;

    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      final documentUrl = await _upload(image!);
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      await Api.postApi(
        path: Paths.delegations,
        data: {'proxyPhone': phone.trim(), 'documentUrl': documentUrl},
      );
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(refreshNow());
      unawaited(ElectionSettingController.instance.getElectionSettings());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }

  /// Changes a still-pending request (proxy phone and/or document).
  Future<String?> editPending({
    required String id,
    String? phone,
    XFile? image,
  }) async {
    if (isSubmitting.value) return 'loading';
    if (phone != null && delegationPhoneError(phone) != null) {
      return delegationPhoneError(phone);
    }
    if (image != null) {
      final err = delegationImageError(
        path: image.path,
        bytes: await File(image.path).length(),
      );
      if (err != null) return err;
    }
    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      final documentUrl = image == null ? null : await _upload(image);
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      await Api.patchApi(
        path: Paths.delegations,
        data: {
          '_id': id,
          'proxyPhone': ?phone?.trim(),
          'documentUrl': ?documentUrl,
        },
      );
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(refreshNow());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }

  Future<String?> cancelPending(String id) async {
    if (isSubmitting.value) return 'loading';
    isSubmitting.value = true;
    final epoch = SessionEpoch.value;
    try {
      await Api.deleteApi(path: Paths.delegations, data: {'id': id});
      if (epoch != SessionEpoch.value) return 'REQUEST_CANCELLED';
      unawaited(refreshNow());
      unawaited(ElectionSettingController.instance.getElectionSettings());
      return null;
    } catch (e) {
      return Api.toApiException(e).message;
    } finally {
      if (epoch == SessionEpoch.value) isSubmitting.value = false;
    }
  }

  @override
  void onClose() {
    resetSession();
    super.onClose();
  }
}
