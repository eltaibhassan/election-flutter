import 'dart:async';

import 'package:election/controllers/auth_rep.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class TestUser extends Fake implements User {
  TestUser(this.id);
  final String id;
  int tokenRequests = 0;
  Completer<String?>? pendingToken;
  @override
  String get uid => id;
  @override
  String get phoneNumber => '+15555550101';
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    tokenRequests++;
    return pendingToken == null ? '$id-token' : await pendingToken!.future;
  }
}

class TestCredential extends Fake implements UserCredential {
  TestCredential(this.value);
  final User value;
  @override
  User get user => value;
}

class TestFirebaseAuth extends Fake implements FirebaseAuth {
  TestUser? user;
  int smsRequests = 0;
  int credentialRequests = 0;
  int? resendToken;
  String? failCode;
  bool signOutFails = false;
  void Function(String, int?)? codeSentCallback;
  @override
  User? get currentUser => user;
  @override
  Future<void> verifyPhoneNumber({
    String? phoneNumber,
    PhoneMultiFactorInfo? multiFactorInfo,
    required PhoneVerificationCompleted verificationCompleted,
    required PhoneVerificationFailed verificationFailed,
    required PhoneCodeSent codeSent,
    required PhoneCodeAutoRetrievalTimeout codeAutoRetrievalTimeout,
    Duration timeout = const Duration(seconds: 30),
    int? forceResendingToken,
    MultiFactorSession? multiFactorSession,
    String? autoRetrievedSmsCodeForTesting,
  }) async {
    smsRequests++;
    resendToken = forceResendingToken;
    codeSentCallback = codeSent;
    if (failCode != null) {
      verificationFailed(FirebaseAuthException(code: failCode!));
    }
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    credentialRequests++;
    if (failCode != null) throw FirebaseAuthException(code: failCode!);
    user = TestUser('test-user');
    return TestCredential(user!);
  }

  @override
  Future<void> signOut() async {
    if (signOutFails) {
      throw FirebaseAuthException(code: 'network-request-failed');
    }
    user = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirebaseAuth firebase;
  late AuthenController auth;
  late List<String> errors;
  setUp(() {
    firebase = TestFirebaseAuth();
    auth = AuthenController(auth: firebase);
    errors = [];
    debugSnackOverride = (message, {required success}) {
      if (!success) errors.add(message);
    };
  });
  tearDown(() {
    debugSnackOverride = null;
  });

  test(
    'OTP request waits for codeSent and suppresses repeated requests',
    () async {
      final first = auth.phoneAuthentication('+15555550101');
      expect(auth.isRequestingCode.value, isTrue);
      expect(await auth.phoneAuthentication('+15555550101'), isFalse);
      firebase.codeSentCallback!('verification-1', 42);
      expect(await first, isTrue);
      expect(firebase.smsRequests, 1);
      expect(auth.verificationId.value, 'verification-1');
      expect(auth.isRequestingCode.value, isFalse);
    },
  );
  test('resend asks Firebase for a new OTP using its resend token', () async {
    final first = auth.phoneAuthentication('+15555550101');
    firebase.codeSentCallback!('verification-1', 42);
    await first;
    final second = auth.resendOTP();
    expect(firebase.smsRequests, 2);
    expect(firebase.resendToken, 42);
    firebase.codeSentCallback!('verification-2', 43);
    expect(await second, isTrue);
    expect(auth.verificationId.value, 'verification-2');
  });
  test('late callbacks cannot replace a newer phone verification', () async {
    final first = auth.phoneAuthentication('+15555550101');
    final oldCallback = firebase.codeSentCallback!;
    oldCallback('old-verification', 1);
    await first;
    final second = auth.phoneAuthentication('+15555550102');
    firebase.codeSentCallback!('new-verification', 2);
    await second;
    oldCallback('stale-verification', 1);
    expect(auth.verificationId.value, 'new-verification');
  });

  test('request failure releases the loading state and preserves Firebase error meaning', () async {
    firebase.failCode = 'invalid-app-credential';
    expect(await auth.phoneAuthentication('+15555550101'), isFalse);
    expect(errors.last, 'app_verification_failed');
    expect(auth.isRequestingCode.value, isFalse);
  });
  for (final code in [
    'invalid-verification-code',
    'session-expired',
    'network-request-failed',
    'too-many-requests',
    'user-disabled',
  ]) {
    test(
      'OTP verification surfaces $code without a second generic message',
      () async {
        auth.verificationId.value = 'verification-1';
        firebase.failCode = code;
        expect(await auth.verifyOTP('123456'), isFalse);
        expect(errors, [firebaseAuthErrorKey(code)]);
      },
    );
  }
  test(
    'invalid OTP never reaches Firebase and successful verification signs in',
    () async {
      auth.verificationId.value = 'verification-1';
      expect(await auth.verifyOTP('1234'), isFalse);
      expect(firebase.credentialRequests, 0);
      expect(await auth.verifyOTP('123456'), isTrue);
      expect(auth.isLoggedIn, isTrue);
    },
  );
  test('concurrent token refreshes share one Firebase request', () async {
    final user = TestUser('account-a')..pendingToken = Completer<String?>();
    firebase.user = user;
    final a = auth.refreshTokenIfNeeded(forceRefresh: true);
    final b = auth.refreshTokenIfNeeded(forceRefresh: true);
    user.pendingToken!.complete('fresh-token');
    expect(await Future.wait([a, b]), ['fresh-token', 'fresh-token']);
    expect(user.tokenRequests, 1);
  });
  test('a pending token from a previous account is discarded', () async {
    final user = TestUser('account-a')..pendingToken = Completer<String?>();
    firebase.user = user;
    final pending = auth.refreshTokenIfNeeded();
    firebase.user = TestUser('account-b');
    user.pendingToken!.complete('old-token');
    expect(await pending, '');
    expect(await auth.refreshTokenIfNeeded(), 'account-b-token');
    expect(auth.token.value, 'account-b-token');
  });
  test(
    'failed signOut leaves the actual Firebase session visible for retry',
    () async {
      firebase.user = TestUser('account-a');
      firebase.signOutFails = true;
      await auth.refreshTokenIfNeeded();
      await auth.logout();
      expect(auth.isLoggedIn, isTrue);
      expect(auth.token.value, 'account-a-token');
      expect(errors.last, 'NETWORK_ERROR');
    },
  );
}
