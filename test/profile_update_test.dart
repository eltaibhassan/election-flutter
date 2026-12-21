// INTIKHAB-PROFILE-UPDATE-FIX-01: biography, photograph and CV save flow.
//
// The real UserController and Api client run against a stateful fake of the
// backend contract (PATCH /voters, POST /storage, GET /user). No network.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/models/voters.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:get/get.dart' hide FormData, MultipartFile;

import 'support/mock_api.dart';

/// A picked file backed by a real temporary file.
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

/// Minimal model of the backend: stores the profile exactly as the routes do.
class _FakeBackend {
  _FakeBackend({Map<String, dynamic>? profile})
    : profile = {'_id': 'member', 'fullName': 'Member', ...?profile};

  final Map<String, dynamic> profile;
  final patches = <Map<String, dynamic>>[];
  final uploads = <({String directory, String filename})>[];
  int userReads = 0;
  int uploadSeq = 0;

  /// Next responses to force: PATCH status / upload status / user status.
  int? failPatchWith;
  int? failUploadWith;
  int? failUserWith;
  Completer<void>? patchGate;

  FutureOr<ResponseBody> handle(RequestOptions r) async {
    if (r.method == 'GET' && r.path == Paths.user) {
      userReads++;
      if (failUserWith != null) {
        return denied(failUserWith!, 'RATE_LIMIT', 'Too many requests');
      }
      return ok(Map<String, dynamic>.of(profile));
    }
    if (r.method == 'POST' && r.path == Paths.storage) {
      if (failUploadWith != null) {
        return denied(failUploadWith!, 'UNSUPPORTED_MEDIA_TYPE', 'unsupported');
      }
      final form = r.data as FormData;
      final directory = form.fields
          .where((f) => f.key == 'directory')
          .map((f) => f.value)
          .followedBy(const [''])
          .first;
      final file = form.files.single.value;
      uploads.add((directory: directory, filename: file.filename ?? ''));
      uploadSeq++;
      final base = directory.isEmpty ? '' : '$directory/';
      return jsonResponse({
        'ok': true,
        'fileUrl': '/api/storage/$base$uploadSeq-${file.filename}',
      });
    }
    if (r.method == 'PATCH' && r.path == Paths.voters) {
      await patchGate?.future;
      if (failPatchWith != null) {
        return denied(failPatchWith!, 'FORBIDDEN', 'Forbidden');
      }
      final body = Map<String, dynamic>.from(r.data as Map);
      patches.add(body);
      // The backend $set-s exactly the profile keys it receives.
      for (final key in ['photoURL', 'cv', 'bio']) {
        if (body.containsKey(key)) {
          if (key == 'bio' && body[key] == '') {
            profile[key] = '';
          } else {
            profile[key] = body[key];
          }
        }
      }
      return ok({'_id': body['_id']});
    }
    throw StateError('unexpected request ${r.method} ${r.path}');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockApiAdapter adapter;
  late _FakeBackend backend;
  late Directory tmp;
  late List<({String text, bool success})> snacks;

  Future<UserController> openProfile([Map<String, dynamic>? profile]) async {
    backend = _FakeBackend(profile: profile);
    adapter.respond = backend.handle;
    final user = Get.put(UserController());
    await user.getUserProfile();
    await user.loadInitialData();
    return user;
  }

  Future<File> tempFile(String name, List<int> bytes) async {
    final f = File('${tmp.path}/$name');
    await f.writeAsBytes(bytes);
    return f;
  }

  setUp(() async {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    snacks = [];
    debugSnackOverride = (text, {required success}) =>
        snacks.add((text: text, success: success));
    adapter = MockApiAdapter((_) => ok([]));
    Api.dioClient.httpClientAdapter = adapter;
    tmp = await Directory.systemTemp.createTemp('profile-test-');
  });
  tearDown(() async {
    SessionEpoch.bump();
    Get.reset();
    debugSnackOverride = null;
    await tmp.delete(recursive: true);
  });

  group('what is sent', () {
    test('a biography-only edit sends only the biography', () async {
      final user = await openProfile({
        'bio': 'Old biography text',
        'photoURL': '/api/storage/photos/p.webp',
        'cv': '/api/storage/c.pdf',
      });
      user.bioController.text = '  A new biography  ';
      await user.updateUserProfile();

      expect(backend.patches, [
        {'_id': 'member', 'bio': 'A new biography'},
      ]);
      // Photograph and CV are untouched on the server and in the editor.
      expect(backend.profile['photoURL'], '/api/storage/photos/p.webp');
      expect(backend.profile['cv'], '/api/storage/c.pdf');
      expect(user.avatarUrl.value, '/api/storage/photos/p.webp');
      expect(user.cvUrl.value, '/api/storage/c.pdf');
      expect(snacks.last, (
        text: 'profile_updated_successfully'.tr,
        success: true,
      ));
    });

    test('saving without any change makes no write request', () async {
      final user = await openProfile({
        'bio': 'Existing biography',
        'cv': '/api/storage/c.pdf',
      });
      final reads = backend.userReads;
      await user.updateUserProfile();
      expect(backend.patches, isEmpty);
      expect(backend.uploads, isEmpty);
      expect(backend.userReads, reads);
      expect(user.isSaving.value, isFalse);
    });

    test(
      'a voter without a biography does not save the placeholder text',
      () async {
        // The backend omits `bio`; the model shows a placeholder for display.
        final user = await openProfile({});
        expect(user.userInfo.value!.bio, kNoBioPlaceholder);
        expect(user.bioController.text, isEmpty);

        final photo = await tempFile('me.png', [1, 2, 3]);
        user.avatarFile.value = photo;
        await user.updateUserProfile();

        expect(backend.patches, hasLength(1));
        expect(backend.patches.single.containsKey('bio'), isFalse);
        expect(backend.profile.containsKey('bio'), isFalse);
      },
    );
  });

  group('biography written on the web', () {
    test(
      'is shown as plain text and not re-saved by an unrelated edit',
      () async {
        final longHtml = '<p>${'Long web biography. ' * 20}</p>';
        final user = await openProfile({'bio': longHtml});
        final plain = 'Long web biography. ' * 20;
        expect(user.bioController.text, plain.trim());
        // Longer than the app's 140-character rule, but untouched: no error.
        expect(user.validateBio(user.bioController.text), isNull);

        user.avatarFile.value = await tempFile('me.png', [1]);
        await user.updateUserProfile();
        expect(backend.patches.single.keys, containsAll(['_id', 'photoURL']));
        expect(backend.patches.single.containsKey('bio'), isFalse);
        expect(
          backend.profile['bio'],
          longHtml,
          reason: 'server copy untouched',
        );
      },
    );

    test(
      'editing it saves plain text and the long text is then validated',
      () async {
        final user = await openProfile({'bio': '<p>Short web bio here</p>'});
        user.bioController.text = 'x' * 141;
        expect(user.validateBio(user.bioController.text), isNotNull);
        user.bioController.text = 'Edited from the app';
        await user.updateUserProfile();
        expect(backend.patches.single, {
          '_id': 'member',
          'bio': 'Edited from the app',
        });
      },
    );
  });

  group('photograph', () {
    test('a new photograph is uploaded to photos/ then referenced', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      user.avatarFile.value = await tempFile('me.png', [1, 2, 3]);
      await user.updateUserProfile();

      expect(backend.uploads.single.directory, 'photos');
      expect(backend.patches.single, {
        '_id': 'member',
        'photoURL': '/api/storage/photos/1-me.png',
      });
      expect(user.avatarFile.value, isNull);
      expect(user.avatarUrl.value, '/api/storage/photos/1-me.png');
      expect(user.userInfo.value!.photoURL, '/api/storage/photos/1-me.png');
      expect(backend.profile['bio'], 'Existing biography');
    });

    test('removing the photograph is saved as an empty photoURL', () async {
      final user = await openProfile({
        'bio': 'Existing biography',
        'photoURL': '/api/storage/photos/p.webp',
      });
      user.removeAvatar();
      await user.updateUserProfile();

      expect(backend.patches.single, {'_id': 'member', 'photoURL': ''});
      expect(backend.profile['photoURL'], '');
      expect(user.userInfo.value!.photoURL, '');
    });

    test(
      'removed photograph stays removed after reopening the screen',
      () async {
        final user = await openProfile({
          'photoURL': '/api/storage/photos/p.webp',
        });
        user.removeAvatar();
        await user.updateUserProfile();
        await user.loadInitialData();
        expect(user.avatarUrl.value, isEmpty);
      },
    );
  });

