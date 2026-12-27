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
import 'package:election/controllers/electoral_profile_controller.dart';
import 'package:election/controllers/image_controller.dart';
import 'package:election/controllers/theme_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/localization/ar.dart';
import 'package:election/localization/en.dart';
import 'package:election/localization/translate.dart';
import 'package:election/models/delegation.dart';
import 'package:election/models/nomination_allowance.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/delegations/delegation_section.dart';
import 'package:election/screens/electoral_profile/electoral_profile_widgets.dart';
import 'package:election/screens/delegations/represented_candidacy_card.dart';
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
import 'package:get/get.dart' hide FormData;
import 'package:image_picker/image_picker.dart' show XFile;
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
  bool voted = false,
  String photo = '',
}) => {
  '_id': id,
  'status': 'approved',
  'availability': availability,
  'principal': {
    '_id': 'pr-$id',
    'fullName': name,
    'photoURL': photo,
    'voteStatus': voted ? 'Voted' : 'NotVoted',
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

Widget _app(
  Widget child, {
  Locale locale = const Locale('en', 'US'),
  bool bare = false,
}) => GetMaterialApp(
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
  home: bare ? child : mui.Scaffold(body: SingleChildScrollView(child: child)),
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

  ElectoralProfileController profile() => ElectoralProfileController.instance;

  Future<void> load(List<Map<String, dynamic>> assigned) async {
    routeDelegations(_delegations(assigned: assigned));
    await DelegationController.instance.refreshNow();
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
    Get.put(ElectoralProfileController());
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

    test('principal photo, ballot status and candidacy flags', () {
      final d = AssignedDelegation.fromJson(
        _assigned(
          'd1',
          'Alice',
          candidacyStatus: 'Seconded',
          voted: true,
          photo: '/api/storage/p.webp',
        ),
      );
      expect(d.principalPhotoUrl, '/api/storage/p.webp');
      expect(d.principalVoted, isTrue);
      expect(d.candidacy.awaitingConfirmation, isTrue);
      expect(
        AssignedDelegation.fromJson(
          _assigned('d1', 'Alice', candidacyStatus: 'Ready'),
        ).candidacy.awaitingConfirmation,
        isFalse,
      );
    });
  });

  // -------------------------------------------------------------------------
  group('profile list and defaults', () {
    test('a voter without delegations has only the personal profile', () async {
      await load([]);
      expect(profile().hasDelegatedProfiles, isFalse);
      expect(profile().profiles.map((p) => p.id), ['self']);
      expect(profile().isDelegated, isFalse);
      expect(profile().blocked, isFalse);
      expect(profile().delegationFields, isEmpty);
    });

    test('one profile per approved delegation, personal first, personal is the default', () async {
      await load([_assigned('dA', 'Alice'), _assigned('dB', 'Bob')]);
      expect(profile().profiles.map((p) => p.id), ['self', 'dA', 'dB']);
      expect(profile().profiles.first.isSelf, isTrue);
      expect(profile().profiles.first.voterId, 'me');
      expect(profile().selectedDelegationId.value, isNull);
      expect(profile().representedId('me'), 'me');
    });

    test('the actor stays the signed-in voter; the represented voter is the principal', () async {
      await load([_assigned('dA', 'Alice')]);
      expect(profile().select('dA'), ProfileSwitchOutcome.switched);
      expect(profile().representedId('me'), 'pr-dA');
      expect(UserController.instance.userInfo.value!.id, 'me');
      expect(profile().activeName, 'Alice');
    });

    test('unavailable or unknown profiles cannot be chosen', () async {
      await load([
        _assigned('dA', 'Alice', availability: _principalPresent),
        _assigned('dB', 'Bob', availability: _proxyAbsent),
      ]);
      expect(profile().select('dA'), ProfileSwitchOutcome.noop);
      expect(profile().select('dB'), ProfileSwitchOutcome.noop);
      expect(profile().select('forged'), ProfileSwitchOutcome.noop);
      expect(profile().selectedDelegationId.value, isNull);
    });
  });

  // -------------------------------------------------------------------------
  group('profile lifecycle', () {
    test('the profile survives stage navigation and data refreshes', () async {
      await load([_assigned('dA', 'Alice')]);
      profile().select('dA');
      await Future<void>.delayed(Duration.zero);
      await load([_assigned('dA', 'Alice')]); // the periodic refresh
      expect(profile().selectedDelegationId.value, 'dA');
      expect(profile().blocked, isFalse);
    });

    test(
      'logout, account switch and election change clear the profile',
      () async {
        await load([_assigned('dA', 'Alice')]);
        profile().select('dA');
        DelegationController.instance.resetSession();
        profile().resetSession();
        expect(profile().selectedDelegationId.value, isNull);
        expect(profile().loading.value, isFalse);
        expect(profile().profiles.length, 1);
      },
    );

    test('choosing a delegated profile re-fetches its data; actions stay disabled until it arrives', () async {
      await load([_assigned('dA', 'Alice')]);
      final gate = Completer<void>();
      adapter.routes['GET /api/appapi/delegations/'] = (_) async {
        await gate.future;
        return _json(
          200,
          _ok(_delegations(assigned: [_assigned('dA', 'Alice', voted: true)])),
        );
      };
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(profile().loading.value, isTrue);
      expect(profile().blocked, isTrue); // stale data never enables actions
      expect(profile().delegationFields, isEmpty);
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(profile().loading.value, isFalse);
      expect(profile().blocked, isFalse);
      expect(profile().delegationFields, {'delegationId': 'dA'});
      expect(profile().activeVoted, isTrue); // authoritative, fresh status
    });

    test(
      'a late answer for an older selection never settles the newer one',
      () async {
        await load([_assigned('dA', 'Alice')]);
        final gate = Completer<void>();
        adapter.routes['GET /api/appapi/delegations/'] = (_) async {
          await gate.future;
          return _json(200, _err('FORBIDDEN', 'Forbidden'));
        };
        profile().select('dA'); // request 1 in flight (will FAIL later)
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(profile().returnToSelf(), ProfileSwitchOutcome.switched);
        expect(profile().loading.value, isFalse);
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          profile().loadFailed.value,
          isFalse,
        ); // not poisoned by the old one
        expect(profile().blocked, isFalse);
      },
    );

    test('a failed profile load is reported, keeps the profile blocked and can be retried', () async {
      await load([_assigned('dA', 'Alice')]);
      adapter.routes['GET /api/appapi/delegations/'] = (_) =>
          _json(500, _err('INTERNAL_ERROR', 'boom'));
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(profile().loadFailed.value, isTrue);
      expect(profile().blockedReasonKey, 'electoral_profile_load_failed');
      expect(profile().delegationFields, isEmpty);
      routeDelegations(_delegations(assigned: [_assigned('dA', 'Alice')]));
      await profile().retry();
      expect(profile().loadFailed.value, isFalse);
      expect(profile().blocked, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  group('active profile becomes unavailable (no silent fallback)', () {
    test('principal attends: blocked with the reason, nothing sent; absent again: usable again', () async {
      await load([_assigned('dA', 'Alice')]);
      profile().select('dA');
      await Future<void>.delayed(Duration.zero);
      await load([_assigned('dA', 'Alice', availability: _principalPresent)]);
      expect(profile().selectedDelegationId.value, 'dA'); // NOT replaced
      expect(profile().blocked, isTrue);
      expect(
        profile().blockedReasonKey,
        'delegation_unavailable_principal_present',
      );
      expect(profile().delegationFields, isEmpty);
      await load([_assigned('dA', 'Alice', availability: _proxyAbsent)]);
      expect(profile().blockedReasonKey, 'delegation_unavailable_proxy_absent');
      await load([_assigned('dA', 'Alice')]);
      expect(profile().blocked, isFalse);
      expect(profile().delegationFields, {'delegationId': 'dA'});
    });

    test('revoked or disabled: the delegation vanishes, the profile is blocked, only an explicit return leaves it', () async {
      await load([_assigned('dA', 'Alice')]);
      profile().select('dA');
      await Future<void>.delayed(Duration.zero);
      await load([]);
      expect(profile().selectedDelegationId.value, 'dA');
      expect(profile().blocked, isTrue);
      expect(profile().blockedReasonKey, 'delegation_unavailable_generic');
      expect(
        profile().representedId('me'),
        isNull,
      ); // nothing attributed to anybody
      expect(profile().delegationFields, isEmpty);
      expect(profile().returnToSelf(), ProfileSwitchOutcome.switched);
      expect(profile().representedId('me'), 'me');
    });
  });

  // -------------------------------------------------------------------------
  group('switching with unsent or in-flight work', () {
    test('unsent selections need confirmation; cancelling keeps profile and selection', () async {
      await load([_assigned('dA', 'Alice')]);
      VoterController.instance.selectedVoters.addAll(['c1', 'c2']);
      expect(profile().select('dA'), ProfileSwitchOutcome.needsConfirmation);
      // The voter cancels: nothing changed.
      expect(profile().selectedDelegationId.value, isNull);
      expect(VoterController.instance.selectedVoters, ['c1', 'c2']);
    });

    test('confirming discards the draft and never transfers it', () async {
      await load([_assigned('dA', 'Alice')]);
      VoterController.instance.selectedVoters.addAll(['c1', 'c2']);
      expect(profile().confirmSwitch('dA'), ProfileSwitchOutcome.switched);
      expect(VoterController.instance.selectedVoters, isEmpty);
      expect(profile().selectedDelegationId.value, 'dA');
    });

    test('a submission in flight refuses the switch', () async {
      await load([_assigned('dA', 'Alice')]);
      VoterController.instance.isUpdating.value = true;
      expect(profile().switchLocked, isTrue);
      expect(profile().select('dA'), ProfileSwitchOutcome.busy);
      expect(profile().confirmSwitch('dA'), ProfileSwitchOutcome.busy);
      expect(profile().selectedDelegationId.value, isNull);
      VoterController.instance.isUpdating.value = false;
      expect(profile().select('dA'), ProfileSwitchOutcome.switched);
    });

    test('screens register their own guards (an unsent appeal)', () async {
      await load([_assigned('dA', 'Alice')]);
      var discarded = false;
      final owner = Object();
      profile().registerGuard(
        owner,
        ProfileGuard(
          dirty: () => true,
          busy: () => false,
          discard: () => discarded = true,
        ),
      );
      expect(profile().select('dA'), ProfileSwitchOutcome.needsConfirmation);
      profile().confirmSwitch('dA');
      expect(discarded, isTrue);
      profile().unregisterGuard(owner);
    });
  });

  // -------------------------------------------------------------------------
  group('independent allowances and ballots per profile', () {
    Future<void> loadVoters() async {
      adapter.routes['GET /api/appapi/voters/'] = (_) => _json(200, {
        'ok': true,
        'data': [],
        'meta': {
          'page': 1,
          'limit': 20,
          'total': 0,
          'pages': 0,
          'participationAllowances': {
            'me': {
              'voteCount': 10,
              'nominationCount': 2,
              'endorsementCount': 1,
            },
            'pr-dA': {
              'voteCount': 10,
              'nominationCount': 5,
              'endorsementCount': 2,
            },
            'pr-dB': {
              'voteCount': 10,
              'nominationCount': 0,
              'endorsementCount': 0,
            },
          },
        },
      });
      await VoterController.instance.getVoters();
    }

    test('each profile reads its own combined allowance', () async {
      await load([_assigned('dA', 'Alice'), _assigned('dB', 'Bob')]);
      await loadVoters();
      int used(NominationAllowance? a) =>
          a == null ? -1 : a.nominationCount + a.endorsementCount;
      expect(used(VoterController.instance.participationAllowance), 3);
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(used(VoterController.instance.participationAllowance), 7);
      expect(
        VoterController.instance.participationAllowance!.remainingCount,
        3,
      );
      profile().select('dB');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(used(VoterController.instance.participationAllowance), 0);
      expect(
        VoterController.instance.participationAllowance!.remainingCount,
        10,
      );
      profile().returnToSelf();
      await Future<void>.delayed(Duration.zero);
      await VoterController.instance.getVoters();
      expect(used(VoterController.instance.participationAllowance), 3);
    });

    test(
      'no allowance is shown while the delegated profile is still loading',
      () async {
        await load([_assigned('dA', 'Alice')]);
        await loadVoters();
        final gate = Completer<void>();
        adapter.routes['GET /api/appapi/delegations/'] = (_) async {
          await gate.future;
          return _json(
            200,
            _ok(_delegations(assigned: [_assigned('dA', 'Alice')])),
          );
        };
        profile().select('dA');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(VoterController.instance.participationAllowance, isNull);
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(VoterController.instance.participationAllowance, isNotNull);
      },
    );

    test('a principal already voted for does not consume the proxy’s own ballot status', () async {
      await load([_assigned('dA', 'Alice', voted: true)]);
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(profile().activeVoted, isTrue);
      expect(
        UserController.instance.userInfo.value!.voteStatus,
        VoteStatus.notVoted,
      );
      profile().returnToSelf();
      expect(profile().activeVoted, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  group('delegated electoral actions (request bodies)', () {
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

    test(
      'voting: an unusable profile is refused locally, nothing is sent',
      () async {
        await load([_assigned('dA', 'Alice', availability: _principalPresent)]);
        profile().selectedDelegationId.value = 'dA';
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

    test('voting for the active profile sends only the delegation id, then keeps the profile', () async {
      await load([_assigned('dA', 'Alice')]);
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      adapter.routes['POST /api/appapi/voting/'] = (_) =>
          _json(201, _ok({'_id': 'b'}));
      final outcome = await VoterController.instance.submitVoting(
        data: {
          'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
          ...profile().delegationFields,
        },
      );
      expect(outcome, VoteSubmitOutcome.recorded);
      final sent = adapter.bodies['POST /api/appapi/voting/']!.single as Map;
      expect(sent['delegationId'], 'dA');
      expect(sent.keys.toSet(), {'candidateIds', 'delegationId'});
      expect(profile().selectedDelegationId.value, 'dA'); // not switched
    });

    test(
      'a ballot bound to profile A cannot be sent under profile B',
      () async {
        await load([_assigned('dA', 'Alice'), _assigned('dB', 'Bob')]);
        profile().select('dB');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final outcome = await VoterController.instance.submitVoting(
          data: {
            'candidateIds': ['6b24d63e5f6281b7e7ee31cf'],
            'delegationId': 'dA',
          },
        );
        expect(outcome, VoteSubmitOutcome.rejected);
        expect(adapter.calls.where((x) => x.startsWith('POST')), isEmpty);
      },
    );

    test('confirm for the principal: only the principal record and the delegation are sent', () async {
      await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      routeWrites();
      await VoterController.instance.actOnRepresentedCandidacy(
        status: 'Confirmed',
      );
      final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
      expect(body, {
        '_id': 'pr-dA',
        'vCandidateStatus': 'Confirmed',
        'delegationId': 'dA',
      });
      expect(adapter.calls, contains('GET /api/appapi/delegations/'));
    });

    test(
      'withdraw for the principal sends Withdrawn for the principal record',
      () async {
        await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        profile().select('dA');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        routeWrites();
        await VoterController.instance.actOnRepresentedCandidacy(
          status: 'Withdrawn',
        );
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'pr-dA');
        expect(body['vCandidateStatus'], 'Withdrawn');
        expect(body['delegationId'], 'dA');
      },
    );

    test('an unusable profile is never sent for confirm/withdraw', () async {
      await load([
        _assigned(
          'dA',
          'Alice',
          availability: _principalPresent,
          candidacyStatus: 'Seconded',
        ),
      ]);
      profile().selectedDelegationId.value = 'dA';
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
        await load([
          _assigned('dA', 'Alice', candidacyStatus: 'Seconded', hasCv: false),
        ]);
        profile().select('dA');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await VoterController.instance.actOnRepresentedCandidacy(
          status: 'Confirmed',
        );
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        expect(snacks.last, 'err:${'cv_required'.tr}');
      },
    );

    test('a server refusal (principal present) is reported and the delegation revalidated', () async {
      await load([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
      profile().select('dA');
      await Future<void>.delayed(const Duration(milliseconds: 50));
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
    });
  });

  // -------------------------------------------------------------------------
  group('profile menu', () {
    Future<void> pump(
      WidgetTester tester, {
      Locale locale = const Locale('en', 'US'),
    }) async {
      phone(tester);
      await tester.pumpWidget(
        _app(const ElectoralProfileSheet(), locale: locale),
      );
    }

    testWidgets(
      'lists My Profile and each delegated profile with names and labels; the selected one is marked by an icon and a label',
      (tester) async {
        setData([_assigned('dA', 'Alice'), _assigned('dB', 'Bob')]);
        await pump(tester);
        expect(find.text('Me'), findsOneWidget);
        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Bob'), findsOneWidget);
        expect(find.text('My Profile'), findsOneWidget);
        expect(find.text('Delegated Profile'), findsNWidgets(2));
        expect(find.byKey(const Key('profile-selected-self')), findsOneWidget);
        expect(find.byKey(const Key('profile-selected-dA')), findsNothing);
        expect(find.text('Manage delegations'), findsOneWidget);
      },
    );

    testWidgets('Arabic (RTL) wording', (tester) async {
      setData([_assigned('dA', 'علي')]);
      await pump(tester, locale: _ar);
      expect(find.text('ملفي الشخصي'), findsOneWidget);
      expect(find.text('ملف بالوكالة'), findsOneWidget);
      expect(find.text('إدارة التوكيلات'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(ElectoralProfileSheet))),
        TextDirection.rtl,
      );
    });

    testWidgets(
      'unavailable approved profiles are shown disabled with the reason and cannot be chosen',
      (tester) async {
        setData([
          _assigned('dA', 'Alice', availability: _principalPresent),
          _assigned('dB', 'Bob', availability: _proxyAbsent),
        ]);
        await pump(tester);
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
        await tester.tap(
          find.byKey(const Key('profile-dA')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(profile().selectedDelegationId.value, isNull);
      },
    );

    testWidgets(
      'the other profiles are locked while a submission is in flight',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        VoterController.instance.isUpdating.value = true;
        await pump(tester);
        await tester.tap(
          find.byKey(const Key('profile-dA')),
          warnIfMissed: false,
        );
        await tester.pump();
        expect(profile().selectedDelegationId.value, isNull);
      },
    );

    testWidgets('choosing a profile switches to it', (tester) async {
      setData([_assigned('dA', 'Alice')]);
      adapter.routes['GET /api/appapi/delegations/'] = (_) =>
          _json(200, _ok(_delegations(assigned: [_assigned('dA', 'Alice')])));
      phone(tester);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showElectoralProfileSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-dA')));
      await tester.pumpAndSettle();
      expect(profile().selectedDelegationId.value, 'dA');
    });
  });

  group('discarding unsent input when switching', () {
    testWidgets(
      'the voter is asked; cancelling keeps the profile and the selection, confirming discards',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        adapter.routes['GET /api/appapi/delegations/'] = (_) =>
            _json(200, _ok(_delegations(assigned: [_assigned('dA', 'Alice')])));
        VoterController.instance.selectedVoters.addAll(['c1']);
        phone(tester);
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => switchElectoralProfile(context, 'dA'),
                child: const Text('switch'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('switch'));
        await tester.pumpAndSettle();
        expect(find.text('Switch profile?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('profile-discard-cancel')));
        await tester.pumpAndSettle();
        expect(profile().selectedDelegationId.value, isNull);
        expect(VoterController.instance.selectedVoters, ['c1']);

        await tester.tap(find.text('switch'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('profile-discard-confirm')));
        await tester.pumpAndSettle();
        expect(profile().selectedDelegationId.value, 'dA');
        expect(VoterController.instance.selectedVoters, isEmpty);
      },
    );

    testWidgets('a submission in flight shows why the switch is refused', (
      tester,
    ) async {
      setData([_assigned('dA', 'Alice')]);
      VoterController.instance.isUpdating.value = true;
      phone(tester);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => switchElectoralProfile(context, 'dA'),
              child: const Text('switch'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('switch'));
      await tester.pump();
      expect(snacks.single, contains('Wait for the current submission'));
      expect(profile().selectedDelegationId.value, isNull);
    });
  });

  group('persistent active-profile banner', () {
    Future<void> pump(
      WidgetTester tester, {
      Locale locale = const Locale('en', 'US'),
    }) {
      phone(tester);
      return tester.pumpWidget(
        _app(const ActiveProfileBanner(), locale: locale),
      );
    }

    testWidgets('hidden for the personal profile', (tester) async {
      setData([_assigned('dA', 'Alice')]);
      await pump(tester);
      expect(find.byKey(const Key('active-profile-banner')), findsNothing);
    });

    testWidgets(
      'shows who the voter participates for and the explicit way back',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        profile().selectedDelegationId.value = 'dA';
        await pump(tester);
        expect(find.text('Participating on behalf of Alice'), findsOneWidget);
        expect(find.text('Return to my profile'), findsOneWidget);
        expect(find.byKey(const Key('active-profile-reason')), findsNothing);
      },
    );

    testWidgets('Arabic wording', (tester) async {
      setData([_assigned('dA', 'علي')]);
      profile().selectedDelegationId.value = 'dA';
      await pump(tester, locale: _ar);
      expect(find.text('تشارك حالياً بالوكالة عن علي'), findsOneWidget);
      expect(find.text('العودة لملفي الشخصي'), findsOneWidget);
    });

    testWidgets(
      'an unavailable active profile explains why and is not replaced; returning is explicit',
      (tester) async {
        setData([_assigned('dA', 'Alice', availability: _principalPresent)]);
        profile().selectedDelegationId.value = 'dA';
        await pump(tester);
        expect(find.byKey(const Key('active-profile-reason')), findsOneWidget);
        expect(
          find.textContaining('The principal voter is present.'),
          findsOneWidget,
        );
        expect(profile().selectedDelegationId.value, 'dA');
        await tester.tap(find.byKey(const Key('profile-return')));
        await tester.pumpAndSettle();
        expect(profile().selectedDelegationId.value, isNull);
      },
    );

    testWidgets('a revoked profile is reported, not replaced', (tester) async {
      setData([]);
      profile().selectedDelegationId.value = 'dA';
      await pump(tester);
      expect(find.byKey(const Key('active-profile-reason')), findsOneWidget);
      expect(profile().selectedDelegationId.value, 'dA');
    });

    testWidgets('loading and failed states', (tester) async {
      setData([_assigned('dA', 'Alice')]);
      profile().selectedDelegationId.value = 'dA';
      profile().loading.value = true;
      await pump(tester);
      expect(find.text('Loading this profile…'), findsOneWidget);
      profile().loading.value = false;
      profile().loadFailed.value = true;
      await tester.pump();
      expect(find.byKey(const Key('profile-retry')), findsOneWidget);
    });
  });

  group('header avatar', () {
    testWidgets(
      'absent for a voter without delegations; present with a badge icon while delegated',
      (tester) async {
        phone(tester);
        setData([]);
        await tester.pumpWidget(_app(const ProfileAvatarButton(size: 32)));
        expect(find.byKey(const Key('profile-avatar-button')), findsNothing);
        setData([_assigned('dA', 'Alice')]);
        await tester.pump();
        expect(find.byKey(const Key('profile-avatar-button')), findsOneWidget);
        expect(find.byKey(const Key('delegated-avatar-badge')), findsNothing);
        profile().selectedDelegationId.value = 'dA';
        await tester.pump();
        expect(find.byKey(const Key('delegated-avatar-badge')), findsOneWidget);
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

    Future<void> settings(WidgetTester tester) async {
      adapter.routes['GET /api/appapi/electionsettings/'] = (_) =>
          _json(200, _ok({'_id': 'e1', 'stages': [], 'voteCount': 2}));
      // Authoritative, per-voter allowances (the shared nomination + endorsement limit).
      adapter.routes['GET /api/appapi/voters/'] = (_) => _json(200, {
        'ok': true,
        'data': [],
        'meta': {
          'page': 1,
          'limit': 20,
          'total': 0,
          'pages': 0,
          'participationAllowances': {
            'me': {'voteCount': 2, 'nominationCount': 0, 'endorsementCount': 0},
            'pr-dA': {
              'voteCount': 2,
              'nominationCount': 1,
              'endorsementCount': 0,
            },
          },
        },
      });
      await tester.runAsync(() async {
        await ElectionSettingController.instance.getElectionSettings();
        await VoterController.instance.getVoters();
      });
    }

    Widget tile(VotersModel v) =>
        nominations.VotersTile(voter: v, listIndex: 0, subtitle: 'list');

    void routeWrites() {
      adapter.routes['PATCH /api/appapi/voters/'] = (_) =>
          _json(200, _ok({'_id': 'cand'}));
      adapter.routes['GET /api/appapi/voters/'] = (_) =>
          _json(200, {'ok': true, 'data': [], 'meta': null});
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
      expect(body['nominatedBy'], 'me'); // the voter themself
    });

    testWidgets(
      'nominating for the active profile: summary names the voter; body carries the principal and the delegation',
      (tester) async {
        phone(tester);
        await settings(tester);
        setData([_assigned('dA', 'Alice')]);
        routeWrites();
        profile().selectedDelegationId.value = 'dA';
        await tester.pumpWidget(_app(tile(candidate)));
        await tester.tap(find.widgetWithText(MyElevatedButton, 'nominate'.tr));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Nominate the candidate — on behalf of Alice'),
          findsOneWidget,
        );
        await tapAsync(tester, _confirmInDialog);
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'cand');
        expect(body['nominatedBy'], 'pr-dA'); // the principal, never the proxy
        expect(body['delegationId'], 'dA');
        expect(body['vCandidateStatus'], 'Nominated');
      },
    );

    testWidgets('endorsing for the active profile', (tester) async {
      phone(tester);
      await settings(tester);
      setData([_assigned('dA', 'Alice')]);
      routeWrites();
      profile().selectedDelegationId.value = 'dA';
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

    testWidgets('an unusable active profile disables nominate and endorse', (
      tester,
    ) async {
      phone(tester);
      await settings(tester);
      setData([_assigned('dA', 'Alice', availability: _principalPresent)]);
      profile().selectedDelegationId.value = 'dA';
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

    void choose(List<Map<String, dynamic>> assigned) {
      setData(assigned);
      profile().selectedDelegationId.value = assigned.first['_id'] as String;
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

    testWidgets('hidden for the personal profile', (tester) async {
      setData([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
      await pumpCard(tester);
      expect(find.byKey(const Key('represented-candidacy')), findsNothing);
    });

    testWidgets(
      'shows both actions naming the principal; withdrawal asks for explicit confirmation',
      (tester) async {
        choose([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        routeWrites();
        await pumpCard(tester);
        expect(find.text('Candidacy of Alice'), findsOneWidget);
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
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        await tapAsync(tester, _confirmInDialog);
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['_id'], 'pr-dA');
        expect(body['vCandidateStatus'], 'Withdrawn');
        expect(body['delegationId'], 'dA');
      },
    );

    testWidgets(
      'confirmation names the voter and sends only after the dialog',
      (tester) async {
        choose([_assigned('dA', 'Alice', candidacyStatus: 'Seconded')]);
        routeWrites();
        await pumpCard(tester);
        await tester.tap(find.byKey(const Key('represented-confirm')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Confirm the nomination — on behalf of Alice'),
          findsOneWidget,
        );
        expect(adapter.calls.where((x) => x.startsWith('PATCH')), isEmpty);
        await tapAsync(tester, _confirmInDialog);
        final body = adapter.bodies['PATCH /api/appapi/voters/']!.single as Map;
        expect(body['vCandidateStatus'], 'Confirmed');
      },
    );

    testWidgets('nothing to confirm: explained, no buttons', (tester) async {
      choose([_assigned('dA', 'Alice', candidacyStatus: 'Ready')]);
      await pumpCard(tester);
      expect(find.byKey(const Key('candidacy-none')), findsOneWidget);
      expect(find.byKey(const Key('represented-confirm')), findsNothing);
    });

    testWidgets('an unusable profile disables both buttons', (tester) async {
      choose([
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
      choose([_assigned('dA', 'علي', candidacyStatus: 'Seconded')]);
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
      'the appeal sheet has no identity selector; it shows the active profile and sends its delegation',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        profile().selectedDelegationId.value = 'dA';
        await tester.pumpWidget(
          _app(
            const SizedBox(
              height: 900,
              child: AppealBottomSheet(type: 'Member', title: 'Appeal'),
            ),
          ),
        );
        expect(find.byKey(const Key('vote-identity')), findsNothing);
        expect(find.text('Participate on my own behalf'), findsNothing);
        expect(
          find.text('Submit the appeal — on behalf of Alice'),
          findsOneWidget,
        );
        expect(profile().delegationFields, {'delegationId': 'dA'});
      },
    );

    testWidgets(
      'the sheet registers an unsent appeal and a submission in flight with the switcher',
      (tester) async {
        setData([_assigned('dA', 'Alice')]);
        await tester.pumpWidget(
          _app(
            const SizedBox(
              height: 900,
              child: AppealBottomSheet(type: 'Member', title: 'Appeal'),
            ),
          ),
        );
        expect(profile().hasUnsentInput, isFalse);
        await tester.enterText(
          find.byType(EditableText).first,
          'objection text',
        );
        await tester.pump();
        expect(profile().hasUnsentInput, isTrue);
        expect(profile().select('dA'), ProfileSwitchOutcome.needsConfirmation);
      },
    );

    testWidgets('an attachment is uploaded to the private appeals folder', (
      tester,
    ) async {
      final folder = Directory.systemTemp.createTempSync('appeal');
      addTearDown(() => folder.deleteSync(recursive: true));
      final picked = File('${folder.path}/proof.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
          ),
        );
      const stored = '/api/storage/appeals/proof.webp';
      adapter.routes['POST /api/appapi/storage/'] = (_) =>
          _json(200, {'ok': true, 'fileUrl': stored});
      adapter.routes['POST /api/appapi/appeal/'] = (_) => _json(200, _ok({}));
      routeDelegations(_delegations(assigned: [_assigned('dA', 'Alice')]));
      setData([_assigned('dA', 'Alice')]);
      profile().selectedDelegationId.value = 'dA';
      phone(tester);

      await tester.pumpWidget(
        _app(
          const SizedBox(
            height: 800,
            child: AppealBottomSheet(type: 'Member', title: 'Appeal'),
          ),
        ),
      );
      PackageInfoController.instance.addImage(XFile(picked.path));
      await tester.enterText(find.byType(EditableText).first, 'objection text');
      await tester.pump();
      await tester.ensureVisible(find.byType(MyElevatedButton));
      await tester.pump();
      await tapAsync(tester, find.byType(MyElevatedButton));

      final upload =
          adapter.bodies['POST /api/appapi/storage/']!.single as FormData;
      expect(Map.fromEntries(upload.fields), {'directory': 'appeals'});
      expect(upload.files.single.key, 'file');
      final appeal = adapter.bodies['POST /api/appapi/appeal/']!.single as Map;
      expect(appeal['attachments'], [stored]);
      expect(appeal['delegationId'], 'dA');
      expect(snacks.single, startsWith('ok:'));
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

    testWidgets('the management screen reuses the existing delegation UI', (
      tester,
    ) async {
      phone(tester);
      setData([_assigned('dA', 'Alice')]);
      await tester.pumpWidget(
        _app(const DelegationsManagementScreen(), bare: true),
      );
      expect(find.text('Manage delegations'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  group('localization and removal of per-stage selectors', () {
    test(
      'every profile key exists in both languages with the approved wording',
      () {
        const keys = [
          'electoral_profile_menu_title',
          'electoral_profile_mine',
          'electoral_profile_delegated',
          'electoral_profile_manage',
          'electoral_profile_banner',
          'electoral_profile_return',
          'electoral_profile_selected',
          'electoral_profile_loading',
          'electoral_profile_load_failed',
          'electoral_profile_retry',
          'electoral_profile_discard_title',
          'electoral_profile_discard_content',
          'electoral_profile_discard_confirm',
          'electoral_profile_busy',
          'electoral_profile_blocked_hint',
          'electoral_profile_voting_as_self',
          'electoral_profile_voted_for',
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
        expect(arabic['electoral_profile_mine'], 'ملفي الشخصي');
        expect(arabic['electoral_profile_delegated'], 'ملف بالوكالة');
        expect(arabic['electoral_profile_manage'], 'إدارة التوكيلات');
        expect(
          arabic['electoral_profile_banner'],
          'تشارك حالياً بالوكالة عن @name',
        );
        expect(arabic['electoral_profile_return'], 'العودة لملفي الشخصي');
        expect(
          arabic['delegation_unavailable_principal_present'],
          'الناخب الموكِّل حاضر، ولا يمكن المشاركة نيابة عنه حالياً.',
        );
        final arabicLetters = RegExp(r'[\u0600-\u06FF]');
        for (final k in keys) {
          expect(arabicLetters.hasMatch(arabic[k]!), isTrue, reason: 'ar $k');
        }
      },
    );

    test('Arabic and English define the same profile/delegation keys', () {
      bool relevant(String k) =>
          k.contains('delegat') ||
          k.contains('candidacy_') ||
          k.startsWith('electoral_profile_');
      expect(
        arabic.keys.where(relevant).toSet(),
        english.keys.where(relevant).toSet(),
      );
    });

    test('the removed per-stage selector wording and code are gone', () {
      for (final k in [
        'participate_as',
        'participate_on_my_behalf',
        'participate_on_behalf_of',
        'nominate_on_behalf_of',
        'delegation_vote_identity',
        'vote_on_my_behalf',
      ]) {
        expect(english.containsKey(k), isFalse, reason: k);
        expect(arabic.containsKey(k), isFalse, reason: k);
      }
      final offenders = <String>[];
      for (final f in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final text = f.readAsStringSync();
        for (final gone in [
          'ParticipationIdentitySelector',
          'VoteIdentitySelector',
          'selectIdentity(',
          'enterAction(',
          'leaveAction(',
        ]) {
          if (text.contains(gone)) offenders.add('${f.path}: $gone');
        }
      }
      expect(offenders, isEmpty);
    });
  });
}
