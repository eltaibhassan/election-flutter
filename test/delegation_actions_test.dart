// INTIKHAB-DELEGATIONS-02: every attendance-required electoral action through a
// delegation, the principal-attendance policy, the shared participation
// identity selector, and Arabic / English (LTR / RTL) rendering. The API is
// mocked at the HTTP adapter: nothing here can reach a real server.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/delegation_controller.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/delegation.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/screens/delegations/participation_identity.dart';
import 'package:election/screens/delegations/represented_candidacy_card.dart';
import 'package:election/screens/home/stages/stages/03_candidate_nominations/allowance_status.dart';
import 'package:election/screens/home/stages/stages/03_candidate_nominations/candidate_nominations.dart';
import 'package:election/screens/home/stages/stages/03_candidate_nominations/voter_tile.dart'
    as nominations;
import 'package:election/screens/home/stages/stages/widget/confirm_request.dart';
import 'package:election/screens/home/stages/stages/widget/modal_sheet.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:election/utils/widget/icon_button_save.dart';
// GetMaterialApp's shell requires Flutter Material, not material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_l10n;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' as mui;

class _FakeTheme extends ThemeSettingController {
  @override
  Future<void> initSetting() async {}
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

class _FakeImages extends PackageInfoController {
  @override
  // ignore: must_call_super
  void onInit() {} // no platform channel in tests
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

const _usable = {'usable': true, 'reason': null};
const _principalPresent = {
  'usable': false,
  'reason': 'DELEGATION_PRINCIPAL_PRESENT',
};
const _proxyAbsent = {
  'usable': false,
  'reason': 'DELEGATION_PROXY_NOT_ATTENDED',
};

Map<String, dynamic> _assigned(
  String id,
  String name, {
  Map<String, dynamic> availability = _usable,
  String? candidacyStatus,
  bool hasCv = true,
}) => {
  '_id': id,
  'status': 'approved',
  'availability': availability,
  'principal': {
    '_id': 'pr-$id',
    'fullName': name,
    'candidacy': {
      'status': candidacyStatus,
      'canBeCandidate': true,
      'hasCv': hasCv,
    },
  },
};

Map<String, dynamic> _delegations({
  List<Map<String, dynamic>> mine = const [],
  List<Map<String, dynamic>> assigned = const [],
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
    'canRequest': false,
    'reason': 'PrincipalPresent',
    'proxyCanActNow': true,
    'checkedAt': 1,
  },
  'serverTime': 1,
};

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

const _ar = Locale('ar', 'SD');

/// The single confirm button of the open ConfirmRequest dialog.
final _confirmInDialog = find.descendant(
  of: find.byType(ConfirmRequest),
  matching: find.byType(MyElevatedButton),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Adapter adapter;
  late List<String> snacks;

  void routeDelegations(Map<String, dynamic> body) {
    adapter.routes['GET /api/appapi/delegations/'] = (_) =>
        _json(200, _ok(body));
  }

  Future<void> load(List<Map<String, dynamic>> assigned) async {
    routeDelegations(_delegations(assigned: assigned));
    await DelegationController.instance.fetch();
  }

  /// A phone-sized surface: the tiles scale text with the screen width.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  void setData(List<Map<String, dynamic>> assigned) {
    DelegationController.instance.data.value = MyDelegationsResponse.fromJson(
      _delegations(assigned: assigned),
    );
  }

