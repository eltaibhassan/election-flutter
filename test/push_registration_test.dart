import 'dart:async';

import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/push_registration.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'auth_integration_test.dart' show TestFirebaseAuth, TestUser;
import 'support/mock_api.dart';

/// FBA-001..FBA-004: push registration is separate from the session, scoped to
/// one session epoch, serialized, and removed before sign-out.
class FakeBackend {
  final calls = <String>[];
  final owners = <String, String>{}; // token -> account (server state)
  String account = 'account-a';
  Object? Function(String method)? fail;
  Completer<void>? holdPut;

  Future<void> put(String token, String type) async {
    calls.add('PUT $type $token');
    final hold = holdPut;
    if (hold != null) await hold.future;
    final error = fail?.call('PUT');
    if (error != null) throw error;
    owners[token] = account;
  }

  Future<void> delete(String token, String type) async {
    calls.add('DELETE $type $token');
    final error = fail?.call('DELETE');
    if (error != null) throw error;
    if (owners[token] == account) owners.remove(token);
  }
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBackend backend;
  late StreamController<String> refreshes;
  late int epoch;
  String? deviceToken;
  Object? tokenError;
  late PushRegistration service;
  late List<String> logs;
  DebugPrintCallback? originalDebugPrint;

  PushRegistration build({List<Duration>? retryDelays, Duration? timeout}) =>
      PushRegistration(
        fetchToken: () async {
          if (tokenError != null) throw tokenError!;
          return deviceToken;
        },
        tokenRefreshes: () => refreshes.stream,
        put: backend.put,
        delete: backend.delete,
        epoch: () => epoch,
        retryDelays: retryDelays ?? const [Duration.zero, Duration.zero],
        requestTimeout: timeout ?? const Duration(milliseconds: 300),
      );

  setUp(() {
    backend = FakeBackend();
    refreshes = StreamController<String>.broadcast();
    epoch = 1;
    deviceToken = 'device-token-1';
    tokenError = null;
    service = build();
    logs = [];
    originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add('$message');
  });
  tearDown(() async {
    service.endSession();
    debugPrint = originalDebugPrint!;
    await refreshes.close();
  });

  void switchAccount(String account) {
    service.endSession();
    epoch++;
    backend.account = account;
  }

  test('initial registration uses the explicit backend type once', () async {
    await service.activate();
    expect(backend.calls, ['PUT fcm_token device-token-1']);
    expect(service.isRegistered, isTrue);
  });

  test(
    'repeated activation and app resume cause no duplicate request',
    () async {
      await service.activate();
      await service.activate(); // session restore / profile reload
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(backend.calls, hasLength(1));
    },
  );

  test(
    'token rotation registers the new identifier and drops the old',
    () async {
      await service.activate();
      refreshes.add('device-token-2');
      await settle();
      expect(backend.calls.sublist(1), [
        'PUT fcm_token device-token-2',
        'DELETE fcm_token device-token-1',
      ]);
      expect(backend.owners, {'device-token-2': 'account-a'});
    },
  );

  test('no identifier (permission denied, no APNs token, no Firebase) '
      'never throws and registers once one appears', () async {
    deviceToken = null;
    await service.activate();
    tokenError = StateError('apns-token-not-set');
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(backend.calls, isEmpty);
    // Permission granted later: the next foreground check registers.
    tokenError = null;
    deviceToken = 'device-token-1';
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(backend.calls, ['PUT fcm_token device-token-1']);
  });

  test('temporary failures are retried a bounded number of times', () async {
    var failures = 2;
    backend.fail = (_) => failures-- > 0 ? ApiException('NETWORK_ERROR') : null;
    await service.activate();
    await settle();
    await settle();
    expect(backend.calls, hasLength(3));
    expect(service.isRegistered, isTrue);
  });

  test('retries stop after the configured attempts (offline)', () async {
    backend.fail = (_) => ApiException('NETWORK_ERROR');
    await service.activate();
    for (var i = 0; i < 6; i++) {
      await settle();
    }
    expect(backend.calls, hasLength(3)); // first try + 2 retries
    expect(service.isRegistered, isFalse);
  });

