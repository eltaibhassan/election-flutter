// ignore_for_file: avoid_print
import 'dart:async';

import 'package:election/api.dart';
import 'package:election/push_registration.dart';
import 'package:election/push_topic.dart';
import 'package:election/push_notifications.dart';
import 'package:election/remote_file.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/advertise_controller.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/controllers/root_controller.dart';
import 'package:election/controllers/otp_controllers.dart';
import 'package:election/controllers/signup_controller.dart';
import 'package:election/controllers/notity_controller.dart';
import 'package:election/controllers/polls.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/screens/landing/splash_screen.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class AuthenController extends GetxController {
  AuthenController({FirebaseAuth? auth, Widget Function()? signedOutScreen})
    : _authOverride = auth,
      _signedOutScreen = signedOutScreen ?? (() => const SplashScreen());
  final FirebaseAuth? _authOverride;

  /// Where a sign-out leads; replaceable because the splash plays a video.
  final Widget Function() _signedOutScreen;
  static AuthenController get instance => Get.find();

  final isLoadingUser = false.obs;

  /// Why the election's login window ended the session (an error code, also a
  /// translation key). The welcome screen shows it until the next sign-in.
  final loginNotice = RxnString();

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  final Rxn<User> firebaseUser = Rxn<User>();
  final RxnString uid = RxnString();
  final RxString token = ''.obs;

  final verificationId = ''.obs;

  final List<StreamSubscription> _subs = [];

  // Rate limiting variables
  final Map<String, List<DateTime>> _attemptHistory = {};
  static const int maxAttempts = 5;
  static const Duration attemptWindow = Duration(minutes: 15);
  static const Duration lockoutDuration = Duration(minutes: 30);

  @override
  void onInit() {
    super.onInit();
    Api.onLoginWindowClosed = _onLoginWindowClosed;
  }

  void _onLoginWindowClosed(String code) => unawaited(endForLoginWindow(code));

  /// The server refused the voter, or the window's deadline passed. Unlike
  /// [logout] nothing waits for the network: the voter's data and screens are
  /// removed at once, and the notification cleanup runs on its own with the
  /// ended session's token. Safe to call repeatedly; only one runs.
  Future<void> endForLoginWindow(String code) async {
    if (_loggingOut || !isLoggedIn) return;
    _loggingOut = true;
    loginNotice.value = code;

    // Captured before the session state is cleared.
    final idToken = token.value;
    unawaited(
      PushRegistration.instance.endSessionAndCleanUp(
        delete: (id, type) async {
          if (idToken.isEmpty) return;
          await Api.deleteDeviceAs(idToken, token: id, type: type);
        },
        dropIdentifier: () async =>
            _resubscribeBroadcast(await _deletePushToken()),
      ),
    );

    _loadedUid = null;
    _sessionUid = null;
    _clearSessionState(signingOut: true);
    _resetPhoneSignIn();
    Get.offAll(
      _signedOutScreen,
      transition: Transition.noTransition,
      duration: Duration.zero,
    );
    try {
      // Local; no request is involved.
      await _auth.signOut();
    } catch (e) {
      // Nothing of the session is left in memory; the next refused request
      // tries again.
      debugPrint('Sign-out failed: ${e.runtimeType}');
    } finally {
      _loggingOut = false;
    }
  }

  /// Invalidates this installation's FCM token, so an identifier left on the
  /// backend (failed or offline deregistration) cannot be delivered.
  Future<bool> _deletePushToken() async {
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken().timeout(
        const Duration(seconds: 8),
      );
      return true;
    } catch (_) {
      debugPrint('Push token cleanup unavailable');
      return false;
    }
  }

  /// General notifications continue after logout, on a fresh token.
  void _resubscribeBroadcast(bool tokenDeleted) => unawaited(
    BroadcastSubscription.instance.afterLogout(tokenDeleted: tokenDeleted),
  );

  void _resetPhoneSignIn() {
    _phoneRequestVersion++;
    isRequestingCode.value = false;
    verificationId.value = '';
    _phoneNumber = null;
    _resendToken = null;
    if (Get.isRegistered<SignUpController>()) {
      SignUpController.instance.phoneNo.clear();
    }
  }

  @override
  void onReady() {
    super.onReady();

    _subs.add(
      _auth.userChanges().listen((u) async {
        firebaseUser.value = u;
        uid.value = u?.uid;
        await _handleUserChanged(u);
      }, onError: (e) => debugPrint('userChanges error: $e')),
    );

    // Listen to token changes safely
    _subs.add(
      _auth.idTokenChanges().listen((u) async {
        if (u == null) {
          token.value = '';
          return;
        }
        await refreshTokenIfNeeded(forceRefresh: false);
      }, onError: (e) => debugPrint('idTokenChanges error: $e')),
    );
  }

  @override
  void onClose() {
    for (final s in _subs) {
      s.cancel();
    }
    _attemptHistory.clear();
    if (Api.onLoginWindowClosed == _onLoginWindowClosed) {
      Api.onLoginWindowClosed = null;
    }
    super.onClose();
  }

  /// uid whose profile was last loaded. `userChanges()` also fires on every
  /// ID-token refresh; re-fetching the profile each time would burn the
  /// backend's 5/min `/api/appapi/user` budget.
  String? _loadedUid;
  bool _loggingOut = false;
  String? _sessionUid;
  String? _tokenUid;
  final Map<String, Future<String>> _tokenRequests = {};

  void _clearSessionState({bool signingOut = false}) {
    // Before the epoch changes: nothing queued for the old account may
    // register this device again.
    PushRegistration.instance.endSession();
    PushNotifications.instance.endSession(
      preserveUid: signingOut ? null : _auth.currentUser?.uid,
    );
    SessionEpoch.bump();
    unawaited(RemoteFile.clear());
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    token.value = '';
    _tokenUid = null;
    _tokenRequests.clear();
    if (Get.isRegistered<UserController>()) {
      UserController.instance.resetSession();
    }
    if (Get.isRegistered<VoterController>()) {
      VoterController.instance.resetSession();
    }
    if (Get.isRegistered<PollController>()) {
      PollController.instance.resetSession();
    }
    if (Get.isRegistered<NotificationController>()) {
      Get.find<NotificationController>().resetSession();
    }
    if (Get.isRegistered<VoitingController>()) {
      VoitingController.instance.resetSession();
    }
    if (Get.isRegistered<ElectionSettingController>()) {
      ElectionSettingController.instance.resetSession();
    }
    if (Get.isRegistered<AdvertiseController>()) {
      AdvertiseController.instance.resetSession();
    }
    // Delegations and the chosen participation identity never survive a
    // logout or an account switch.
    if (Get.isRegistered<DelegationController>()) {
      DelegationController.instance.resetSession();
    }
    if (Get.isRegistered<ElectoralProfileController>()) {
      ElectoralProfileController.instance.resetSession();
    }
    if (Get.isRegistered<WelcomeController>()) {
      WelcomeController.instance.currentIndex.value = 0;
    }
    if (Get.isRegistered<PackageInfoController>()) {
      PackageInfoController.instance.clearImages();
    }
    if (Get.isRegistered<OTPController>()) {
      OTPController.instance.otpEditingController.clear();
      OTPController.instance.messageOtpCode.value = '';
    }
  }

  Future<void> _handleUserChanged(User? user) async {
    if (_sessionUid != user?.uid) {
      final switchedAccount = _sessionUid != null && user != null;
      _clearSessionState();
      if (switchedAccount) Get.offAll(() => const SplashScreen());
      _sessionUid = user?.uid;
    }
    final epoch = SessionEpoch.value;
    if (user == null) {
      // `logout()` already cleared `_loadedUid` and navigated. At cold start
      // the stream emits null while the splash is showing. Only a session
      // ended elsewhere (revoked, deleted) still needs handling here.
      final endedElsewhere = _loadedUid != null;
      _loadedUid = null;
      UserController.instance.userInfo.value = null;
      token.value = '';
      isLoadingUser.value = false;
      if (endedElsewhere && !_loggingOut) {
        unawaited(BroadcastSubscription.instance.signedOut());
        Get.offAll(() => const SplashScreen());
      }
      return;
    }
    if (_loadedUid == user.uid &&
        UserController.instance.userInfo.value != null) {
      return;
    }
    _loadedUid = user.uid;
    isLoadingUser.value = true;
    try {
      await refreshTokenIfNeeded(forceRefresh: false);
      await UserController.instance.getUserProfile();
      if (epoch == SessionEpoch.value &&
          UserController.instance.userInfo.value != null) {
        // Notifications are optional: registration runs on its own and can
        // never fail or delay the signed-in session.
        unawaited(PushRegistration.instance.activate());
      }
    } catch (e, stack) {
      debugPrint('handleUserChanged error: $e');
      debugPrint('Stack trace: $stack');
      buildSnackError(desc: "an_error_occurred".tr);
      if (epoch == SessionEpoch.value) {
        UserController.instance.userInfo.value = null;
      }
    } finally {
      if (epoch == SessionEpoch.value) isLoadingUser.value = false;
    }
  }

  /// يجلب/يحدّث التوكن بأمان — لا يُستدعى إلا إذا كان هناك مستخدم.
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) {
    final user = _auth.currentUser;
    if (user == null) {
      token.value = '';
      _tokenUid = null;
      return Future.value('');
    }
    final key = '${user.uid}:$forceRefresh:${SessionEpoch.value}';
    return _tokenRequests.putIfAbsent(key, () async {
      final epoch = SessionEpoch.value;
      try {
        final value = await user.getIdToken(forceRefresh) ?? '';
        if (_auth.currentUser?.uid != user.uid || epoch != SessionEpoch.value) {
          return '';
        }
        token.value = value;
        _tokenUid = user.uid;
        return value;
      } catch (e) {
        debugPrint('getIdToken error: ${e.runtimeType}');
        if (_auth.currentUser?.uid == user.uid &&
            epoch == SessionEpoch.value &&
            _tokenUid == user.uid) {
          return token.value;
        }
        return '';
      } finally {
        _tokenRequests.remove(key);
      }
    });
  }

  bool get isLoggedIn => _auth.currentUser != null;

  // ===== Public API =====

  /// تأكّد من وجود التوكن بدون استعمال أي دوال إذا ما في مستخدم
  Future<void> ensureTokenReady() async {
    if (token.value.isNotEmpty) return;
    await refreshTokenIfNeeded(forceRefresh: false);
  }

  /// التحقق من معدل المحاولات لمنع هجمات القوة الغاشمة
  bool _checkRateLimit(String identifier) {
    final now = DateTime.now();
    final attempts = _attemptHistory[identifier] ?? [];

    // إزالة المحاولات القديمة خارج النافذة الزمنية
    final recentAttempts = attempts.where((attempt) {
      return now.difference(attempt) < attemptWindow;
    }).toList();

    // إذا كانت المحاولات الأخيرة كثيرة جداً، قفل الحساب
    if (recentAttempts.length >= maxAttempts) {
      final oldestAttempt = recentAttempts.first;
      final timeSinceOldest = now.difference(oldestAttempt);

      if (timeSinceOldest < lockoutDuration) {
        final remainingMinutes =
            (lockoutDuration.inMinutes - timeSinceOldest.inMinutes);
        buildSnackError(
          desc: "too_many_attempts_try_again_after_minutes".tr.replaceAll(
            '{minutes}',
            remainingMinutes.toString(),
          ),
        );
        return false;
      } else {
        // انتهى وقت القفل، امسح السجل
        _attemptHistory[identifier] = [];
      }
    }

    // تحديث السجل
    recentAttempts.add(now);
    _attemptHistory[identifier] = recentAttempts;

    return true;
  }

  /// إعادة تعيين تاريخ المحاولات (عند نجاح تسجيل الدخول)
  void _resetRateLimit(String identifier) {
    _attemptHistory.remove(identifier);
  }

  /// التحقق من صحة رقم الهاتف
  bool _isValidPhoneNumber(String phone) {
    if (phone.trim().isEmpty) return false;
    // تحقق من أن رقم الهاتف يحتوي على أرقام فقط (مع إمكانية وجود + في البداية)
    final phoneRegex = RegExp(r'^\+?[0-9]{8,15}$');
    return phoneRegex.hasMatch(phone.trim().replaceAll(' ', ''));
  }

  /// التحقق من صحة OTP
  bool _isValidOTP(String otp) {
    if (otp.trim().isEmpty) return false;
    // OTP عادة يكون 6 أرقام
    final otpRegex = RegExp(r'^[0-9]{6}$');
    return otpRegex.hasMatch(otp.trim());
  }

  /// توثيق الهاتف — لا تحتاج مستخدم مسجل مسبقًا
  final isRequestingCode = false.obs;
  String? _phoneNumber;
  int? _resendToken;
  int _phoneRequestVersion = 0;

  Future<bool> resendOTP() async {
    final phone = _phoneNumber;
    if (phone == null) return false;
    return phoneAuthentication(phone, resend: true);
  }

  Future<bool> phoneAuthentication(
    String phoneNumber, {
    bool resend = false,
  }) async {
    if (isRequestingCode.value) return false;
    if (!_isValidPhoneNumber(phoneNumber)) {
      buildSnackError(desc: 'phone_number_entered_is_incorrect'.tr);
      return false;
    }
    if (!_checkRateLimit('phone_$phoneNumber')) return false;
    isRequestingCode.value = true;
    verificationId.value = '';
    if (_phoneNumber != phoneNumber) _resendToken = null;
    _phoneNumber = phoneNumber;
    final requestVersion = ++_phoneRequestVersion;
    final completed = Completer<bool>();
    void finish(bool success) {
      if (!completed.isCompleted) completed.complete(success);
    }

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: resend ? _resendToken : null,
        verificationCompleted: (credential) async {
          if (requestVersion != _phoneRequestVersion) return;
          try {
            await _auth.signInWithCredential(credential);
            finish(true);
          } on FirebaseAuthException catch (e) {
            buildSnackError(desc: firebaseAuthErrorKey(e.code).tr);
            finish(false);
          }
        },
        codeSent: (id, resendToken) {
          if (requestVersion != _phoneRequestVersion || completed.isCompleted) {
            return;
          }
          verificationId.value = id;
          _resendToken = resendToken;
          finish(true);
        },
        codeAutoRetrievalTimeout: (id) {
          if (requestVersion != _phoneRequestVersion) return;
          verificationId.value = id;
        },
        verificationFailed: (e) {
          if (requestVersion != _phoneRequestVersion || completed.isCompleted) {
            return;
          }
          buildSnackError(desc: firebaseAuthErrorKey(e.code).tr);
          finish(false);
        },
      );
      return await completed.future.timeout(const Duration(seconds: 75));
    } on FirebaseAuthException catch (e) {
      buildSnackError(desc: firebaseAuthErrorKey(e.code).tr);
      return false;
    } catch (e) {
      buildSnackError(desc: 'REQUEST_TIMEOUT'.tr);
      return false;
    } finally {
      if (requestVersion == _phoneRequestVersion) {
        if (!completed.isCompleted) _phoneRequestVersion++;
        isRequestingCode.value = false;
      }
    }
  }

  /// التحقق من الـ OTP بأمان
  Future<bool> verifyOTP(String otp) async {
    // التحقق من صحة OTP
    if (!_isValidOTP(otp)) {
      buildSnackError(desc: "invalid_otp_code".tr);
      return false;
    }
    try {
      if (verificationId.value.isEmpty) {
        buildSnackError(desc: "verification_id_missing".tr);
        return false;
      }
      if (!_checkRateLimit('otp_${verificationId.value}')) {
        return false;
      }
      final cred = PhoneAuthProvider.credential(
        verificationId: verificationId.value,
        smsCode: otp,
      );
      final result = await _auth.signInWithCredential(cred);
      if (result.user != null) {
        _resetRateLimit('otp_${verificationId.value}');
        _resetRateLimit('phone_${result.user!.phoneNumber ?? ''}');
      }
      return result.user != null;
    } on FirebaseAuthException catch (e) {
      debugPrint('verifyOTP error: ${e.code}');
      buildSnackError(desc: firebaseAuthErrorKey(e.code).tr);
      return false;
    } catch (e) {
      debugPrint('verifyOTP error: ${e.runtimeType}');
      buildSnackError(desc: "an_error_occurred".tr);
      return false;
    }
  }

  /// تسجيل خروج آمن — لا نستدعي دوال للمستخدم إذا لم يوجد مستخدم
  ///
  /// Order matters: the device is removed from this account while the ID
  /// token is still valid, then Firebase signs out. A failed removal never
  /// blocks logout; deleting the local FCM token below then makes any
  /// identifier the backend still holds undeliverable.
  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    final removed = await PushRegistration.instance.deactivateForLogout();
    if (!removed) debugPrint('Push deregistration not confirmed');
    try {
      await _auth.signOut();
    } catch (e) {
      _loggingOut = false;
      // Still signed in: restore notifications for this session.
      if (isLoggedIn) unawaited(PushRegistration.instance.activate());
      buildSnackError(desc: 'NETWORK_ERROR'.tr);
      return;
    }
    _phoneRequestVersion++;
    isRequestingCode.value = false;
    _resubscribeBroadcast(await _deletePushToken());
    try {
      await AwesomeNotifications().cancelAll();
    } catch (_) {
      debugPrint('Push session cleanup unavailable');
    }
    _loadedUid = null;
    _sessionUid = null;
    _clearSessionState();
    _resetPhoneSignIn();
    _loggingOut = false;
    Get.offAll(_signedOutScreen);
  }
}

/// Maps Firebase Auth error codes to translation keys.
String firebaseAuthErrorKey(String code) {
  switch (code) {
    case 'invalid-phone-number':
      return 'phone_number_entered_is_incorrect';
    case 'invalid-verification-code':
    case 'invalid-verification-id':
      return 'invalid_otp_code';
    case 'session-expired':
    case 'code-expired':
      return 'otp_session_expired';
    case 'too-many-requests':
    case 'quota-exceeded':
      return 'RATE_LIMIT';
    case 'network-request-failed':
      return 'NETWORK_ERROR';
    case 'invalid-app-credential':
    case 'missing-app-credential':
    case 'app-not-authorized':
    case 'captcha-check-failed':
      return 'app_verification_failed';
    case 'user-disabled':
      return 'FORBIDDEN';
    default:
      return 'an_error_occurred';
  }
}