  group('CV', () {
    test(
      'a new CV is uploaded privately then referenced; the rest is kept',
      () async {
        final user = await openProfile({
          'bio': 'Existing biography',
          'photoURL': '/api/storage/photos/p.webp',
        });
        user.cvFile.value = _PickedFile(
          await tempFile('cv.pdf', [37, 80, 68, 70]),
        );
        await user.updateUserProfile();

        expect(backend.uploads.single.directory, '');
        expect(backend.patches.single, {
          '_id': 'member',
          'cv': '/api/storage/1-cv.pdf',
        });
        expect(user.cvFile.value, isNull);
        expect(user.cvUrl.value, '/api/storage/1-cv.pdf');
        expect(backend.profile['photoURL'], '/api/storage/photos/p.webp');
      },
    );

    test('replacing the CV points at the new file only', () async {
      final user = await openProfile({'cv': '/api/storage/old.pdf'});
      user.cvFile.value = _PickedFile(await tempFile('new.pdf', [1]));
      user.cvUrl.value = ''; // what pickCvFile does
      await user.updateUserProfile();
      expect(backend.patches.single['cv'], '/api/storage/1-new.pdf');
    });

    test(
      'removing the CV is saved as an empty cv and survives a reload',
      () async {
        final user = await openProfile({'cv': '/api/storage/old.pdf'});
        user.removeCv();
        await user.updateUserProfile();
        expect(backend.patches.single, {'_id': 'member', 'cv': ''});
        await user.loadInitialData();
        expect(user.cvUrl.value, isEmpty);
      },
    );

    test('a picked file without a readable path is refused, never saved as a removal', () async {
      final user = await openProfile({'cv': '/api/storage/old.pdf'});
      user.cvFile.value = _NoPathFile();
      await user.updateUserProfile();
      expect(backend.patches, isEmpty);
      expect(snacks.last.success, isFalse);
    });
  });

