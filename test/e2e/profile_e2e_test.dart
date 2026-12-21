// INTIKHAB-PROFILE-UPDATE-FIX-01 end-to-end: the real UserController and the
// real Dio client talk over HTTP to the real backend route handlers, backed by
// a temporary MongoDB and a temporary storage folder.
//
// Started by election-backend/tests/e2e/profile-e2e.test.ts, which provides:
//   E2E_BASE_URL  (also passed as --dart-define=BASE_URL=...)
//   E2E_TOKEN     identity token of the voter (test-only mock verifier)
//   E2E_PHASE     1 or 2
// Without them every test here is skipped, so a normal `flutter test` is
// unaffected.
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/media_url.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide FormData, MultipartFile, Response;
import 'package:image_picker/image_picker.dart' show XFile;

final _env = Platform.environment;
final _baseUrl = _env['E2E_BASE_URL'];
final _token = _env['E2E_TOKEN'] ?? '';
final _phase = _env['E2E_PHASE'] ?? '';

class _TokenAuth extends AuthenController {
  @override
  void onReady() {}
  @override
  bool get isLoggedIn => true;
  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async =>
      _token;
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this._file);
  final File _file;
  @override
  String get name => _file.uri.pathSegments.last;
  @override
  Uri get uri => _file.uri;
  @override
  XFile get xFile => XFile(_file.path);
  @override
  int? lengthSync() => _file.lengthSync();
  @override
  Future<int?> length() async => _file.length();
  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();
  @override
  Stream<Uint8List> readAsByteStream() => _file.openRead().cast<Uint8List>();
}

// 1x1 PNG.
final _png = Uint8List.fromList(
  Uri.parse(
    'data:;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ).data!.contentAsBytes(),
);
final _pdf = Uint8List.fromList(
  '%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n'.codeUnits,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final enabled = _baseUrl != null && _token.isNotEmpty;
  final skip = enabled ? null : 'needs the backend started by the vitest E2E';

  late List<({String text, bool success})> snacks;
  late Directory tmp;
  final plain = Dio(BaseOptions(validateStatus: (_) => true));

  setUpAll(() => HttpOverrides.global = null); // real sockets, not the 400 stub
  setUp(() async {
    Get.testMode = true;
    Get.put<AuthenController>(_TokenAuth());
    // Safety: never send a single request unless the app is really pointed at
    // the local test server (e.g. Env.baseUrl could be hard-coded elsewhere).
    if (enabled) {
      final actual = Api.dioClient.options.baseUrl;
      if (actual != _baseUrl || !actual.startsWith('http://127.0.0.1:')) {
        throw StateError(
          'E2E aborted: the app targets $actual, not the test server $_baseUrl',
        );
      }
    }
    snacks = [];
    debugSnackOverride = (text, {required success}) =>
        snacks.add((text: text, success: success));
    tmp = await Directory.systemTemp.createTemp('profile-e2e-');
  });
  tearDown(() async {
    Get.reset();
    debugSnackOverride = null;
    await tmp.delete(recursive: true);
  });

  /// A fresh login: new session, new controller, profile read from the server.
  Future<UserController> login() async {
    SessionEpoch.bump();
    Get.delete<UserController>(force: true);
    final user = Get.put(UserController());
    await user.getUserProfile(force: true);
    await user.loadInitialData();
    return user;
  }

  Future<Response<List<int>>> fetch(String url, {bool auth = false}) =>
      plain.get<List<int>>(
        resolveMediaUrl(url),
        options: Options(
          responseType: ResponseType.bytes,
          headers: auth ? {'Authorization': 'Bearer $_token'} : null,
        ),
      );

  test('backend is the isolated test server', () {
    expect(Api.dioClient.options.baseUrl, _baseUrl);
    expect(Api.dioClient.options.baseUrl, startsWith('http://127.0.0.1:'));
  }, skip: skip);

  test(
    'phase 1: web data is visible, the app edits and replaces everything, '
    'and it is all there after logout and login',
    () async {
      var user = await login();
      // Written on the web (rich text), uploaded by staff.
      expect(user.userInfo.value?.id, isNotEmpty);
      expect(user.bioController.text, 'Written on the web');
      expect(user.avatarUrl.value, contains('/api/storage/photos/'));
      final webPhoto = user.avatarUrl.value;
      final shownPhoto = await fetch(webPhoto);
      expect(
        shownPhoto.statusCode,
        200,
        reason: 'media renders from $webPhoto',
      );
      expect(shownPhoto.headers.value('content-type'), contains('image'));

      // Edit everything in the app.
      final photoFile = File('${tmp.path}/me.png')..writeAsBytesSync(_png);
      final cvFile = File('${tmp.path}/cv.pdf')..writeAsBytesSync(_pdf);
      user.bioController.text = 'Edited in the app';
      user.avatarFile.value = photoFile;
      user.cvFile.value = _PickedFile(cvFile);
      await user.updateUserProfile();
      expect(snacks.where((s) => !s.success), isEmpty, reason: '$snacks');
      expect(snacks.last.success, isTrue);
      expect(user.isSaving.value, isFalse);
      expect(user.avatarUrl.value, isNot(webPhoto));

      // Logout (state wiped), login again: everything comes from the server.
      user.resetSession();
      expect(user.bioController.text, isEmpty);
      user = await login();
      expect(user.bioController.text, 'Edited in the app');
      expect(user.avatarUrl.value, contains('/api/storage/photos/'));
      expect(user.avatarUrl.value, isNot(webPhoto));
      expect(user.cvUrl.value, endsWith('.pdf'));

      final photo = await fetch(user.avatarUrl.value);
      expect(photo.statusCode, 200);
      expect(photo.data!.sublist(0, 4), 'RIFF'.codeUnits); // stored as WebP
      final cvOwner = await fetch(user.cvUrl.value, auth: true);
      expect(cvOwner.statusCode, 200);
      expect(String.fromCharCodes(cvOwner.data!.take(5)), '%PDF-');
      expect(
        (await fetch(user.cvUrl.value)).statusCode,
        401,
        reason: 'CV is private',
      );
    },
    skip: enabled && _phase == '1' ? null : 'phase 1 only',
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test(
    'phase 2: values changed on the web are read, then the app removes the '
    'photograph and the CV and keeps the biography',
    () async {
      var user = await login();
      expect(user.bioController.text, 'Set by dashboard staff');
      expect(user.avatarUrl.value, isNotEmpty);
      expect(user.cvUrl.value, endsWith('.pdf'));

      user.removeAvatar();
      user.removeCv();
      await user.updateUserProfile();
      expect(snacks.last.success, isTrue, reason: '$snacks');

      user = await login();
      expect(user.avatarUrl.value, isEmpty);
      expect(user.cvUrl.value, isEmpty);
      expect(user.bioController.text, 'Set by dashboard staff');

      // Saving again without changes is a quiet no-op.
      final before = snacks.length;
      await user.updateUserProfile();
      expect(snacks.length, before + 1);
      expect(snacks.last.success, isTrue);
    },
    skip: enabled && _phase == '2' ? null : 'phase 2 only',
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
