import 'package:election/state/snapshot_refresh.dart';

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/push_topic.dart';
import 'package:election/remote_file.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/function/validator.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';

class UserController extends GetxController {
  static UserController get instance => Get.find<UserController>();

  final Rxn<VotersModel> userInfo = Rxn<VotersModel>();

  final phoneController = TextEditingController();
  final bioController = TextEditingController();

  final phoneText = ''.obs;
  final bioText = ''.obs;

  final Rxn<File> avatarFile = Rxn<File>();
  final RxString avatarUrl = ''.obs;

  final Rxn<PlatformFile> cvFile = Rxn<PlatformFile>();
  final RxString cvUrl = ''.obs;

  final isSaving = false.obs;
  final isInitializingProfile = false.obs;

  /// Backend upload limit (`MAX_UPLOAD_BYTES`, default 10 MiB).
  static const int maxUploadBytes = 10 * 1024 * 1024;

  /// Uploads that already succeeded for the file currently picked. When the
  /// profile PATCH fails after an upload, a retry reuses the stored URL
  /// instead of uploading (and orphaning) the same file again.
  ({String path, String url})? _avatarUpload;
  ({String path, String url})? _cvUpload;

  final ImagePicker _picker = ImagePicker();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final RxBool _userFound = false.obs;
  bool get userFound => _userFound.value;

  @override
  void onInit() {
    super.onInit();

    // Stage notices are published per election: follow the loaded voter's one.
    ever(userInfo, (voter) {
      if (voter == null) return;
      unawaited(
        BroadcastSubscription.instance.followElection(voter.electionId),
      );
    });

    phoneController.addListener(() {
      phoneText.value = phoneController.text;
    });

    bioController.addListener(() {
      bioText.value = bioController.text;
    });

    // loadInitialData();
  }

  @override
  void onClose() {
    invalidatePendingProfile();
    fetchState.reset();
    phoneController.dispose();
    bioController.dispose();
    super.onClose();
  }

  Future<String?> checkUser({required String q}) async {
    final epoch = SessionEpoch.value;
    try {
      _isLoading.value = true;
      _userFound.value = false;
      final Map<String, dynamic> query = {"q": q};
      final res = await Api.getApi(path: Paths.checkuser, query: query);
      final status = res.data is Map ? res.data["data"]?.toString() : null;
      _userFound.value = status == "Ok";
      return status;
    } catch (e) {
      if (epoch != SessionEpoch.value) return null;
      _userFound.value = false;
      Api.showApiError(e);
      return null;
    } finally {
      if (epoch == SessionEpoch.value) _isLoading.value = false;
    }
  }

  /// The biography the server really holds. A voter without one is parsed with
  /// [kNoBioPlaceholder]; that display text must not enter the editor, or the
  /// next save (even of just the photo) would persist it as the voter's bio.
  String get _serverBio {
    final bio = userInfo.value?.bio.trim() ?? '';
    return bio == kNoBioPlaceholder ? '' : bio;
  }

  String get _serverPhoto => userInfo.value?.photoURL.trim() ?? '';
  String get _serverCv => userInfo.value?.cv.trim() ?? '';

  /// Unsaved picks belong to one visit of the screen; a fresh visit starts
  /// from the saved profile.
  void _discardPendingEdits() {
    avatarFile.value = null;
    cvFile.value = null;
    _avatarUpload = null;
    _cvUpload = null;
  }