  /// Taps and lets the (real-async) mocked HTTP round trips finish.
  Future<void> tapAsync(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  setUp(() {
    Get.reset();
    snacks = [];
    debugSnackOverride = (desc, {required bool success}) =>
        snacks.add('${success ? 'ok' : 'err'}:$desc');
    adapter = _Adapter();
    Api.dioClient.httpClientAdapter = adapter;
    Get.put<AuthenController>(_FakeAuth());
    Get.put<ThemeSettingController>(_FakeTheme());
    Get.put<PackageInfoController>(_FakeImages());
    Get.put(UserController());
    Get.put(ElectionSettingController());
    Get.put(VoterController());
    Get.put(DelegationController());
    UserController.instance.userInfo.value = VotersModel.fromJson({
      '_id': 'me',
      'fullName': 'Me',
      'attendedStatus': 'Attended',
    });
  });

  tearDown(() {
    debugSnackOverride = null;
    Get.reset();
  });

  // -------------------------------------------------------------------------
  group('operational availability model', () {
    test('parses the server reason and fails closed when it is missing', () {
      final usable = AssignedDelegation.fromJson(_assigned('d1', 'Alice'));
      expect(usable.usable, isTrue);
      final present = AssignedDelegation.fromJson(
        _assigned('d2', 'Bob', availability: _principalPresent),
      );
      expect(present.usable, isFalse);
      expect(present.availability.principalPresent, isTrue);
      expect(
        present.availability.explanationKey,
        'delegation_unavailable_principal_present',
      );
      final absent = AssignedDelegation.fromJson(
        _assigned('d3', 'Cara', availability: _proxyAbsent),
      );
      expect(absent.availability.proxyAbsent, isTrue);
      expect(
        absent.availability.explanationKey,
        'delegation_unavailable_proxy_absent',
      );
      // A response without availability is never treated as usable.
      final missing = AssignedDelegation.fromJson({
        '_id': 'd4',
        'status': 'approved',
        'principal': {'_id': 'p', 'fullName': 'Dan'},
      });
      expect(missing.usable, isFalse);
      expect(
        missing.availability.explanationKey,
        'delegation_unavailable_generic',
      );
    });

    test('principal candidacy flags', () {
      final c = AssignedDelegation.fromJson(
        _assigned('d1', 'Alice', candidacyStatus: 'Seconded'),
      ).candidacy;
      expect(c.awaitingConfirmation, isTrue);
      expect(
        AssignedDelegation.fromJson(
          _assigned('d1', 'Alice', candidacyStatus: 'Ready'),
        ).candidacy.awaitingConfirmation,
        isFalse,
      );
    });
  });

  // -------------------------------------------------------------------------
  group(
    'controller: identity scoped to one action, revalidated from the server',
    () {
      test('a choice made for one action never carries to another', () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice')]);
        c.enterAction(DelegatedAction.vote);
        c.selectIdentity('dA');
        expect(c.delegationFields, {'delegationId': 'dA'});
        c.enterAction(DelegatedAction.nominate);
        expect(c.selectedDelegationId.value, isNull);
        expect(c.delegationFields, isEmpty);
        c.selectIdentity('dA');
        c.leaveAction(
          DelegatedAction.vote,
        ); // a different action leaving: no effect
        expect(c.selectedDelegationId.value, 'dA');
        c.leaveAction(DelegatedAction.nominate);
        expect(c.selectedDelegationId.value, isNull);
      });

      test(
        'myself: nothing is blocked and no delegation field is sent',
        () async {
          final c = DelegationController.instance;
          await load([
            _assigned('dA', 'Alice', availability: _principalPresent),
          ]);
          expect(c.blocked, isFalse);
          expect(c.delegationFields, isEmpty);
          expect(c.representedId('me'), 'me');
        },
      );

      test(
        'represented voter is the principal, never the signed-in proxy',
        () async {
          final c = DelegationController.instance;
          await load([_assigned('dA', 'Alice')]);
          c.enterAction(DelegatedAction.nominate);
          c.selectIdentity('dA');
          expect(c.representedId('me'), 'pr-dA');
        },
      );

      test('principal attends: the choice becomes blocked (not switched, nothing sent); absent again: usable again', () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice')]);
        c.enterAction(DelegatedAction.vote);
        c.selectIdentity('dA');
        expect(c.blocked, isFalse);

        await load([_assigned('dA', 'Alice', availability: _principalPresent)]);
        expect(c.selectedDelegationId.value, 'dA'); // not silently replaced
        expect(c.blocked, isTrue);
        expect(c.blockedReasonKey, 'delegation_unavailable_principal_present');
        expect(c.delegationFields, isEmpty);

        await load([_assigned('dA', 'Alice', availability: _proxyAbsent)]);
        expect(c.blockedReasonKey, 'delegation_unavailable_proxy_absent');

        await load([_assigned('dA', 'Alice')]);
        expect(c.blocked, isFalse);
        expect(c.delegationFields, {'delegationId': 'dA'});
      });

      test('a vanished delegation (revoked) is reported as unusable', () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice')]);
        c.enterAction(DelegatedAction.vote);
        c.selectIdentity('dA');
        await load([]);
        expect(c.blocked, isTrue);
        expect(c.blockedReasonKey, 'delegation_unavailable_generic');
        expect(c.delegationFields, isEmpty);
      });

