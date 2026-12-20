import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/remote_file.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';

class UserController extends GetxController {
  UserController({Future<String> Function()? deviceTokenProvider})
    : _deviceTokenProvider = deviceTokenProvider ?? PubFuntion.getToken;
  final Future<String> Function() _deviceTokenProvider;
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

  final ImagePicker _picker = ImagePicker();

  final RxBool _isLoading = false.obs;
  bool get isLoading => _isLoading.value;

  final RxBool _userFound = false.obs;
  bool get userFound => _userFound.value;

  @override
  void onInit() {
    super.onInit();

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

  Future<void> loadInitialData() async {
    final epoch = SessionEpoch.value;
    isInitializingProfile.value = true;
    try {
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
      bioController.text = _readString(user, ['bio', 'description', 'about']);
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

  Future<void>? _profileInFlight;
  DateTime? _profileLoadedAt;

  /// Loads the signed-in voter. Concurrent callers share one request, and
  /// non-forced calls within 15 s reuse the last result: the backend allows
  /// only 5 `/api/appapi/user` calls per minute per voter.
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

  final errorKey = RxnString();

  Future<void> _loadUserProfile() async {
    final epoch = SessionEpoch.value;
    errorKey.value = null;
    try {
      // Only the very first load blocks the UI with a loader.
      _isLoading.value = userInfo.value == null;

      final deviceToken = await _deviceTokenProvider();
      if (epoch != SessionEpoch.value) return;
      if (deviceToken.isEmpty) throw ApiException('PUSH_TOKEN_UNAVAILABLE');
      final res = await Api.getApi(
        path: Paths.user,
        query: {"deviceToken": deviceToken},
      );

      if (epoch != SessionEpoch.value) return; // previous account's response
      final data = res.data is Map ? res.data["data"] : null;
      if (data is Map) {
        userInfo.value = VotersModel.fromJson(Map<String, dynamic>.from(data));
        _profileLoadedAt = DateTime.now();
      } else {
        throw ApiException('INVALID_RESPONSE');
      }
    } catch (e) {
      if (epoch != SessionEpoch.value) return;
      final ex = Api.toApiException(e);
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
      if (epoch == SessionEpoch.value) _isLoading.value = false;
    }
  }

  void resetSession() {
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
    bioController.clear();
    phoneController.clear();
  }

  Future<void> updateUserProfile() async {
    if (isSaving.value || isInitializingProfile.value) return;
    final epoch = SessionEpoch.value;
    final voterId = userInfo.value?.id;
    if (voterId == null || voterId.isEmpty) return;

    try {
      isSaving.value = true;

      String finalAvatarUrl = avatarUrl.value;
      String finalCvUrl = cvUrl.value;

      if (avatarFile.value != null) {
        final formData = dio.FormData.fromMap({
          'directory': 'photos',
          'file': await dio.MultipartFile.fromFile(avatarFile.value!.path),
        });

        final uploadedAvatarUrl = await Api.uploadFile(
          path: Paths.storage,
          formData: formData,
        );

        if (uploadedAvatarUrl != null && uploadedAvatarUrl.isNotEmpty) {
          finalAvatarUrl = uploadedAvatarUrl;
        }
      }

      if (cvFile.value?.path != null && cvFile.value!.path!.isNotEmpty) {
        final formData = dio.FormData.fromMap({
          'file': await dio.MultipartFile.fromFile(cvFile.value!.path!),
        });

        final uploadedCvUrl = await Api.uploadFile(
          path: Paths.storage,
          formData: formData,
        );

        if (uploadedCvUrl != null && uploadedCvUrl.isNotEmpty) {
          finalCvUrl = uploadedCvUrl;
        }
      }

      if (epoch != SessionEpoch.value) return;
      final query = {
        "_id": voterId,
        if (finalAvatarUrl.isNotEmpty) "photoURL": finalAvatarUrl,
        "cv": finalCvUrl,
        "bio": bioController.text.trim(),
      };

      final res = await Api.patchApi(path: Paths.voters, data: query);

      if (epoch != SessionEpoch.value) return;
      if (res.statusCode == 200 || res.statusCode == 201) {
        avatarUrl.value = finalAvatarUrl;
        cvUrl.value = finalCvUrl;

        avatarFile.value = null;
        cvFile.value = null;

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
            : ex.message.tr,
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
    } catch (_) {
      _showError('failed_to_capture_image'.tr);
    }
  }

  void removeAvatar() {
    avatarFile.value = null;
    avatarUrl.value = '';
  }

  Future<void> pickCvFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (file == null) return;

      cvFile.value = file;
      cvUrl.value = '';
    } catch (_) {
      _showError('failed_to_pick_file'.tr);
    }
  }

  void removeCv() {
    cvFile.value = null;
    cvUrl.value = '';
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
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          decoration: BoxDecoration(
            color: Get.theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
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