  test('rejections a retry cannot fix are not retried', () async {
    backend.fail = (_) => ApiException('BAD_REQUEST', status: 400);
    await service.activate();
    await settle();
    backend.fail = (_) => ApiException(
      'app_check_failed',
      status: 401,
      code: 'APP_CHECK_REQUIRED',
    );
    await service.activate();
    await settle();
    expect(backend.calls, hasLength(2));
  });

  test('the server Retry-After is honored before retrying', () async {
    var first = true;
    backend.fail = (_) {
      if (!first) return null;
      first = false;
      return ApiException(
        'RATE_LIMIT',
        status: 429,
        retryAfter: const Duration(milliseconds: 250),
      );
    };
    await service.activate();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(backend.calls, hasLength(1));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(backend.calls, hasLength(2));
    expect(service.isRegistered, isTrue);
  });

  test('a registration still in flight when the account changes is not '
      'counted for the new account, which registers for itself', () async {
    backend.holdPut = Completer<void>();
    final pending = service.activate();
    await settle();
    switchAccount('account-b');
    backend.holdPut!.complete();
    backend.holdPut = null;
    await pending;
    expect(service.isRegistered, isFalse);
    await service.activate();
    expect(backend.calls, hasLength(2));
    expect(backend.owners['device-token-1'], 'account-b');
  });

  test('stale refresh callbacks from a previous session do nothing', () async {
    await service.activate();
    switchAccount('account-b');
    refreshes.add('device-token-2');
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(backend.calls, hasLength(1));
  });

  test('rapid account switching ends with only the latest account', () async {
    for (final account in ['account-b', 'account-c', 'account-d']) {
      unawaited(service.activate());
      switchAccount(account);
    }
    await service.activate();
    await settle();
    expect(backend.owners['device-token-1'], 'account-d');
    expect(service.isRegistered, isTrue);
  });