  group('validation', () {
    test(
      'biography length rule: optional, otherwise 10 to 140 characters',
      () async {
        final user = await openProfile({});
        expect(user.validateBio(''), isNull);
        expect(user.validateBio('   '), isNull);
        expect(user.validateBio(null), isNull);
        expect(user.validateBio('short'), isNotNull);
        expect(user.validateBio('a' * 10), isNull);
        expect(user.validateBio('a' * 140), isNull);
        expect(user.validateBio('a' * 141), isNotNull);
      },
    );

    test('an invalid biography is not sent and nothing is uploaded', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      user.avatarFile.value = await tempFile('me.png', [1]);
      user.bioController.text = 'too short';
      await user.updateUserProfile();
      expect(backend.patches, isEmpty);
      expect(backend.uploads, isEmpty);
      expect(snacks.single.success, isFalse);
      expect(user.isSaving.value, isFalse);
    });

    test('clearing the biography is allowed and saved', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      user.bioController.clear();
      await user.updateUserProfile();
      expect(backend.patches.single, {'_id': 'member', 'bio': ''});
      expect(backend.profile['bio'], '');
    });
  });

  group('loading, success, errors and duplicate submissions', () {
    test('isSaving covers the whole save and is reset afterwards', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      backend.patchGate = Completer<void>();
      user.bioController.text = 'Another biography';
      final saving = user.updateUserProfile();
      await Future<void>.delayed(Duration.zero);
      expect(user.isSaving.value, isTrue);
      backend.patchGate!.complete();
      await saving;
      expect(user.isSaving.value, isFalse);
    });

    test('repeated taps while saving send one request', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      backend.patchGate = Completer<void>();
      user.bioController.text = 'Another biography';
      final first = user.updateUserProfile();
      await Future<void>.delayed(Duration.zero);
      final second = user.updateUserProfile();
      final third = user.updateUserProfile();
      backend.patchGate!.complete();
      await Future.wait([first, second, third]);
      expect(backend.patches, hasLength(1));
      expect(snacks.where((s) => s.success), hasLength(1));
    });

    test(
      'a denied save reports the error, keeps the edits and re-enables saving',
      () async {
        final user = await openProfile({'bio': 'Existing biography'});
        backend.failPatchWith = 403;
        user.bioController.text = 'Another biography';
        user.avatarFile.value = await tempFile('me.png', [1]);
        await user.updateUserProfile();

        expect(user.isSaving.value, isFalse);
        expect(snacks.last.success, isFalse);
        expect(snacks.where((s) => s.success), isEmpty);
        expect(user.bioController.text, 'Another biography');
        expect(user.avatarFile.value, isNotNull);
        expect(user.userInfo.value!.bio, 'Existing biography');

        backend.failPatchWith = null;
        await user.updateUserProfile();
        expect(backend.patches, hasLength(1));
        expect(snacks.last.success, isTrue);
      },
    );

    test(
      'a retry after a failed save does not upload the same files again',
      () async {
        final user = await openProfile({});
        user.avatarFile.value = await tempFile('me.png', [1]);
        user.cvFile.value = _PickedFile(await tempFile('cv.pdf', [1]));
        backend.failPatchWith = 500;
        await user.updateUserProfile();
        expect(backend.uploads, hasLength(2));

        backend.failPatchWith = null;
        await user.updateUserProfile();
        expect(backend.uploads, hasLength(2));
        expect(backend.patches.single, {
          '_id': 'member',
          'photoURL': '/api/storage/photos/1-me.png',
          'cv': '/api/storage/2-cv.pdf',
        });
      },
    );

    test('a different file picked after a failure is uploaded', () async {
      final user = await openProfile({});
      user.avatarFile.value = await tempFile('a.png', [1]);
      backend.failPatchWith = 500;
      await user.updateUserProfile();
      backend.failPatchWith = null;
      user.avatarFile.value = await tempFile('b.png', [2]);
      await user.updateUserProfile();
      expect(backend.uploads, hasLength(2));
      expect(backend.patches.single['photoURL'], '/api/storage/photos/2-b.png');
    });

    test('a rejected upload shows the error and writes nothing', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      backend.failUploadWith = 415;
      user.cvFile.value = _PickedFile(await tempFile('cv.pdf', [1]));
      user.bioController.text = 'Another biography';
      await user.updateUserProfile();
      expect(backend.patches, isEmpty);
      expect(snacks.last.success, isFalse);
      expect(user.isSaving.value, isFalse);
      expect(user.cvFile.value, isNotNull);
    });
  });

  group('persistence', () {
    test('saved values survive a failed confirmation reload', () async {
      final user = await openProfile({'bio': 'Existing biography'});
      user.bioController.text = 'Another biography';
      backend.failUserWith = 429; // profile budget exhausted right after saving
      await user.updateUserProfile();

      expect(snacks.last.success, isTrue);
      expect(user.userInfo.value!.bio, 'Another biography');
      // Reopening the screen must show the saved text, not the old one.
      await user.loadInitialData();
      expect(user.bioController.text, 'Another biography');
    });

    test(
      'a fresh controller (app restart) reads back all saved values',
      () async {
        final user = await openProfile({});
        user.bioController.text = 'Persisted biography';
        user.avatarFile.value = await tempFile('me.png', [1]);
        user.cvFile.value = _PickedFile(await tempFile('cv.pdf', [1]));
        await user.updateUserProfile();

        Get.delete<UserController>(force: true);
        adapter.respond = backend.handle;
        final restarted = Get.put(UserController());
        await restarted.getUserProfile(force: true);
        await restarted.loadInitialData();
        expect(restarted.bioController.text, 'Persisted biography');
        expect(restarted.avatarUrl.value, '/api/storage/photos/1-me.png');
        expect(restarted.cvUrl.value, '/api/storage/2-cv.pdf');
      },
    );

    test(
      'unsaved picks are discarded when the screen is opened again',
      () async {
        final user = await openProfile({
          'bio': 'Existing biography',
          'photoURL': '/api/storage/photos/p.webp',
        });
        user.avatarFile.value = await tempFile('me.png', [1]);
        user.bioController.text = 'unsaved typing';
        await user.loadInitialData();
        expect(user.avatarFile.value, isNull);
        expect(user.cvFile.value, isNull);
        expect(user.bioController.text, 'Existing biography');
        expect(user.avatarUrl.value, '/api/storage/photos/p.webp');
      },
    );

    test('the session reset clears every profile field', () async {
      final user = await openProfile({
        'bio': 'Existing biography',
        'photoURL': '/api/storage/photos/p.webp',
        'cv': '/api/storage/c.pdf',
      });
      user.resetSession();
      expect(user.bioController.text, isEmpty);
      expect(user.avatarUrl.value, isEmpty);
      expect(user.cvUrl.value, isEmpty);
      expect(user.userInfo.value, isNull);
    });
  });

  group('model', () {
    test('copyWith keeps nominatedBy and secondedBy when not replaced', () {
      final voter = VotersModel.fromJson({
        '_id': 'a',
        'nominatedBy': {'_id': 'n', 'fullName': 'Nominator'},
        'secondedBy': {'_id': 's', 'fullName': 'Seconder'},
      });
      final copy = voter.copyWith(bio: 'x');
      expect(copy.nominatedBy?.fullName, 'Nominator');
      expect(copy.secondedBy?.fullName, 'Seconder');
      expect(copy.bio, 'x');
    });
  });
}

/// A pick that has no local path (cannot be uploaded).
final class _NoPathFile extends PlatformFile {
  @override
  String get name => 'cv.pdf';
  @override
  Uri get uri => Uri.parse('content://provider/cv');
  @override
  XFile get xFile => XFile('x');
  @override
  int? lengthSync() => 1;
  @override
  Future<int?> length() async => 1;
  @override
  Future<Uint8List> readAsBytes() async => Uint8List(0);
  @override
  Stream<Uint8List> readAsByteStream() => const Stream.empty();
}
