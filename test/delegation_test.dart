import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/api_error.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/delegation.dart';
import 'package:election/models/election_setting.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/screens/delegations/delegation_sheet.dart';
import 'package:election/screens/delegations/vote_identity_selector.dart';
import 'package:election/utils/constants/stage.dart';
import 'package:election/utils/function/delegation_validation.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/stage_attendance_guard.dart';
// GetMaterialApp's shell requires Flutter Material, not material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

class _FakeTheme extends ThemeSettingController {
  @override
  Future<void> initSetting() async {} // no GetStorage / path_provider in tests
}

class _FakeAuth extends AuthenController {
  @override
  void onReady() {}
  @override
  bool get isLoggedIn => true;
  @override
  Future<String> refreshTokenIfNeeded({bool forceRefresh = false}) async =>
      'token';
}

typedef _Handler = FutureOr<ResponseBody> Function(RequestOptions options);

class _Adapter implements HttpClientAdapter {
  final routes = <String, _Handler>{};
  final calls = <String>[];
  final bodies = <String, List<Object?>>{};
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    calls.add(key);
    (bodies[key] ??= []).add(options.data);
    final handler = routes[key];
    if (handler == null) throw StateError('unexpected request $key');
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, dynamic> _ok(Object? data) => {
  'ok': true,
  'data': data,
  'error': null,
  'meta': null,
};

Map<String, dynamic> _err(String code, String message) => {
  'ok': false,
  'data': null,
  'error': {'code': code, 'message': message},
  'meta': null,
};

Map<String, dynamic> _delegations({
  List<Map<String, dynamic>> mine = const [],
  List<Map<String, dynamic>> assigned = const [],
  bool canRequest = false,
  bool proxyCanActNow = false,
}) => {
  'asPrincipal': mine,
  'asProxy': assigned,
  'settings': {
    'enabled': true,
    'startDate': 1,
    'maxPerVoter': 2,
    'configured': true,
    'open': true,
  },
  'access': {
    'canRequest': canRequest,
    'reason': canRequest ? null : 'PrincipalPresent',
    'proxyCanActNow': proxyCanActNow,
    'checkedAt': 1,
  },
  'serverTime': 1,
};

Map<String, dynamic> _mine(String status, {String reason = ''}) => {
  '_id': 'd-$status',
  'status': status,
  'createdAt': '2026-12-20T10:00:00.000Z',
  'rejectionReason': status == 'rejected' ? reason : '',
  'revocationReason': status == 'revoked' ? reason : '',
  'documentUrl': '/api/storage/delegations/x.webp',
  'proxy': {'_id': 'p1', 'fullName': 'Proxy Person', 'phone': '+97455123456'},
};

Map<String, dynamic> _assigned(String id, String name) => {
  '_id': id,
  'status': 'approved',
  'availability': {'usable': true, 'reason': null},
  'principal': {'_id': 'pr-$id', 'fullName': name},
};

// 1x1 transparent PNG
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

/// Mirrors `main.dart`: GetMaterialApp is built on Flutter's Material, the app
/// widgets on `material_ui`, so the builder provides material_ui's theme,
/// localizations and ScaffoldMessenger.
Widget _app(Widget child, {Locale locale = const Locale('en', 'US')}) =>
    GetMaterialApp(
      translations: LocaleString(),
      locale: locale,
      supportedLocales: const [Locale('ar', 'SD'), Locale('en', 'US')],
      localizationsDelegates: const [
        mui.GlobalMaterialLocalizations.delegate,
        flutter_l10n.GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        // ignore: deprecated_member_use
        flutter_l10n.GlobalMaterialLocalizations.delegate,
        // ignore: deprecated_member_use
        flutter_l10n.GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, page) => mui.Theme(
        data: mui.ThemeData(),
        child: Localizations.override(
          context: context,
          delegates: const [mui.GlobalMaterialLocalizations.delegate],
          child: Directionality(
            textDirection: locale.languageCode == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: mui.ScaffoldMessenger(child: page!),
          ),
        ),
      ),
      home: mui.Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Adapter adapter;
  late List<String> snacks;
  late Directory tmp;

  setUp(() {
    Get.reset();
    snacks = [];
    debugSnackOverride = (desc, {required bool success}) =>
        snacks.add('${success ? 'ok' : 'err'}:$desc');
    adapter = _Adapter();
    Api.dioClient.httpClientAdapter = adapter;
    Get.put<AuthenController>(_FakeAuth());
    Get.put<ThemeSettingController>(_FakeTheme());
    Get.put(UserController());
    Get.put(ElectionSettingController());
    Get.put(VoterController());
    Get.put(DelegationController());
    tmp = Directory.systemTemp.createTempSync('delegation_test');
  });

  tearDown(() {
    debugSnackOverride = null;
    Get.reset();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  XFile image([String name = 'doc.png', Uint8List? bytes]) {
    final f = File('${tmp.path}/$name')..writeAsBytesSync(bytes ?? _png);
    return XFile(f.path);
  }

  group('models', () {
    test(
      'election settings without delegation fields read as disabled / 0 / 0',
      () {
        final s = ElectionSettingModel.fromJson({'_id': 'e1', 'stages': []});
        expect(s.enableDelegation, isFalse);
        expect(s.delegationStartDate, 0);
        expect(s.maxDelegationsPerVoter, 0);
        expect(s.delegation.enabled, isFalse);
        expect(s.delegation.access.canRequest, isFalse);
        expect(s.delegation.access.proxyCanActNow, isFalse);
      },
    );

    test(
      'election settings keep the three stored values and the server snapshot',
      () {
        final json = {
          '_id': 'e1',
          'stages': [],
          'enableDelegation': true,
          'delegationStartDate': 1800000000000,
          'maxDelegationsPerVoter': 3,
          'delegation': {
            'enabled': true,
            'startDate': 1800000000000,
            'maxPerVoter': 3,
            'configured': true,
            'open': true,
            'access': {
              'canRequest': true,
              'reason': null,
              'proxyCanActNow': false,
              'checkedAt': 5,
            },
          },
        };
        final s = ElectionSettingModel.fromJson(json);
        expect(s.enableDelegation, isTrue);
        expect(s.delegationStartDate, 1800000000000);
        expect(s.maxDelegationsPerVoter, 3);
        expect(s.delegation.open, isTrue);
        expect(s.delegation.access.canRequest, isTrue);
        final back = s.toJson();
        expect(back['enableDelegation'], true);
        expect(back['delegationStartDate'], 1800000000000);
        expect(back['maxDelegationsPerVoter'], 3);
        // unconfigured stays 0 (not "unlimited")
        final blank = ElectionSettingModel.fromJson({
          '_id': 'e',
          'stages': [],
          'enableDelegation': true,
        });
        expect(blank.maxDelegationsPerVoter, 0);
        expect(blank.toJson()['maxDelegationsPerVoter'], 0);
      },
    );

    test('every status parses; unknown values fall back to pending', () {
      for (final s in DelegationStatus.values) {
        expect(delegationStatusFromJson(s.name), s);
      }
      expect(delegationStatusFromJson('weird'), DelegationStatus.pending);
      expect(delegationStatusFromJson(null), DelegationStatus.pending);
    });

    test('the delegations response exposes only what the proxy may see', () {
      final r = MyDelegationsResponse.fromJson(
        _delegations(
          mine: [_mine('rejected', reason: 'Blurry')],
          assigned: [_assigned('dA', 'Alice')],
          proxyCanActNow: true,
        ),
      );
      expect(r.latest!.status, DelegationStatus.rejected);
      expect(r.latest!.rejectionReason, 'Blurry');
      expect(r.latest!.proxy!.fullName, 'Proxy Person');
      expect(r.asProxy.single.principalName, 'Alice');
      expect(r.snapshot.access.proxyCanActNow, isTrue);
    });
  });

  group('validation', () {
    test('phone', () {
      for (final ok in [
        '+97455123456',
        '55123456',
        '٥٥١٢٣٤٥٦',
        '0097455123456',
      ]) {
        expect(isPlausibleDelegationPhone(ok), isTrue, reason: ok);
      }
      for (final bad in ['', 'abc', '12', '+', 'phone: 5512345', '1' * 20]) {
        expect(isPlausibleDelegationPhone(bad), isFalse, reason: bad);
      }
      expect(delegationPhoneError(''), 'delegation_phone_required');
      expect(delegationPhoneError('xx'), 'delegation_phone_invalid');
      expect(delegationPhoneError('55123456'), isNull);
    });

    test('image', () {
      expect(delegationImageError(path: null), 'delegation_document_required');
      expect(delegationImageError(path: 'a/b.png', bytes: 10), isNull);
      expect(delegationImageError(path: 'a/b.JPG', bytes: 10), isNull);
      expect(delegationImageError(path: 'a/b.webp'), isNull);
      expect(
        delegationImageError(path: 'a/b.pdf', bytes: 10),
        'delegation_image_invalid',
      );
      expect(
        delegationImageError(path: 'a/b', bytes: 10),
        'delegation_image_invalid',
      );
      expect(
        delegationImageError(
          path: 'a/b.png',
          bytes: delegationImageMaxBytes + 1,
        ),
        'delegation_image_too_large',
      );
    });
  });

  group('localization', () {
    test('every delegation key exists in Arabic and English, with the required wording', () {
      final keys = {
        ...codeMessageKeys.values.where((k) => k.startsWith('delegation_')),
        'delegate_a_voter',
        'delegation_submitted',
        'vote_on_my_behalf',
        'vote_on_behalf_of',
        'delegation_confirm_vote_for',
        'delegation_status_pending',
        'delegation_status_approved',
        'delegation_status_rejected',
        'delegation_status_cancelled',
        'delegation_status_revoked',
      };
      for (final k in keys) {
        expect(english[k], isNotNull, reason: 'en $k');
        expect(arabic[k], isNotNull, reason: 'ar $k');
      }
      expect(arabic['delegate_a_voter'], 'توكيل ناخب');
      expect(english['delegate_a_voter'], 'Delegate a Voter');
      expect(
        arabic['delegation_submitted'],
        'تم إرسال طلب التوكيل إلى لجنة الانتخابات، وهو بانتظار المراجعة والاعتماد.',
      );
      expect(
        english['delegation_submitted'],
        'Your delegation request has been submitted to the Election Committee and is pending review and approval.',
      );
      expect(arabic['vote_on_my_behalf'], 'التصويت عن نفسي');
      expect(arabic['vote_on_behalf_of'], 'التصويت نيابة عن @name');
    });

    test('backend delegation codes map to localized keys', () {
      for (final code in codeMessageKeys.keys.where(
        (c) => c.startsWith('DELEGATION_'),
      )) {
        final parsed = parseResponseBody(
          _err(code, code.toLowerCase()),
          status: 409,
        );
        expect(parsed.messageKey, codeMessageKeys[code]);
        expect(english[parsed.messageKey], isNotNull);
      }
      expect(
        parseResponseBody(
          _err('DELEGATION_LIMIT_REACHED', 'delegation_limit_reached'),
          status: 409,
        ).messageKey,
        'delegation_limit_reached',
      );
    });
  });

  group('controller', () {
    void routeList(Map<String, dynamic> body) {
      adapter.routes['GET /api/appapi/delegations/'] = (_) =>
          _json(200, _ok(body));
    }

    test('fetch loads requests and assignments', () async {
      routeList(
        _delegations(
          mine: [_mine('pending')],
          assigned: [_assigned('dA', 'Alice')],
        ),
      );
      expect(await DelegationController.instance.fetch(), isTrue);
      final c = DelegationController.instance;
      expect(c.latest!.isPending, isTrue);
      expect(c.assigned.single.principalName, 'Alice');
    });

    test('a failing request keeps the error key, never throws', () async {
      adapter.routes['GET /api/appapi/delegations/'] = (_) =>
          _json(403, _err('FORBIDDEN', 'Forbidden'));
      expect(await DelegationController.instance.fetch(), isFalse);
      expect(DelegationController.instance.errorKey.value, isNotNull);
    });

    test('the chosen identity is never replaced silently when the delegation disappears', () async {
      final c = DelegationController.instance;
      routeList(
        _delegations(
          assigned: [_assigned('dA', 'Alice')],
          proxyCanActNow: true,
        ),
      );
      await c.fetch();
      c.selectIdentity('dA');
      expect(c.selectedDelegation!.principalName, 'Alice');
      routeList(
        _delegations(assigned: [], proxyCanActNow: true),
      ); // revoked meanwhile
      await c.fetch();
      expect(
        c.selectedDelegationId.value,
        'dA',
      ); // still what the voter chose ...
      expect(c.selectedDelegation, isNull); // ... but no longer usable
      expect(c.selectionLost.value, isTrue); // and the voter is told
      c.selectIdentity(null);
      expect(c.selectionLost.value, isFalse);
    });

    test('logout / account switch / election change clear requests, assignments and selection', () async {
      final c = DelegationController.instance;
      routeList(
        _delegations(
          mine: [_mine('approved')],
          assigned: [_assigned('dA', 'Alice')],
        ),
      );
      await c.fetch();
      c.selectIdentity('dA');
      c.resetSession();
      expect(c.data.value, isNull);
      expect(c.selectedDelegationId.value, isNull);
      expect(c.assigned, isEmpty);
      expect(c.latest, isNull);
    });

    test('a response that arrives after a reset is discarded', () async {
      final c = DelegationController.instance;
      final gate = Completer<void>();
      adapter.routes['GET /api/appapi/delegations/'] = (_) async {
        await gate.future;
        return _json(
          200,
          _ok(_delegations(assigned: [_assigned('dA', 'Alice')])),
        );
      };
      final pending = c.fetch();
      c.resetSession(); // another account / election
      gate.complete();
      expect(await pending, isFalse);
      expect(c.assigned, isEmpty);
    });

    test(
      'proxy usability follows the server snapshot (absent proxy: not usable)',
      () async {
        final c = DelegationController.instance;
        routeList(
          _delegations(
            assigned: [_assigned('dA', 'Alice')],
            proxyCanActNow: false,
          ),
        );
        await c.fetch();
        expect(c.proxyCanActNow, isFalse);
        routeList(
          _delegations(
            assigned: [_assigned('dA', 'Alice')],
            proxyCanActNow: true,
          ),
        );
        await c.fetch();
        expect(c.proxyCanActNow, isTrue);
      },
    );

    test(
      'submit validates first and sends exactly one request on a double tap',
      () async {
        final c = DelegationController.instance;
        expect(
          await c.submit(phone: '', image: image()),
          'delegation_phone_required',
        );
        expect(
          await c.submit(phone: 'abc', image: image()),
          'delegation_phone_invalid',
        );
        expect(
          await c.submit(phone: '55123456', image: null),
          'delegation_document_required',
        );
        expect(
          await c.submit(phone: '55123456', image: image('x.pdf')),
          'delegation_image_invalid',
        );
        expect(adapter.calls, isEmpty);

        final gate = Completer<void>();
        adapter.routes['POST /api/appapi/storage/'] = (_) async {
          await gate.future;
          return _json(200, {
            'ok': true,
            'fileUrl': '/api/storage/delegations/doc.webp',
          });
        };
        adapter.routes['POST /api/appapi/delegations/'] = (_) =>
            _json(201, _ok({'_id': 'n1', 'status': 'pending'}));
        routeList(_delegations(mine: [_mine('pending')]));
        adapter.routes['GET /api/appapi/electionsettings/'] = (_) =>
            _json(200, _ok({'_id': 'e1', 'stages': []}));
        final first = c.submit(phone: '55123456', image: image());
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final second = c.submit(phone: '55123456', image: image());
        gate.complete();
        expect(await second, 'loading');
        expect(await first, isNull);
        expect(
          adapter.calls
              .where((x) => x == 'POST /api/appapi/delegations/')
              .length,
          1,
        );
        expect(
          adapter.calls.where((x) => x == 'POST /api/appapi/storage/').length,
          1,
        );
        final body =
            adapter.bodies['POST /api/appapi/delegations/']!.single as Map;
        expect(body.keys.toSet(), {
          'proxyPhone',
          'documentUrl',
        }); // identity never sent
        expect(c.isSubmitting.value, isFalse);
      },
    );

    test('API errors come back as localized keys', () async {
      final c = DelegationController.instance;
      adapter.routes['POST /api/appapi/storage/'] = (_) => _json(200, {
        'ok': true,
        'fileUrl': '/api/storage/delegations/d.webp',
      });
      adapter.routes['POST /api/appapi/delegations/'] = (_) => _json(
        409,
        _err('DELEGATION_ALREADY_ACTIVE', 'delegation_already_active'),
      );
      expect(
        await c.submit(phone: '55123456', image: image()),
        'delegation_already_active',
      );
      adapter.routes['POST /api/appapi/delegations/'] = (_) => _json(
        422,
        _err('DELEGATION_PROXY_INVALID', 'delegation_proxy_invalid'),
      );
      expect(
        await c.submit(phone: '55123456', image: image()),
        'delegation_proxy_invalid',
      );
      expect(c.isSubmitting.value, isFalse);
    });

    test('edit and cancel a pending request', () async {
      final c = DelegationController.instance;
      adapter.routes['PATCH /api/appapi/delegations/'] = (_) =>
          _json(200, _ok({'_id': 'd', 'status': 'pending'}));
      adapter.routes['DELETE /api/appapi/delegations/'] = (_) =>
          _json(200, _ok({'_id': 'd', 'status': 'cancelled'}));
      routeList(_delegations());
      adapter.routes['GET /api/appapi/electionsettings/'] = (_) =>
          _json(200, _ok({'_id': 'e1', 'stages': []}));
      expect(await c.editPending(id: 'd', phone: '55999999'), isNull);
      final patch =
          adapter.bodies['PATCH /api/appapi/delegations/']!.single as Map;
      expect(patch, {'_id': 'd', 'proxyPhone': '55999999'});
      expect(await c.cancelPending('d'), isNull);
      expect(
        (adapter.bodies['DELETE /api/appapi/delegations/']!.single
            as Map)['id'],
        'd',
      );
      adapter.routes['PATCH /api/appapi/delegations/'] = (_) => _json(
        409,
        _err('DELEGATION_INVALID_TRANSITION', 'delegation_invalid_transition'),
      );
      expect(
        await c.editPending(id: 'd', phone: '55999999'),
        'delegation_invalid_transition',
      );
    });

    test('delegated vote: sends only the delegation id, never the principal; own vote status untouched', () async {
      final voters = VoterController.instance;
      final c = DelegationController.instance;
      UserController.instance.userInfo.value = VotersModel.fromJson({
        '_id': 'me',
        'fullName': 'Me',
        'voteStatus': 'NotVoted',
        'attendedStatus': 'Attended',
      });
      routeList(
        _delegations(
          assigned: [_assigned('dA', 'Alice')],
          proxyCanActNow: true,
        ),
      );
      await c.fetch();
      c.selectIdentity('dA');
      adapter.routes['POST /api/appapi/voting/'] = (_) =>
          _json(201, _ok({'_id': 'b'}));
      final outcome = await voters.submitVoting(
        data: {
          'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
          'delegationId': 'dA',
        },
      );
      expect(outcome, VoteSubmitOutcome.recorded);
      final sent = adapter.bodies['POST /api/appapi/voting/']!.single as Map;
      expect(sent['delegationId'], 'dA');
      expect(sent.containsKey('voterId'), isFalse);
      expect(sent.containsKey('principalVoterId'), isFalse);
      expect(
        UserController.instance.userInfo.value!.voteStatus,
        VoteStatus.notVoted,
      );
      expect(
        c.selectedDelegationId.value,
        isNull,
      ); // back to "myself" explicitly, after the vote
      expect(snacks.single, startsWith('ok:vote_submitted_on_behalf_of'));
    });

    test(
      'delegated vote with a vanished delegation is refused locally',
      () async {
        final voters = VoterController.instance;
        final outcome = await voters.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            'delegationId': 'gone',
          },
        );
        expect(outcome, VoteSubmitOutcome.rejected);
        expect(adapter.calls, isEmpty);
      },
    );

    test('a principal already voted for: ALREADY_VOTED is reported and the identity is kept consistent', () async {
      final voters = VoterController.instance;
      final c = DelegationController.instance;
      routeList(
        _delegations(
          assigned: [_assigned('dA', 'Alice')],
          proxyCanActNow: true,
        ),
      );
      await c.fetch();
      c.selectIdentity('dA');
      adapter.routes['POST /api/appapi/voting/'] = (_) =>
          _json(400, _err('ALREADY_VOTED', 'you_have_already_voted'));
      final outcome = await voters.submitVoting(
        data: {
          'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
          'delegationId': 'dA',
        },
      );
      expect(outcome, VoteSubmitOutcome.alreadyVoted);
      expect(snacks.last.startsWith('err:'), isTrue);
    });
  });

  group('widgets', () {
    final stage = StageModel(
      name: Stages.voting,
      startDate: 0,
      endDate: 9999999999999,
      enabled: true,
      attendRequired: true,
    );

    testWidgets(
      'the button sits under the attendance message, only while blocked',
      (tester) async {
        Widget guard(AttendedStatus status, {bool withAction = true}) => _app(
          SizedBox(
            height: 700,
            child: StageAttendanceGuard(
              stage: stage,
              attendedStatus: status,
              blockedAction: withAction ? const DelegateVoterButton() : null,
              builder: (_) => const Text('Stage content'),
            ),
          ),
        );
        await tester.pumpWidget(guard(AttendedStatus.notAttended));
        expect(find.text('Attendance is required.'), findsOneWidget);
        expect(find.byKey(const Key('delegate-voter-button')), findsOneWidget);
        expect(find.text('Delegate a Voter'), findsOneWidget);
        final message = tester
            .getTopLeft(find.text('Attendance is required.'))
            .dy;
        final button = tester
            .getTopLeft(find.byKey(const Key('delegate-voter-button')))
            .dy;
        expect(button, greaterThan(message));
        expect(find.text('Stage content'), findsNothing);

        await tester.pumpWidget(guard(AttendedStatus.attended));
        expect(find.text('Stage content'), findsOneWidget);
        expect(find.byKey(const Key('delegate-voter-button')), findsNothing);

        await tester.pumpWidget(
          guard(AttendedStatus.notAttended, withAction: false),
        );
        expect(find.byKey(const Key('delegate-voter-button')), findsNothing);
        expect(find.text('Attendance is required.'), findsOneWidget);
      },
    );

    testWidgets('Arabic: the button label is "توكيل ناخب"', (tester) async {
      await tester.pumpWidget(
        _app(const DelegateVoterButton(), locale: const Locale('ar', 'SD')),
      );
      expect(find.text('توكيل ناخب'), findsOneWidget);
    });

    testWidgets(
      'the sheet requires both a phone and an image, with clear messages',
      (tester) async {
        await tester.pumpWidget(
          _app(DelegationSheet(picker: () async => null)),
        );
        await tester.tap(find.byKey(const Key('delegation-submit')));
        await tester.pump();
        expect(find.text('Enter the proxy\'s phone number.'), findsOneWidget);
        expect(find.text('Attach the delegation document.'), findsOneWidget);
        expect(adapter.calls, isEmpty);
        await tester.enterText(find.byType(mui.TextFormField), 'abc');
        await tester.tap(find.byKey(const Key('delegation-submit')));
        await tester.pump();
        expect(find.text('Enter a valid phone number.'), findsOneWidget);
        expect(adapter.calls, isEmpty);
      },
    );

    testWidgets(
      'image preview, replacement, rejection of a bad file, and submit with success text',
      (tester) async {
        final picks = [image('one.png'), image('notes.pdf'), image('two.png')];
        adapter.routes['POST /api/appapi/storage/'] = (_) => _json(200, {
          'ok': true,
          'fileUrl': '/api/storage/delegations/doc.webp',
        });
        adapter.routes['POST /api/appapi/delegations/'] = (_) =>
            _json(201, _ok({'_id': 'n', 'status': 'pending'}));
        adapter.routes['GET /api/appapi/delegations/'] = (_) =>
            _json(200, _ok(_delegations()));
        adapter.routes['GET /api/appapi/electionsettings/'] = (_) =>
            _json(200, _ok({'_id': 'e1', 'stages': []}));
        await tester.pumpWidget(
          _app(DelegationSheet(picker: () async => picks.removeAt(0))),
        );
        await tester.enterText(find.byType(mui.TextFormField), '55123456');

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('delegation-pick-image')));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        expect(find.byKey(const Key('delegation-preview')), findsOneWidget);
        expect(find.text('Replace image'), findsOneWidget);

        // A rejected file never replaces the valid one.
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('delegation-pick-image')));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        expect(find.text('Choose a JPG, PNG or WebP image.'), findsOneWidget);
        expect(find.byKey(const Key('delegation-preview')), findsOneWidget);

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('delegation-pick-image')));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        expect(find.text('Choose a JPG, PNG or WebP image.'), findsNothing);

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('delegation-submit')));
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await tester.pump();
        expect(
          find.text(
            'Your delegation request has been submitted to the Election Committee and is pending review and approval.',
          ),
          findsOneWidget,
        );
        expect(
          adapter.calls
              .where((c) => c == 'POST /api/appapi/delegations/')
              .length,
          1,
        );
      },
    );

    testWidgets('an API error is shown in the sheet, in the active language', (
      tester,
    ) async {
      adapter.routes['POST /api/appapi/storage/'] = (_) => _json(200, {
        'ok': true,
        'fileUrl': '/api/storage/delegations/doc.webp',
      });
      adapter.routes['POST /api/appapi/delegations/'] = (_) => _json(
        409,
        _err('DELEGATION_ALREADY_ACTIVE', 'delegation_already_active'),
      );
      await tester.pumpWidget(
        _app(
          DelegationSheet(picker: () async => image('a.png')),
          locale: const Locale('ar', 'SD'),
        ),
      );
      await tester.enterText(find.byType(mui.TextFormField), '55123456');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('delegation-pick-image')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('delegation-submit')));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      expect(find.byKey(const Key('delegation-api-error')), findsOneWidget);
      expect(find.text(arabic['delegation_already_active']!), findsOneWidget);
    });

    group('status views', () {
      Future<void> show(WidgetTester tester, Map<String, dynamic> data) async {
        DelegationController.instance.data.value =
            MyDelegationsResponse.fromJson(data);
        await tester.pumpWidget(_app(const DelegationsSection()));
      }

      testWidgets('pending: edit and cancel, no new request', (tester) async {
        await show(tester, _delegations(mine: [_mine('pending')]));
        expect(find.text('Pending review'), findsOneWidget);
        expect(find.byKey(const Key('delegation-edit')), findsOneWidget);
        expect(
          find.byKey(const Key('delegation-cancel-request')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('delegation-new-request')), findsNothing);
        expect(
          find.text('Proxy Person'),
          findsNothing,
        ); // shown as "Proxy: Proxy Person"
        expect(find.textContaining('Proxy Person'), findsOneWidget);
      });

      testWidgets('approved: view only', (tester) async {
        await show(tester, _delegations(mine: [_mine('approved')]));
        expect(find.text('Approved'), findsOneWidget);
        expect(find.byKey(const Key('delegation-edit')), findsNothing);
        expect(
          find.byKey(const Key('delegation-cancel-request')),
          findsNothing,
        );
      });

      testWidgets('rejected: reason shown, new request only when eligible', (
        tester,
      ) async {
        await show(
          tester,
          _delegations(mine: [_mine('rejected', reason: 'Blurry')]),
        );
        expect(find.textContaining('Blurry'), findsOneWidget);
        expect(find.byKey(const Key('delegation-new-request')), findsNothing);
        // eligibility comes from the server snapshot
        Get.find<ElectionSettingController>();
        DelegationController.instance.data.value =
            MyDelegationsResponse.fromJson(
              _delegations(
                mine: [_mine('rejected', reason: 'Blurry')],
                canRequest: true,
              ),
            );
        await tester.pumpWidget(_app(const DelegationsSection()));
        await tester.pump();
        expect(find.byKey(const Key('delegation-new-request')), findsOneWidget);
      });

      testWidgets('cancelled and revoked', (tester) async {
        await show(tester, _delegations(mine: [_mine('cancelled')]));
        expect(find.text('Cancelled'), findsOneWidget);
        await show(
          tester,
          _delegations(mine: [_mine('revoked', reason: 'Fraud')]),
        );
        expect(find.text('Revoked'), findsOneWidget);
        expect(find.textContaining('Fraud'), findsOneWidget);
        expect(find.byKey(const Key('delegation-edit')), findsNothing);
      });

      testWidgets(
        'proxy: principal name only; the absent proxy gets the explanation',
        (tester) async {
          await show(
            tester,
            _delegations(
              assigned: [_assigned('dA', 'Alice')],
              proxyCanActNow: false,
            ),
          );
          expect(find.text('Alice'), findsOneWidget);
          expect(
            find.text(
              'You must be marked as present before you can act on behalf of another voter.',
            ),
            findsOneWidget,
          );
          await show(
            tester,
            _delegations(
              assigned: [_assigned('dA', 'Alice')],
              proxyCanActNow: true,
            ),
          );
          expect(
            find.byKey(const Key('delegation-proxy-note')),
            findsOneWidget,
          );
          expect(find.textContaining('authorized to act'), findsOneWidget);
        },
      );

      testWidgets('nothing to show: renders nothing', (tester) async {
        await show(tester, _delegations());
        expect(find.byType(mui.Card), findsNothing);
        expect(find.byKey(const Key('delegation-proxy-note')), findsNothing);
      });
    });

    group('participation identity', () {
      Future<void> pumpSelector(WidgetTester tester, {String locale = 'en'}) =>
          tester.pumpWidget(
            _app(
              const VoteIdentitySelector(),
              locale: locale == 'ar'
                  ? const Locale('ar', 'SD')
                  : const Locale('en', 'US'),
            ),
          );

      testWidgets(
        'lists "myself" and each principal by name (English and Arabic)',
        (tester) async {
          DelegationController.instance.data.value =
              MyDelegationsResponse.fromJson(
                _delegations(
                  assigned: [_assigned('dA', 'Alice'), _assigned('dB', 'Bob')],
                  proxyCanActNow: true,
                ),
              );
          await pumpSelector(tester);
          expect(find.text('Participate on my own behalf'), findsOneWidget);
          expect(find.text('Vote on behalf of Alice'), findsOneWidget);
          expect(find.text('Vote on behalf of Bob'), findsOneWidget);
          await tester.tap(find.byKey(const Key('identity-dB')));
          await tester.pump();
          expect(
            DelegationController.instance.selectedDelegationId.value,
            'dB',
          );
        },
      );

      testWidgets(
        'a revoked delegation is reported, not swapped for "myself"',
        (tester) async {
          final c = DelegationController.instance;
          c.data.value = MyDelegationsResponse.fromJson(
            _delegations(
              assigned: [_assigned('dA', 'Alice'), _assigned('dB', 'Bob')],
              proxyCanActNow: true,
            ),
          );
          c.enterAction(DelegatedAction.vote);
          c.selectIdentity('dA');
          c.data.value = MyDelegationsResponse.fromJson(
            _delegations(
              assigned: [_assigned('dB', 'Bob')],
              proxyCanActNow: true,
            ),
          );
          c.selectionLost.value = true;
          await pumpSelector(tester);
          expect(find.byKey(const Key('identity-lost')), findsOneWidget);
          expect(c.selectedDelegationId.value, 'dA');
        },
      );
    });
  });
}