  group('logout', () {
    test('removes exactly this device\'s identifier', () async {
      await service.activate();
      expect(await service.deactivateForLogout(), isTrue);
      expect(backend.calls.last, 'DELETE fcm_token device-token-1');
      expect(backend.owners, isEmpty);
      expect(service.isActive, isFalse);
    });

    test('waits for an in-flight registration so removal comes last', () async {
      backend.holdPut = Completer<void>();
      unawaited(service.activate());
      await settle();
      final logout = service.deactivateForLogout();
      await settle();
      backend.holdPut!.complete();
      expect(await logout, isTrue);
      expect(backend.calls, [
        'PUT fcm_token device-token-1',
        'DELETE fcm_token device-token-1',
      ]);
      expect(backend.owners, isEmpty);
    });

    test('a failed removal is reported and never throws', () async {
      await service.activate();
      backend.fail = (m) =>
          m == 'DELETE' ? ApiException('INTERNAL_ERROR', status: 500) : null;
      expect(await service.deactivateForLogout(), isFalse);
      expect(backend.owners['device-token-1'], 'account-a');
    });

    test('offline removal gives up within the timeout', () async {
      final hung = Completer<void>();
      final offline = PushRegistration(
        fetchToken: () async => deviceToken,
        tokenRefreshes: () => refreshes.stream,
        put: backend.put,
        delete: (_, _) => hung.future,
        epoch: () => epoch,
        requestTimeout: const Duration(milliseconds: 50),
      );
      await offline.activate();
      final watch = Stopwatch()..start();
      expect(await offline.deactivateForLogout(), isFalse);
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('token refresh during and after logout cannot re-register', () async {
      await service.activate();
      final logout = service.deactivateForLogout();
      refreshes.add('device-token-2');
      await logout;
      refreshes.add('device-token-3');
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(backend.calls.where((c) => c.startsWith('PUT')), hasLength(1));
      expect(backend.owners, isEmpty);
    });

    test('repeated logout requests are harmless', () async {
      await service.activate();
      expect(await service.deactivateForLogout(), isTrue);
      expect(await service.deactivateForLogout(), isTrue);
      expect(backend.owners, isEmpty);
    });

    test('never logs push identifiers', () async {
      backend.fail = (_) => ApiException('NETWORK_ERROR');
      await service.activate();
      await service.deactivateForLogout();
      refreshes.add('device-token-2');
      await settle();
      expect(logs, isNotEmpty);
      expect(logs.join('\n'), isNot(contains('device-token')));
    });
  });

  test('wire contract with the backend: PUT/DELETE /api/appapi/device/ '
      'with the identifier only in the JSON body', () async {
    Get.testMode = true;
    Get.put<AuthenController>(MockAuth());
    final adapter = MockApiAdapter((_) => ok({'registered': true}));
    Api.dioClient.httpClientAdapter = adapter;
    final wired = PushRegistration(
      fetchToken: () async => 'device-token-1',
      tokenRefreshes: () => refreshes.stream,
      epoch: () => SessionEpoch.value,
    );
    try {
      await wired.activate();
      adapter.respond = (_) => ok({'removed': true});
      expect(await wired.deactivateForLogout(), isTrue);
      expect(adapter.requests.map((r) => r.method), ['PUT', 'DELETE']);
      for (final r in adapter.requests) {
        expect(r.path, Paths.device);
        expect(r.data, {
          'token': 'device-token-1',
          'type': 'fcm_token',
          if (r.method == 'PUT') 'pushVersion': 1,
        });
        expect(r.queryParameters, isEmpty);
        expect(r.uri.toString(), isNot(contains('device-token')));
        expect(r.headers['Authorization'], 'Bearer test-id-token');
      }
    } finally {
      wired.endSession();
      Get.reset();
    }
  });

  group('AuthenController.logout ordering', () {
    late TestFirebaseAuth firebase;
    late AuthenController auth;
    late List<String> order;

    setUp(() {
      firebase = OrderedFirebaseAuth(() => order.add('signOut'));
      auth = AuthenController(auth: firebase);
      order = [];
      debugSnackOverride = (_, {required success}) {};
      PushRegistration.instance = PushRegistration(
        fetchToken: () async => 'device-token-1',
        tokenRefreshes: () => const Stream<String>.empty(),
        put: (token, type) async => order.add('PUT'),
        delete: (token, type) async {
          // The ID token must still be available for the DELETE.
          order.add(
            firebase.currentUser == null ? 'DELETE-signed-out' : 'DELETE',
          );
        },
        epoch: () => SessionEpoch.value,
      );
    });
    tearDown(() {
      debugSnackOverride = null;
      PushRegistration.instance = PushRegistration();
    });

    test('deregisters before sign-out; a failed sign-out restores '
        'registration for the still-active session', () async {
      firebase.user = TestUser('account-a');
      firebase.signOutFails = true;
      await PushRegistration.instance.activate();
      await auth.logout();
      await settle();
      expect(order, ['PUT', 'DELETE', 'signOut', 'PUT']);
      expect(auth.isLoggedIn, isTrue);
    });

    test('logout proceeds even when deregistration fails', () async {
      firebase.user = TestUser('account-a');
      firebase.signOutFails = true; // stops before navigation in tests
      PushRegistration.instance = PushRegistration(
        fetchToken: () async => 'device-token-1',
        tokenRefreshes: () => const Stream<String>.empty(),
        put: (token, type) async {},
        delete: (token, type) async => throw ApiException('NETWORK_ERROR'),
        epoch: () => SessionEpoch.value,
      );
      await auth.logout();
      expect(order, ['signOut']); // sign-out was still attempted
    });
  });
}

class OrderedFirebaseAuth extends TestFirebaseAuth {
  OrderedFirebaseAuth(this.onSignOut);
  final void Function() onSignOut;
  @override
  Future<void> signOut() {
    onSignOut();
    return super.signOut();
  }
}