  /// The biography is optional; a non-empty one follows the shared length rule.
  ///
  /// A biography the voter did not touch is never re-validated: one written on
  /// the web (rich text) can be longer than the app's limit and must not
  /// block saving an unrelated photo or CV change.
  String? validateBio(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty || text == _serverBio) return null;
    return MyValidator.mixLong(text);
  }

  Future<void> loadInitialData() async {
    if (isSaving.value) return;
    final epoch = SessionEpoch.value;
    isInitializingProfile.value = true;
    try {
      _discardPendingEdits();
      if (userInfo.value == null) {
        phoneText.value = '';
        bioText.value = '';
        return;
      }
      await getUserProfile();
      if (epoch != SessionEpoch.value) return;
      final user = userInfo.value;
      if (user == null) return;
      phoneController.text = _readString(user, [
        'phone',
        'mobile',
        'phoneNumber',
      ]);
      bioController.text = _serverBio;
      avatarUrl.value = _readString(user, [
        'photoURL',
        'image',
        'avatar',
        'avatarUrl',
        'photo',
        'photoUrl',
      ]);
      cvUrl.value = _readString(user, ['cv', 'cvUrl', 'resume', 'resumeUrl']);
      phoneText.value = phoneController.text;
      bioText.value = bioController.text;
    } finally {
      if (epoch == SessionEpoch.value) isInitializingProfile.value = false;
    }
  }

  int _profileGeneration = 0;

  /// A confirmed mutation supersedes every earlier profile read.
  void invalidatePendingProfile() => _profileGeneration++;
  Future<void>? _profileInFlight;
  DateTime? _profileLoadedAt;

  /// Loads the signed-in voter. Concurrent callers share one request, and
  /// non-forced calls within 15 s reuse the last result: the backend allows
  /// 10 `/api/appapi/user` calls per minute per voter.
  Future<void> getUserProfile({bool force = false}) {
    final inFlight = _profileInFlight;
    if (inFlight != null) {
      // A forced load must observe state after the caller's write (e.g. a
      // vote), so it cannot reuse a request that started before it.
      if (!force) return inFlight;
      return inFlight.then((_) => getUserProfile(force: true));
    }
    final loadedAt = _profileLoadedAt;
    if (!force &&
        userInfo.value != null &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < const Duration(seconds: 15)) {
      return Future.value();
    }
    late final Future<void> f;
    f = _loadUserProfile().whenComplete(() {
      if (identical(_profileInFlight, f)) _profileInFlight = null;
    });
    _profileInFlight = f;
    return f;
  }

  final fetchState = SnapshotRefresh();
  RxnString get errorKey => fetchState.error;

  Future<void> _loadUserProfile() async {
    final epoch = SessionEpoch.value;
    final generation = ++_profileGeneration;
    errorKey.value = null;
    try {
      // Only the very first load blocks the UI with a loader.
      fetchState.begin(hasData: userInfo.value != null);
      _isLoading.value = fetchState.loading.value;

      // The profile never depends on push notifications: no device
      // identifier is sent here. Registration is a separate best-effort step
      // (`PushRegistration`) that runs after the profile has loaded.
      final res = await Api.getApi(path: Paths.user);

      if (epoch != SessionEpoch.value || generation != _profileGeneration) {
        return; // obsolete context
      }
      final data = res.data is Map ? res.data["data"] : null;
      if (data is Map) {
        userInfo.value = VotersModel.fromJson(Map<String, dynamic>.from(data));
        _profileLoadedAt = DateTime.now();
        fetchState.succeed();
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
    } catch (e) {
      if (epoch != SessionEpoch.value || generation != _profileGeneration) {
        return;
      }
      final ex = Api.toApiException(e);
      fetchState.fail(ex, hasData: userInfo.value != null);
      // Mutation outcome checks require the failed forced-profile read to stay explicit.
      errorKey.value = ex.message;
      debugPrint('getUserProfile error: status=${ex.status} key=${ex.message}');
      // Transient failures (offline, 429, 5xx) keep the last known profile.
      // Auth/scope failures mean the session is not usable any more.
      final s = ex.status;
      if (s == 401 || s == 403 || s == 404) {
        userInfo.value = null;
        Api.showApiError(ex);
      } else if (userInfo.value == null) {
        Api.showApiError(ex);
      }
    } finally {
      if (epoch == SessionEpoch.value && generation == _profileGeneration) {
        fetchState.finish();
        _isLoading.value = false;
      }
    }
  }

  void resetSession() {
    _profileGeneration++;
    fetchState.reset();
    _profileInFlight = null;
    _isLoading.value = false;
    _userFound.value = false;
    errorKey.value = null;
    isSaving.value = false;
    isInitializingProfile.value = false;
    userInfo.value = null;
    _profileLoadedAt = null;
    avatarFile.value = null;
    avatarUrl.value = '';
    cvFile.value = null;
    cvUrl.value = '';
    _avatarUpload = null;
    _cvUpload = null;
    bioController.clear();
    phoneController.clear();
  }

  /// Uploads [path] unless the same file was already uploaded by an earlier,
  /// failed save attempt.
  Future<String> _upload({
    required String path,
    required ({String path, String url})? cached,
    required void Function(({String path, String url})) remember,
    String? directory,
  }) async {
    if (cached != null && cached.path == path) return cached.url;
    final formData = dio.FormData.fromMap({
      'directory': ?directory,
      'file': await dio.MultipartFile.fromFile(path),
    });
    final url = await Api.uploadFile(path: Paths.storage, formData: formData);
    if (url == null || url.isEmpty) throw ApiException('INVALID_RESPONSE');
    remember((path: path, url: url));
    return url;
  }

  /// Saves only what the voter changed. Fields left alone are not sent, so
  /// they cannot be overwritten (or re-validated) by an unrelated edit.
  Future<void> updateUserProfile() async {
    if (isSaving.value || isInitializingProfile.value) return;
    final epoch = SessionEpoch.value;
    final voterId = userInfo.value?.id;
    if (voterId == null || voterId.isEmpty) return;

    final bio = bioController.text.trim();
    final bioError = validateBio(bio);
    if (bioError != null) {
      _showError(bioError);
      return;
    }

    final pendingAvatar = avatarFile.value;
    final pendingCv = cvFile.value;
    if (pendingCv != null && (pendingCv.path ?? '').isEmpty) {
      _showError('failed_to_pick_file'.tr);
      return;
    }

    final photoChanged =
        pendingAvatar != null || avatarUrl.value.trim() != _serverPhoto;
    final cvChanged = pendingCv != null || cvUrl.value.trim() != _serverCv;
    final bioChanged = bio != _serverBio;
    if (!photoChanged && !cvChanged && !bioChanged) {
      _showSuccess('profile_updated_successfully'.tr);
      return;
    }

    try {
      isSaving.value = true;

      var photo = avatarUrl.value.trim();
      var cv = cvUrl.value.trim();

      if (pendingAvatar != null) {
        photo = await _upload(
          path: pendingAvatar.path,
          cached: _avatarUpload,
          remember: (v) => _avatarUpload = v,
          directory: 'photos',
        );
      }
      if (pendingCv != null) {
        cv = await _upload(
          path: pendingCv.path!,
          cached: _cvUpload,
          remember: (v) => _cvUpload = v,
        );
      }

      if (epoch != SessionEpoch.value) return;
      final body = <String, dynamic>{
        '_id': voterId,
        if (photoChanged) 'photoURL': photo,
        if (cvChanged) 'cv': cv,
        if (bioChanged) 'bio': bio,
      };

      final res = await Api.patchApi(path: Paths.voters, data: body);

      if (epoch != SessionEpoch.value) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        avatarUrl.value = photo;
        cvUrl.value = cv;
        avatarFile.value = null;
        cvFile.value = null;
        _avatarUpload = null;
        _cvUpload = null;

        invalidatePendingProfile();
        // Keep the cached profile in step with what was just saved, so the
        // screen still shows it if the confirming reload below fails (rate
        // limit, offline) instead of reverting to the previous values.
        userInfo.value = userInfo.value?.copyWith(
          photoURL: photo,
          cv: cv,
          bio: bio,
        );

        await getUserProfile(force: true);

        if (epoch != SessionEpoch.value) return;
        _showSuccess('profile_updated_successfully'.tr);
      } else {
        _showError('failed_to_update_profile'.tr);
      }
    } catch (e) {
      if (epoch != SessionEpoch.value) return;
      final ex = Api.toApiException(e);
      debugPrint('updateUserProfile error: status=${ex.status}');
      _showError(
        ex.message == 'unknown_error_occurred'
            ? 'failed_to_update_profile'.tr
            : ex.localizedMessage,
      );
    } finally {
      if (epoch == SessionEpoch.value) isSaving.value = false;
    }
  }

  String _readString(dynamic model, List<String> possibleKeys) {
    try {
      final json = model.toJson();
      if (json is Map<String, dynamic>) {
        for (final key in possibleKeys) {
          final value = json[key];
          if (value is String && value.trim().isNotEmpty) {
            return value.trim();
          }
        }
      }
    } catch (_) {}
    return '';
  }

  Future<void> pickAvatarFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
      );

      if (image == null) return;

      avatarFile.value = File(image.path);
      avatarUrl.value = '';
      _avatarUpload = null;
    } catch (_) {
      _showError('failed_to_pick_image'.tr);
    }
  }

  Future<void> pickAvatarFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1200,
      );

      if (image == null) return;

      avatarFile.value = File(image.path);
      avatarUrl.value = '';
      _avatarUpload = null;
    } catch (_) {
      _showError('failed_to_capture_image'.tr);
    }
  }

  void removeAvatar() {
    avatarFile.value = null;
    avatarUrl.value = '';
    _avatarUpload = null;
  }

  Future<void> pickCvFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (file == null) return;
      if ((file.path ?? '').isEmpty) {
        _showError('failed_to_pick_file'.tr);
        return;
      }
      final size = file.lengthSync() ?? await file.length();
      if (size != null && size > maxUploadBytes) {
        _showError('PAYLOAD_TOO_LARGE'.tr);
        return;
      }

      cvFile.value = file;
      cvUrl.value = '';
      _cvUpload = null;
    } catch (_) {
      _showError('failed_to_pick_file'.tr);
    }
  }

  void removeCv() {
    cvFile.value = null;
    cvUrl.value = '';
    _cvUpload = null;
  }

  Future<void> openCv() async {
    try {
      final file = cvFile.value;

      if (file?.path != null && file!.path!.isNotEmpty) {
        await OpenFilex.open(file.path!);
        return;
      }

      if (cvUrl.value.isNotEmpty) {
        await RemoteFile.open(cvUrl.value);
      }
    } catch (_) {
      _showError(
        'unable_to_open_file'.tr.isEmpty
            ? 'Unable to open file'
            : 'unable_to_open_file'.tr,
      );
    }
  }

  Future<void> saveProfile() async {
    await updateUserProfile();
  }

  void showAvatarOptions() {
    Get.bottomSheet(
      SafeArea(
        // Get.bottomSheet hosts the sheet in Flutter's own material library;
        // these ListTiles are material_ui's and need its Material ancestor.
        // The Material paints the sheet's colour and rounded top itself (a
        // coloured box above the tiles would hide their ink splashes).
        child: Material(
          color: Get.theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Get.theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 20),
                _bottomActionTile(
                  icon: Icons.photo_library_outlined,
                  title: 'choose_from_gallery'.tr,
                  onTap: () {
                    Get.back();
                    pickAvatarFromGallery();
                  },
                ),
                _bottomActionTile(
                  icon: Icons.camera_alt_outlined,
                  title: 'take_photo'.tr,
                  onTap: () {
                    Get.back();
                    pickAvatarFromCamera();
                  },
                ),
                _bottomActionTile(
                  icon: Icons.delete_outline,
                  title: 'remove_photo'.tr,
                  color: Colors.red,
                  onTap: () {
                    Get.back();
                    removeAvatar();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomActionTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color? color,
  }) {
    final effectiveColor = color ?? Get.theme.colorScheme.onSurface;

    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: effectiveColor),
      title: Text(
        title,
        style: TextStyle(color: effectiveColor, fontWeight: FontWeight.w600),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  void _showSuccess(String msg) => buildSnackSuccess(desc: msg);
  void _showError(String msg) => buildSnackError(desc: msg);
}