      test(
        'logout, account switch and election change clear the choice',
        () async {
          final c = DelegationController.instance;
          await load([_assigned('dA', 'Alice')]);
          c.enterAction(DelegatedAction.appeal);
          c.selectIdentity('dA');
          c.resetSession();
          expect(c.selectedDelegationId.value, isNull);
          expect(c.selectedAction.value, isNull);
          expect(c.assigned, isEmpty);
        },
      );
    },
  );

  // -------------------------------------------------------------------------
  group('delegated electoral actions (request bodies)', () {
    test(
      'voting: an unusable delegation is refused locally, nothing is sent',
      () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice', availability: _principalPresent)]);
        c.enterAction(DelegatedAction.vote);
        c.selectIdentity('dA');
        final outcome = await VoterController.instance.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            'delegationId': 'dA',
          },
        );
        expect(outcome, VoteSubmitOutcome.rejected);
        expect(adapter.calls.where((x) => x.startsWith('POST')), isEmpty);
        expect(
          snacks.single,
          contains('delegation_unavailable_principal_present'),
        );
      },
    );

    test('confirm for the principal: only the principal record and the delegation are sent', () async {
      final c = DelegationController.instance;
      await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
      c.enterAction(DelegatedAction.confirm);
      c.selectIdentity('dA');
      adapter.routes['PATCH /api/appapi/voters/'] = (_) =>
          _json(200, _ok({'_id': 'pr-dA'}));
      adapter.routes['GET /api/appapi/voters/'] = (_) =>
          _json(200, {'ok': true, 'data': [], 'meta': null});
      adapter.routes['GET /api/appapi/user/'] = (_) => _json(
        200,
        _ok({'_id': 'me', 'fullName': 'Me', 'attendedStatus': 'Attended'}),
      );
      await VoterController.instance.actOnRepresentedCandidacy(
        status: 'Confirmed',
      );
      final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
      expect(body, {
        '_id': 'pr-dA',
        'vCandidateStatus': 'Confirmed',
        'delegationId': 'dA',
      });
      // The delegation is revalidated from the server afterwards.
      expect(adapter.calls, contains('GET /api/appapi/delegations/'));
    });

    test(
      'withdraw for the principal sends Withdrawn for the principal record',
      () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        c.enterAction(DelegatedAction.withdraw);
        c.selectIdentity('dA');
        adapter.routes['PATCH /api/appapi/voters/'] = (_) =>
            _json(200, _ok({'_id': 'pr-dA'}));
        adapter.routes['GET /api/appapi/voters/'] = (_) =>
            _json(200, {'ok': true, 'data': [], 'meta': null});
        adapter.routes['GET /api/appapi/user/'] = (_) => _json(
          200,
          _ok({'_id': 'me', 'fullName': 'Me', 'attendedStatus': 'Attended'}),
        );
        await VoterController.instance.actOnRepresentedCandidacy(
          status: 'Withdrawn',
        );
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'pr-dA');
        expect(body['vCandidateStatus'], 'Withdrawn');
        expect(body['delegationId'], 'dA');
      },
    );

    test('an unusable delegation is never sent for confirm/withdraw', () async {
      final c = DelegationController.instance;
      await load([
        _assigned(
          'dA',
          'Alice',
          availability: _principalPresent,
          candidacyStatus: 'Seconded',
        ),
      ]);
      c.enterAction(DelegatedAction.confirm);
      c.selectIdentity('dA');
      await VoterController.instance.actOnRepresentedCandidacy(
        status: 'Confirmed',
      );
      expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
      expect(snacks.single, startsWith('err:'));
    });

    test(
      'a required CV that the principal lacks stops confirmation locally',
      () async {
        adapter.routes['GET /api/appapi/electionsettings/'] = (_) => _json(
          200,
          _ok({'_id': 'e1', 'stages': [], 'cvRequired': true, 'voteCount': 2}),
        );
        await ElectionSettingController.instance.getElectionSettings();
        final c = DelegationController.instance;
        await load([
          _assigned('dA', 'Alice', candidacyStatus: 'Seconded', hasCv: false),
        ]);
        c.enterAction(DelegatedAction.confirm);
        c.selectIdentity('dA');
        await VoterController.instance.actOnRepresentedCandidacy(
          status: 'Confirmed',
        );
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        expect(snacks.single, 'err:${'cv_required'.tr}');
      },
    );

    test(
      'a server refusal (principal present) is reported in the user language',
      () async {
        final c = DelegationController.instance;
        await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        c.enterAction(DelegatedAction.withdraw);
        c.selectIdentity('dA');
        adapter.routes['PATCH /api/appapi/voters/'] = (_) => _json(
          403,
          _err('DELEGATION_PRINCIPAL_PRESENT', 'delegation_principal_present'),
        );
        adapter.routes['GET /api/appapi/voters/'] = (_) =>
            _json(200, {'ok': true, 'data': [], 'meta': null});
        adapter.routes['GET /api/appapi/user/'] = (_) => _json(
          200,
          _ok({'_id': 'me', 'fullName': 'Me', 'attendedStatus': 'Attended'}),
        );
        await VoterController.instance.actOnRepresentedCandidacy(
          status: 'Withdrawn',
        );
        expect(snacks.any((s) => s.startsWith('err:')), isTrue);
      },
    );
  });

  // -------------------------------------------------------------------------
  group('participation identity selector', () {
    Future<void> pump(
      WidgetTester tester,
      DelegatedAction action, {
      Locale locale = const Locale('en', 'US'),
      bool generic = false,
    }) => tester.pumpWidget(
      _app(
        ParticipationIdentitySelector(action: action, genericLabel: generic),
        locale: locale,
      ),
    );

    final labels = {
      DelegatedAction.vote: 'Vote on behalf of Alice',
      DelegatedAction.nominate: 'Nominate on behalf of Alice',
      DelegatedAction.endorse: 'Endorse on behalf of Alice',
      DelegatedAction.appeal: 'Submit an appeal on behalf of Alice',
      DelegatedAction.confirm: 'Confirm nomination on behalf of Alice',
      DelegatedAction.withdraw: 'Withdraw nomination on behalf of Alice',
    };
    for (final entry in labels.entries) {
      testWidgets('${entry.key.name}: action specific label with the name', (
        tester,
      ) async {
        setData([_assigned('dA', 'Alice')]);
        await pump(tester, entry.key);
        expect(find.text('Participate on my own behalf'), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget);
      });
    }

    testWidgets('screens hosting several actions use the generic label', (
      tester,
    ) async {
      setData([_assigned('dA', 'Alice')]);
      await pump(tester, DelegatedAction.nominate, generic: true);
      expect(find.text('Participate on behalf of Alice'), findsOneWidget);
    });

    testWidgets('Arabic (RTL): approved wording and the name', (tester) async {
      setData([_assigned('dA', 'علي')]);
      await pump(tester, DelegatedAction.endorse, locale: _ar);
      expect(find.text('المشاركة عن نفسي'), findsOneWidget);
      expect(find.text('التزكية نيابة عن علي'), findsOneWidget);
      final direction = Directionality.of(
        tester.element(find.byKey(const Key('vote-identity'))),
      );
      expect(direction, TextDirection.rtl);
    });

    testWidgets(
      'unavailable delegations are listed with the reason and cannot be selected',
      (tester) async {
        setData([
          _assigned('dA', 'Alice'),
          _assigned('dB', 'Bob', availability: _principalPresent),
          _assigned('dC', 'Cara', availability: _proxyAbsent),
        ]);
        await pump(tester, DelegatedAction.vote);
        expect(
          find.text(
            'The principal voter is present. Participation on their behalf is currently unavailable.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'You must be marked as present before you can participate on their behalf.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('identity-dB')));
        await tester.pump();
        expect(
          DelegationController.instance.selectedDelegationId.value,
          isNull,
        );
        await tester.tap(find.byKey(const Key('identity-dA')));
        await tester.pump();
        expect(DelegationController.instance.selectedDelegationId.value, 'dA');
      },
    );

    testWidgets('Arabic explanation for a present principal', (tester) async {
      setData([_assigned('dB', 'Bob', availability: _principalPresent)]);
      await pump(tester, DelegatedAction.vote, locale: _ar);
      expect(
        find.text('الناخب الموكِّل حاضر، ولا يمكن المشاركة نيابة عنه حالياً.'),
        findsOneWidget,
      );
    });

    testWidgets('nothing is rendered without an approved delegation', (
      tester,
    ) async {
      setData([]);
      await pump(tester, DelegatedAction.vote);
      expect(find.byKey(const Key('vote-identity')), findsNothing);
    });

    testWidgets(
      'attendance changes while open: the chosen identity is re-evaluated, then recovers',
      (tester) async {
        final c = DelegationController.instance;
        setData([_assigned('dA', 'Alice')]);
        await pump(tester, DelegatedAction.vote);
        await tester.tap(find.byKey(const Key('identity-dA')));
        await tester.pump();
        expect(c.blocked, isFalse);
        expect(find.byKey(const Key('identity-lost')), findsNothing);

        setData([_assigned('dA', 'Alice', availability: _principalPresent)]);
        await tester.pump();
        expect(c.selectedDelegationId.value, 'dA'); // not swapped
        expect(find.byKey(const Key('identity-lost')), findsOneWidget);
        expect(find.byKey(const Key('identity-reason-dA')), findsOneWidget);

        setData([_assigned('dA', 'Alice')]);
        await tester.pump();
        expect(find.byKey(const Key('identity-lost')), findsNothing);
      },
    );

    testWidgets(
      'closing the screen clears the choice (action changes start from myself)',
      (tester) async {
        final c = DelegationController.instance;
        setData([_assigned('dA', 'Alice')]);
        await pump(tester, DelegatedAction.vote);
        await tester.tap(find.byKey(const Key('identity-dA')));
        await tester.pump();
        expect(c.selectedDelegationId.value, 'dA');
        await tester.pumpWidget(_app(const SizedBox()));
        expect(c.selectedDelegationId.value, isNull);
      },
    );

    testWidgets(
      'the banner names the action and the represented voter, before submission',
      (tester) async {
        final c = DelegationController.instance;
        setData([_assigned('dA', 'Alice')]);
        await tester.pumpWidget(
          _app(
            const Column(
              children: [
                ParticipationIdentitySelector(action: DelegatedAction.appeal),
                DelegatedActionBanner(action: DelegatedAction.appeal),
              ],
            ),
          ),
        );
        expect(find.byKey(const Key('delegated-banner')), findsNothing);
        await tester.tap(find.byKey(const Key('identity-dA')));
        await tester.pump();
        expect(c.selectedDelegationId.value, 'dA');
        expect(
          find.text('Submit the appeal — on behalf of Alice'),
          findsOneWidget,
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  group('nominations and endorsements', () {
    final candidate = VotersModel.fromJson({
      '_id': 'cand',
      'fullName': 'Candidate',
      'canbeCandidate': true,
      'vCandidateStatus': 'Ready',
    });
    final nominated = VotersModel.fromJson({
      '_id': 'cand',
      'fullName': 'Candidate',
      'canbeCandidate': true,
      'vCandidateStatus': 'Nominated',
      'nominatedBy': {'_id': 'someone', 'fullName': 'Z'},
    });

    Future<void> loadAllowance(
      WidgetTester tester, {
      Map<String, List<int>> counts = const {
        'me': [0, 0],
        'pr-dA': [0, 0],
        'pr-dB': [0, 0],
      },
      bool includeMetadata = true,
      List<Map<String, dynamic>> rows = const [],
    }) async {
      adapter.routes['GET /api/appapi/voters/'] = (_) => _json(200, {
        'ok': true,
        'data': rows,
        'meta': includeMetadata
            ? {
                'page': 1,
                'limit': 1,
                'total': 0,
                'pages': 0,
                'participationAllowances': counts.map(
                  (id, counts) => MapEntry(id, {
                    'voteCount': 10,
                    'nominationCount': counts[0],
                    'endorsementCount': counts[1],
                  }),
                ),
              }
            : null,
      });
      await tester.runAsync(() => VoterController.instance.getVoters());
    }

    Future<void> settings(WidgetTester tester) async {
      adapter.routes['GET /api/appapi/electionsettings/'] = (_) =>
          _json(200, _ok({'_id': 'e1', 'stages': [], 'voteCount': 10}));
      await tester.runAsync(
        () => ElectionSettingController.instance.getElectionSettings(),
      );
      await loadAllowance(tester);
    }

    Widget tile(VotersModel v) =>
        nominations.VotersTile(voter: v, listIndex: 0, subtitle: 'list');

    void routeWrites() {
      adapter.routes['PATCH /api/appapi/voters/'] = (_) =>
          _json(200, _ok({'_id': 'cand'}));
      adapter.routes['GET /api/appapi/user/'] = (_) => _json(
        200,
        _ok({'_id': 'me', 'fullName': 'Me', 'attendedStatus': 'Attended'}),
      );
    }

    testWidgets('direct nomination is unchanged (no delegation field)', (
      tester,
    ) async {
      phone(tester);
      await settings(tester);
      setData([_assigned('dA', 'Alice')]);
      routeWrites();
      await tester.pumpWidget(_app(tile(candidate)));
      await tester.tap(find.widgetWithText(MyElevatedButton, 'nominate'.tr));
      await tester.pumpAndSettle();
      await tapAsync(tester, _confirmInDialog);
      final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
      expect(body.containsKey('delegationId'), isFalse);
      expect(body['nominatedBy'], 'me');
    });

    testWidgets(
      'nominating for a principal: summary names the voter; body carries the principal and the delegation',
      (tester) async {
        phone(tester);
        await settings(tester);
        setData([_assigned('dA', 'Alice')]);
        routeWrites();
        final c = DelegationController.instance;
        c.enterAction(DelegatedAction.nominate);
        c.selectIdentity('dA');
        await tester.pumpWidget(_app(tile(candidate)));
        await tester.tap(find.widgetWithText(MyElevatedButton, 'nominate'.tr));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Nominate the candidate — on behalf of Alice'),
          findsOneWidget,
        );
        await tester.tap(_confirmInDialog);
        await tester.pumpAndSettle();
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'cand');
        expect(body['nominatedBy'], 'pr-dA'); // the principal, never the proxy
        expect(body['delegationId'], 'dA');
        expect(body['vCandidateStatus'], 'Nominated');
      },
    );

    testWidgets('endorsing for a principal', (tester) async {
      phone(tester);
      await settings(tester);
      setData([_assigned('dA', 'Alice')]);
      routeWrites();
      final c = DelegationController.instance;
      c.enterAction(DelegatedAction.nominate);
      c.selectIdentity('dA');
      // Arabic, the app's primary language (English has no tile translations).
      await tester.pumpWidget(_app(tile(nominated), locale: _ar));
      await tester.tap(find.widgetWithText(MyElevatedButton, 'second'.tr));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('تزكية الترشيح — نيابة عن Alice'),
        findsOneWidget,
      );
      await tapAsync(tester, _confirmInDialog);
      final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
      expect(body['secondedBy'], 'pr-dA');
      expect(body['delegationId'], 'dA');
    });

    for (final counts in const [
      [10, 0, 0],
      [5, 0, 5],
      [0, 0, 10],
      [0, 7, 3],
      [4, 3, 3],
    ]) {
      testWidgets(
        'both actions and display use the shared ${counts[0]} + ${counts[1]} count',
        (tester) async {
          phone(tester);
          await loadAllowance(tester, counts: {'me': counts});
          await tester.pumpWidget(
            _app(
              Column(
                children: [
                  const NominationAllowanceStatus(),
                  tile(candidate),
                  tile(nominated),
                ],
              ),
            ),
          );
          final status = tester.widget<Text>(
            find.byKey(const Key('electoral-progress-count')),
          );
          expect(status.data, contains('${counts[0] + counts[1]} of 10'));
          final buttons = tester.widgetList<MyElevatedButton>(
            find.byType(MyElevatedButton),
          );
          expect(buttons.length, 2);
          for (final button in buttons) {
            expect(button.onPressed != null, counts[2] > 0);
          }
        },
      );
    }

    testWidgets(
      'switching principals keeps each allowance independent from the exhausted proxy',
      (tester) async {
        phone(tester);
        setData([_assigned('dA', 'Alice'), _assigned('dB', 'Bob')]);
        await loadAllowance(
          tester,
          counts: {
            'me': [10, 0],
            'pr-dA': [4, 3],
            'pr-dB': [0, 10],
          },
        );
        final c = DelegationController.instance;
        c.enterAction(DelegatedAction.nominate);
        await tester.pumpWidget(
          _app(
            Column(
              children: [
                const NominationAllowanceStatus(),
                tile(candidate),
                tile(nominated),
              ],
            ),
          ),
        );
        for (final id in [null, 'dA', 'dB']) {
          c.selectIdentity(id);
          await tester.pump();
          final expected = id == 'dA' ? 3 : 0;
          expect(
            tester
                .widget<Text>(find.byKey(const Key('electoral-progress-count')))
                .data,
            contains('${10 - expected} of 10'),
          );
          for (final button in tester.widgetList<MyElevatedButton>(
            find.byType(MyElevatedButton),
          )) {
            expect(button.onPressed != null, expected > 0);
          }
        }
      },
    );

    testWidgets(
      'missing metadata blocks both actions and explains how to refresh',
      (tester) async {
        phone(tester);
        await loadAllowance(tester, includeMetadata: false);
        await tester.pumpWidget(
          _app(
            Column(
              children: [
                const NominationAllowanceStatus(),
                tile(candidate),
                tile(nominated),
              ],
            ),
          ),
        );
        expect(
          find.text(english['electoral_progress_unavailable']!),
          findsOneWidget,
        );
        for (final button in tester.widgetList<MyElevatedButton>(
          find.byType(MyElevatedButton),
        )) {
          expect(button.onPressed, isNull);
        }
      },
    );

    testWidgets('Arabic shared allowance display names both actions', (
      tester,
    ) async {
      phone(tester);
      await loadAllowance(
        tester,
        counts: {
          'me': [4, 3],
        },
      );
      await tester.pumpWidget(
        _app(const NominationAllowanceStatus(), locale: _ar),
      );
      expect(find.text('٧ من ١٠'), findsOneWidget);
    });

    testWidgets(
      'a backend exhaustion error is localized and refreshes both buttons to disabled',
      (tester) async {
        phone(tester);
        await loadAllowance(
          tester,
          counts: {
            'me': [4, 5],
          },
        );
        routeWrites();
        adapter.routes['PATCH /api/appapi/voters/'] = (_) {
          adapter.routes['GET /api/appapi/voters/'] = (_) => _json(200, {
            'ok': true,
            'data': [],
            'meta': {
              'participationAllowances': {
                'me': {
                  'voteCount': 10,
                  'nominationCount': 5,
                  'endorsementCount': 5,
                },
              },
            },
          });
          return _json(
            403,
            _err('PARTICIPATION_LIMIT_REACHED', 'Participation limit reached'),
          );
        };
        await tester.pumpWidget(
          _app(
            Column(
              children: [
                const NominationAllowanceStatus(),
                tile(candidate),
                tile(nominated),
              ],
            ),
          ),
        );
        await tester.tap(find.widgetWithText(MyElevatedButton, 'nominate'.tr));
        await tester.pumpAndSettle();
        await tapAsync(tester, _confirmInDialog);
        expect(
          snacks,
          contains('err:${english['participation_limit_reached']}'),
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('electoral-progress-count')))
              .data,
          contains('10 of 10'),
        );
        for (final button in tester.widgetList<MyElevatedButton>(
          find.byType(MyElevatedButton),
        )) {
          expect(button.onPressed, isNull);
        }
      },
    );

    for (final accepted in [true, false]) {
      testWidgets(
        'accepted=$accepted: nomination progress changes only from the refreshed server counts',
        (tester) async {
          phone(tester);
          await loadAllowance(
            tester,
            counts: {
              'me': [4, 3],
            },
          );
          routeWrites();
          adapter.routes['PATCH /api/appapi/voters/'] = (_) {
            if (accepted) {
              adapter.routes['GET /api/appapi/voters/'] = (_) => _json(200, {
                'ok': true,
                'data': [],
                'meta': {
                  'participationAllowances': {
                    'me': {
                      'voteCount': 10,
                      'nominationCount': 5,
                      'endorsementCount': 3,
                    },
                  },
                },
              });
            }
            return accepted
                ? _json(200, _ok({'_id': 'cand'}))
                : _json(403, _err('CANDIDATE_NOT_ELIGIBLE', 'Forbidden'));
          };
          await tester.pumpWidget(
            _app(
              Column(
                children: [const NominationAllowanceStatus(), tile(candidate)],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('7 of 10'), findsOneWidget);
          await tester.tap(
            find.widgetWithText(MyElevatedButton, 'nominate'.tr),
          );
          await tester.pumpAndSettle();
          expect(find.text('7 of 10'), findsOneWidget);
          await tapAsync(tester, _confirmInDialog);
          expect(find.text('${accepted ? 8 : 7} of 10'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'nomination progress stays visible while the voter list scrolls',
      (tester) async {
        phone(tester);
        await loadAllowance(
          tester,
          counts: {
            'me': [4, 3],
          },
          rows: [
            for (var i = 0; i < 30; i++)
              {
                '_id': 'v$i',
                'fullName': 'Candidate $i',
                'canbeCandidate': true,
                'vCandidateStatus': 'Ready',
              },
          ],
        );
        await tester.pumpWidget(
          _app(const SizedBox(height: 700, child: CandidateNominations())),
        );
        await tester.pumpAndSettle();
        final counter = find.byKey(const Key('electoral-progress-count'));
        final before = tester.getTopLeft(counter);
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(counter), before);
        expect(find.text('7 of 10'), findsOneWidget);
      },
    );

    testWidgets('an unusable delegation disables nominate and endorse', (
      tester,
    ) async {
      phone(tester);
      await settings(tester);
      setData([_assigned('dA', 'Alice', availability: _principalPresent)]);
      final c = DelegationController.instance;
      c.enterAction(DelegatedAction.nominate);
      c.selectIdentity('dA');
      await tester.pumpWidget(_app(tile(candidate)));
      final button = tester.widget<MyElevatedButton>(
        find.widgetWithText(MyElevatedButton, 'nominate'.tr),
      );
      expect(button.onPressed, isNull);
    });
  });

  // -------------------------------------------------------------------------
  group('confirm / withdraw nomination for the principal', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      Locale locale = const Locale('en', 'US'),
    }) {
      phone(tester);
      return tester.pumpWidget(
        _app(const RepresentedCandidacyCard(), locale: locale),
      );
    }

    Future<void> choose(
      List<Map<String, dynamic>> assigned, {
      DelegatedAction action = DelegatedAction.confirm,
    }) async {
      setData(assigned);
      DelegationController.instance.enterAction(action);
      DelegationController.instance.selectIdentity(
        assigned.first['_id'] as String,
      );
    }

    void routeWrites() {
      adapter.routes['PATCH /api/appapi/voters/'] = (_) =>
          _json(200, _ok({'_id': 'pr-dA'}));
      adapter.routes['GET /api/appapi/voters/'] = (_) =>
          _json(200, {'ok': true, 'data': [], 'meta': null});
      adapter.routes['GET /api/appapi/user/'] = (_) => _json(
        200,
        _ok({'_id': 'me', 'fullName': 'Me', 'attendedStatus': 'Attended'}),
      );
    }

    testWidgets('hidden for direct participation', (tester) async {
      setData([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
      await pumpCard(tester);
      expect(find.byKey(const Key('represented-candidacy')), findsNothing);
    });

    testWidgets(
      'shows both actions naming the principal; withdrawal asks for explicit confirmation',
      (tester) async {
        await choose([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        routeWrites();
        await pumpCard(tester);
        expect(find.text('Candidacy of Alice'), findsOneWidget);
        expect(find.byKey(const Key('represented-confirm')), findsOneWidget);
        expect(find.byKey(const Key('represented-withdraw')), findsOneWidget);

        await tester.tap(find.byKey(const Key('represented-withdraw')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Withdraw the nomination — on behalf of Alice'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Withdrawing the nomination of Alice cannot be undone.',
          ),
          findsOneWidget,
        );
        // Nothing is sent until the voter confirms.
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        await tester.tap(_confirmInDialog);
        await tester.pumpAndSettle();
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'pr-dA');
        expect(body['vCandidateStatus'], 'Withdrawn');
        expect(body['delegationId'], 'dA');
      },
    );

    testWidgets(
      'confirmation names the voter and sends only after the dialog',
      (tester) async {
        await choose([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        routeWrites();
        await pumpCard(tester);
        await tester.tap(find.byKey(const Key('represented-confirm')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Confirm the nomination — on behalf of Alice'),
          findsOneWidget,
        );
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        await tester.tap(_confirmInDialog);
        await tester.pumpAndSettle();
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['vCandidateStatus'], 'Confirmed');
      },
    );

    testWidgets('nothing to confirm: explained, no buttons', (tester) async {
      await choose([_assigned('dA', 'Alice', candidacyStatus: 'Ready')]);
      await pumpCard(tester);
      expect(find.byKey(const Key('candidacy-none')), findsOneWidget);
      expect(find.byKey(const Key('represented-confirm')), findsNothing);
    });

    testWidgets('an unusable delegation disables both buttons', (tester) async {
      await choose([
        _assigned(
          'dA',
          'Alice',
          availability: _principalPresent,
          candidacyStatus: 'Seconded',
        ),
      ]);
      await pumpCard(tester);
      for (final key in ['represented-confirm', 'represented-withdraw']) {
        final b = tester.widget<MyElevatedButton>(find.byKey(Key(key)));
        expect(b.onPressed, isNull, reason: key);
      }
    });

    testWidgets('Arabic (RTL) wording for the principal card', (tester) async {
      await choose([_assigned('dA', 'علي', candidacyStatus: 'Seconded')]);
      await pumpCard(tester, locale: _ar);
      expect(find.text('ترشح علي'), findsOneWidget);
      expect(find.byKey(const Key('represented-confirm')), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('represented-candidacy'))),
        ),
        TextDirection.rtl,
      );
    });
  });

  // -------------------------------------------------------------------------
  group('appeals', () {
    testWidgets(
      'the appeal sheet offers the identity and sends the delegation',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        adapter.routes['POST /api/appapi/appeal/'] = (_) =>
            _json(200, _ok({'_id': 'ap1'}));
        await tester.pumpWidget(
          _app(
            const SizedBox(
              height: 900,
              child: AppealBottomSheet(type: 'Member', title: 'Appeal'),
            ),
          ),
        );
        expect(
          find.text('Submit an appeal on behalf of Alice'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('identity-dA')));
        await tester.pump();
        expect(
          find.text('Submit the appeal — on behalf of Alice'),
          findsOneWidget,
        );
        expect(DelegationController.instance.delegationFields, {
          'delegationId': 'dA',
        });
      },
    );

    testWidgets('closing the sheet clears the choice', (tester) async {
      setData([_assigned('dA', 'Alice')]);
      await tester.pumpWidget(
        _app(
          const SizedBox(
            height: 900,
            child: AppealBottomSheet(type: 'Member', title: 'Appeal'),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('identity-dA')));
      await tester.pump();
      await tester.pumpWidget(_app(const SizedBox()));
      expect(DelegationController.instance.selectedDelegationId.value, isNull);
    });
  });

  // -------------------------------------------------------------------------
  group('delegation panel and paused notice', () {
    testWidgets('the proxy sees why an approved delegation is unavailable', (
      tester,
    ) async {
      setData([_assigned('dA', 'Alice', availability: _principalPresent)]);
      await tester.pumpWidget(_app(const DelegationsSection()));
      expect(find.byKey(const Key('assigned-reason-dA')), findsOneWidget);
      expect(
        find.text(
          'The principal voter is present. Participation on their behalf is currently unavailable.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a present principal is told the delegation is paused', (
      tester,
    ) async {
      final body = _delegations(
        mine: [
          {
            '_id': 'd1',
            'status': 'approved',
            'createdAt': '2026-12-20T10:00:00.000Z',
            'availability': _principalPresent,
            'proxy': {'_id': 'p', 'fullName': 'Pat', 'phone': '+97455123456'},
          },
        ],
      );
      DelegationController.instance.data.value = MyDelegationsResponse.fromJson(
        body,
      );
      await tester.pumpWidget(_app(const DelegationPausedNotice()));
      expect(find.byKey(const Key('delegation-paused')), findsOneWidget);
    });

    testWidgets('no notice while the delegation is usable', (tester) async {
      final body = _delegations(
        mine: [
          {
            '_id': 'd1',
            'status': 'approved',
            'createdAt': '2026-12-20T10:00:00.000Z',
            'availability': _usable,
            'proxy': {'_id': 'p', 'fullName': 'Pat', 'phone': '+97455123456'},
          },
        ],
      );
      DelegationController.instance.data.value = MyDelegationsResponse.fromJson(
        body,
      );
      await tester.pumpWidget(_app(const DelegationPausedNotice()));
      expect(find.byKey(const Key('delegation-paused')), findsNothing);
    });
  });

  // -------------------------------------------------------------------------
  group('localization', () {
    test(
      'every new key exists in both languages with the approved wording',
      () {
        const keys = [
          'participate_as',
          'participate_on_my_behalf',
          'participate_on_behalf_of',
          'nominate_on_behalf_of',
          'endorse_on_behalf_of',
          'appeal_on_behalf_of',
          'confirm_on_behalf_of',
          'withdraw_on_behalf_of',
          'delegation_action_for',
          'delegation_action_vote',
          'delegation_action_nominate',
          'delegation_action_endorse',
          'delegation_action_appeal',
          'delegation_action_confirm',
          'delegation_action_withdraw',
          'delegation_unavailable_principal_present',
          'delegation_unavailable_proxy_absent',
          'delegation_unavailable_generic',
          'delegation_paused_for_me',
          'candidacy_of',
          'candidacy_nothing_to_confirm',
          'candidacy_needs_cv',
          'candidacy_confirm_warning',
          'candidacy_withdraw_warning',
        ];
        for (final k in keys) {
          expect(english[k], isNotNull, reason: 'en $k');
          expect(arabic[k], isNotNull, reason: 'ar $k');
        }
        expect(
          english['delegation_unavailable_principal_present'],
          'The principal voter is present. Participation on their behalf is currently unavailable.',
        );
        expect(
          arabic['delegation_unavailable_principal_present'],
          'الناخب الموكِّل حاضر، ولا يمكن المشاركة نيابة عنه حالياً.',
        );
        expect(arabic['participate_on_my_behalf'], 'المشاركة عن نفسي');
        expect(arabic['participate_on_behalf_of'], 'المشاركة نيابة عن @name');
        final arabicLetters = RegExp(r'[\u0600-\u06FF]');
        for (final k in keys) {
          expect(arabicLetters.hasMatch(arabic[k]!), isTrue, reason: 'ar $k');
        }
      },
    );

    test('Arabic and English define exactly the same delegation keys', () {
      bool isDelegation(String k) =>
          k.contains('delegat') ||
          k.contains('candidacy_') ||
          k.contains('_on_behalf_of') ||
          k.startsWith('participate_');
      expect(
        arabic.keys.where(isDelegation).toSet(),
        english.keys.where(isDelegation).toSet(),
      );
    });
  });

  // keep the analyzer honest about the unused import in a skipped test
  test('harness sanity', () {
    expect(File('pubspec.yaml').existsSync(), isTrue);
  });
}
