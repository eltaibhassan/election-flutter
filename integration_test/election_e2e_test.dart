// Full election lifecycle E2E, run on a simulator against an ISOLATED backend.
//
//   flutter test integration_test/election_e2e_test.dart -d <simulator> \
//     --dart-define=BASE_URL=http://127.0.0.1:3005 \
//     --dart-define=E2E_CONTROL_URL=http://127.0.0.1:3006 \
//     --dart-define=E2E_LOSSY_URL=http://127.0.0.1:3007 \
//     --dart-define=E2E_PHONE_1=... --dart-define=E2E_OTP_1=... \
//     --dart-define=E2E_PHONE_2=... --dart-define=E2E_OTP_2=...
//
// Credentials are Firebase *fictional test numbers* passed at run time; none are
// stored in source. `appVerificationDisabledForTesting` only works for those
// fictional numbers and does not touch backend authorization. The control
// service stands in for committee dashboard actions (stage changes,
// attendance, appeal review) on the isolated database only.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:election/api.dart';
import 'package:election/controllers/auth_rep.dart';
import 'package:election/controllers/election_setting_controller.dart';
import 'package:election/controllers/user_controller.dart';
import 'package:election/controllers/voiting.controller.dart';
import 'package:election/controllers/voters_controller.dart';
import 'package:election/enjection.dart';
import 'package:election/firebase_options.dart';
import 'package:election/main.dart';
import 'package:election/models/voters.dart';
import 'package:election/screens/home/root_screen.dart';
import 'package:election/screens/home/stages/stages/07-voting/voting.dart';
import 'package:election/utils/function/pub_funtion.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:integration_test/integration_test.dart';

const controlUrl = String.fromEnvironment('E2E_CONTROL_URL');
const lossyUrl = String.fromEnvironment('E2E_LOSSY_URL');
const phone1 = String.fromEnvironment('E2E_PHONE_1');
const otp1 = String.fromEnvironment('E2E_OTP_1');
const phone2 = String.fromEnvironment('E2E_PHONE_2');
const otp2 = String.fromEnvironment('E2E_OTP_2');

// Voter ids of the seeded test election (copied into the isolated DB).
const v1 = '6b24d6065f6281b7e7ee31cd'; // account 1
const v2 = '6b24d63e5f6281b7e7ee31cf'; // account 2
const v3 = '6b24d6625f6281b7e7ee31d1';
const v4 = '6b24d67c5f6281b7e7ee31d3';

final snacks = <String>[];
final log = <String>[];

void record(String line) {
  log.add(line);
  // ignore: avoid_print
  print('E2E | $line');
}

Future<Map<String, dynamic>> control(String op, [Map? body]) async {
  final client = HttpClient();
  try {
    final req = await client.postUrl(Uri.parse('$controlUrl/$op'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body ?? {}));
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) throw StateError('control $op: $text');
    return jsonDecode(text) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<Map<String, dynamic>> voterState(String tail) async {
  final s = await control('state');
  return (s['voters'] as List).cast<Map<String, dynamic>>().firstWhere(
    (v) => (v['tail'] as String).endsWith(tail),
  );
}

Future<List> ballots() async => (await control('state'))['ballots'] as List;

/// Polls [cond] for up to [timeout].
Future<void> until(
  bool Function() cond, {
  Duration timeout = const Duration(seconds: 30),
  String what = 'condition',
}) async {
  final end = DateTime.now().add(timeout);
  while (!cond()) {
    if (DateTime.now().isAfter(end)) throw StateError('timeout: $what');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

Future<void> login(String phone, String otp) async {
  final auth = AuthenController.instance;
  if (auth.isLoggedIn) await auth.logout();
  await until(() => !auth.isLoggedIn, what: 'signed out');
  // Same steps as PhoneAuthScreen -> OtpScreen.
  final status = await UserController.instance.checkUser(q: phone);
  expect(status, 'Ok', reason: 'checkuser for test account');
  auth.verificationId.value = '';
  await auth.phoneAuthentication(phone);
  await until(
    () => auth.verificationId.value.isNotEmpty || auth.isLoggedIn,
    what: 'code sent',
  );
  if (!auth.isLoggedIn) {
    expect(await auth.verifyOTP(otp), isTrue, reason: 'OTP accepted');
  }
  await until(
    () => UserController.instance.userInfo.value != null,
    what: 'profile loaded',
  );
}

Future<dio.Response> rawPatch(Map<String, dynamic> data) =>
    Api.patchApi(path: Paths.voters, data: data);

Future<String> errorKeyOf(Future<Object?> Function() call) async {
  try {
    await call();
    return 'NO_ERROR';
  } catch (e) {
    return Api.toApiException(e).message;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const isolated = bool.fromEnvironment('E2E_ISOLATED', defaultValue: false);
  if (!isolated ||
      controlUrl.isEmpty ||
      lossyUrl.isEmpty ||
      phone1.isEmpty ||
      phone2.isEmpty ||
      otp1.isEmpty ||
      otp2.isEmpty) {
    testWidgets(
      'A–H full election lifecycle (requires isolated environment)',
      (_) async {},
      skip: true, // No verified isolated backend or authorized test accounts.
    );
    return;
  }

  setUpAll(() async {
    expect(controlUrl, isNotEmpty, reason: 'E2E_CONTROL_URL required');
    expect(phone1.isNotEmpty && phone2.isNotEmpty, isTrue);
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await FirebaseAuth.instance.setSettings(
      appVerificationDisabledForTesting: true,
    );
    await GetStorage.init();
    DependencyInjection.init();
    debugSnackOverride = (d, {required bool success}) {
      snacks.add('${success ? 'OK' : 'ERR'}:$d');
      record('snack ${success ? 'OK' : 'ERR'} "$d"');
    };
    await control('reset');
  });

  testWidgets('A–H full election lifecycle', (tester) async {
    final voters = VoterController.instance;
    final settings = ElectionSettingController.instance;
    final results = VoitingController.instance;

    // Real app shell: splash -> session restore -> home. Needed so GetX
    // lifecycle (onReady) and navigation run exactly as in production.
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(seconds: 1));

    // ---------- A. Authentication ----------
    await control('stage', {'name': 'CandidateNominations'});
    await login(phone1, otp1);
    expect(UserController.instance.userInfo.value!.id, v1);
    record(
      'A1 account 1 signed in, profile ${UserController.instance.userInfo.value!.id}',
    );
    expect(await settings.getElectionSettings(), isTrue);
    expect(settings.currentStage?.name, 'CandidateNominations');
    record('A2 settings loaded, current stage ${settings.currentStage?.name}');

    // ---------- B. Setup visible in Flutter ----------
    expect(await voters.getVoters(), isTrue);
    expect(voters.voters!.meta.total, 5);
    record('B1 voters list total=${voters.voters!.meta.total}');

    // ---------- C. Nominations ----------
    await voters.updateVotersApi(
      fieldToUpdate: {
        '_id': v2,
        'nominatedBy': v2,
        'vCandidateStatus': 'Nominated',
      },
    );
    await voters.updateVotersApi(
      fieldToUpdate: {
        '_id': v3,
        'nominatedBy': v3,
        'vCandidateStatus': 'Nominated',
      },
    );
    expect((await voterState('33222222'))['cand'], 'Nominated');
    expect((await voterState('33333333'))['nominatedBy'], '33111111');
    record(
      'C1 account 1 nominated v2 and v3 (DB: Nominated, nominatedBy=acct1)',
    );

    final selfSecond = await errorKeyOf(
      () => rawPatch({
        '_id': v2,
        'secondedBy': v2,
        'vCandidateStatus': 'Seconded',
      }),
    );
    expect(selfSecond, 'FORBIDDEN');
    record('C2 nominator seconding own nominee rejected: $selfSecond');

    final dupNominate = await errorKeyOf(
      () => rawPatch({
        '_id': v2,
        'nominatedBy': v2,
        'vCandidateStatus': 'Nominated',
      }),
    );
    expect(dupNominate, 'already_nominated');
    record('C3 duplicate nomination rejected: $dupNominate');

    final protected = await errorKeyOf(
      () => rawPatch({'_id': v1, 'voteStatus': 'Voted'}),
    );
    expect(protected, 'FORBIDDEN');
    record('C4 self-update of protected voteStatus rejected: $protected');

    await login(phone2, otp2);
    expect(UserController.instance.userInfo.value!.id, v2);
    record('A3 logout + account 2 signed in; previous session state cleared');
    await voters.updateVotersApi(
      fieldToUpdate: {
        '_id': v3,
        'secondedBy': v3,
        'vCandidateStatus': 'Seconded',
      },
    );
    expect((await voterState('33333333'))['cand'], 'Seconded');
    record('C5 account 2 seconded v3 (DB: Seconded, secondedBy=acct2)');
    final selfSecond2 = await errorKeyOf(
      () => rawPatch({
        '_id': v2,
        'secondedBy': v2,
        'vCandidateStatus': 'Seconded',
      }),
    );
    expect(selfSecond2, 'FORBIDDEN');
    record('C6 self-seconding rejected: $selfSecond2');
    // v2 is seconded by another member (committee-side, v4) to proceed.
    await control('voter', {
      'tail': '33222222',
      'set': {'secondedBy': '33444444', 'vCandidateStatus': 'Seconded'},
    });

    await control('stage', {'name': 'ConfirmAndWithdrow'});
    await settings.getElectionSettings();
    final wrongStage = await errorKeyOf(
      () => rawPatch({
        '_id': v4,
        'nominatedBy': v4,
        'vCandidateStatus': 'Nominated',
      }),
    );
    expect(wrongStage, 'FORBIDDEN');
    record('C7 nomination outside the nomination stage rejected: $wrongStage');
    await voters.updateVotersApi(
      fieldToUpdate: {'_id': v2, 'vCandidateStatus': 'Confirmed'},
    );
    expect((await voterState('33222222'))['cand'], 'Confirmed');
    record('C8 account 2 confirmed own candidacy (DB: Confirmed)');
    await control('voter', {
      'tail': '33333333',
      'set': {'vCandidateStatus': 'Confirmed'},
    });

    // ---------- D/E. Voting ----------
    await control('stage', {'name': 'PublicationFinalCandidatesList'});
    final early = await voters.submitVoting(
      data: {
        'candidateIds': [v2],
      },
    );
    expect(early, VoteSubmitOutcome.rejected);
    expect(snacks.last, 'ERR:${'VOTING_STAGE_NOT_ACTIVE'.tr}');
    expect(await ballots(), isEmpty);
    record(
      'D1 vote outside the voting stage rejected (VOTING_STAGE_NOT_ACTIVE), 0 ballots',
    );

    final notPublished = await errorKeyOf(() => Api.getApi(path: Paths.voting));
    expect(notPublished, 'results_not_published');
    record('F0 results before publication rejected: $notPublished');

    await control('stage', {'name': 'Voting'});
    await settings.getElectionSettings();
    await voters.getVoters();
    final candidateIds = voters.voters!.data.map((v) => v.id).toSet();
    expect(candidateIds, {v2, v3});
    record(
      'D2 voting list shows only Confirmed candidates: ${candidateIds.length}',
    );

    final invalid = await voters.submitVoting(
      data: {
        'candidateIds': [v4],
      },
    );
    expect(invalid, VoteSubmitOutcome.rejected);
    expect(snacks.last, 'ERR:${'INVALID_CANDIDATES'.tr}');
    record('D3 ballot with a non-candidate rejected (INVALID_CANDIDATES)');

    final tooMany = await voters.submitVoting(
      data: {
        'candidateIds': [v2, v3, v1, v4],
      },
    );
    expect(tooMany, VoteSubmitOutcome.rejected);
    expect(snacks.last, 'ERR:${'INVALID_BALLOT'.tr}');
    record('D4 ballot above voteCount rejected (INVALID_BALLOT)');

    // Double tap: two submissions fired in the same frame.
    final a = voters.submitVoting(
      data: {
        'candidateIds': [v2, v3],
      },
    );
    final b = voters.submitVoting(
      data: {
        'candidateIds': [v2, v3],
      },
    );
    final outcomes = await Future.wait([a, b]);
    expect(
      outcomes,
      containsAll([VoteSubmitOutcome.recorded, VoteSubmitOutcome.ignored]),
    );
    expect(await ballots(), hasLength(1));
    expect((await voterState('33222222'))['vote'], 'Voted');
    expect(
      UserController.instance.userInfo.value!.voteStatus,
      VoteStatus.voted,
      reason: 'app state must reflect the recorded vote',
    );
    record(
      'D5 double tap -> $outcomes; DB holds exactly 1 ballot; acct2 Voted',
    );

    final dup = await errorKeyOf(
      () => Api.postApi(
        path: Paths.voting,
        data: {
          'candidateIds': [v2],
        },
      ),
    );
    expect(dup, 'ALREADY_VOTED');
    expect(await ballots(), hasLength(1));
    record(
      'D6 direct duplicate POST rejected by backend: $dup; still 1 ballot',
    );

    // UI: the real home screen picks the Voting stage and reflects the
    // recorded vote (no submit button).
    Get.offAll(() => const RootScreen());
    for (var i = 0; i < 20 && find.byType(Voting).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Voting), findsOneWidget);
    expect(find.text('you_have_already_voted'.tr), findsOneWidget);
    expect(find.text('submit_votes'.tr), findsNothing);
    record('D7 home renders Voting stage with "already voted" chip, no submit');

    // Ineligible voter (attendance required, not attended).
    await control('voter', {
      'tail': '33111111',
      'set': {'attendedStatus': 'NotAttended'},
    });
    await login(phone1, otp1);
    final ineligible = await voters.submitVoting(
      data: {
        'candidateIds': [v2],
      },
    );
    expect(ineligible, VoteSubmitOutcome.rejected);
    expect(snacks.last, 'ERR:${'attend_required'.tr}');
    expect(await ballots(), hasLength(1));
    record('D8 non-attended voter rejected (ATTENDANCE_REQUIRED)');
    await control('voter', {
      'tail': '33111111',
      'set': {'attendedStatus': 'Attended'},
    });

    // E. Response lost after submission: the server commits the ballot, then
    // the connection drops before the reply (lossy proxy). The app must
    // verify the authoritative status instead of assuming failure.
    final normalBase = Api.dioClient.options.baseUrl;
    Api.dioClient.interceptors.insert(
      0,
      dio.InterceptorsWrapper(
        onRequest: (o, h) {
          if (o.method == 'POST' && o.path == Paths.voting) {
            o.baseUrl = lossyUrl;
          }
          h.next(o);
        },
      ),
    );
    VoteSubmitOutcome lost;
    try {
      lost = await voters.submitVoting(
        data: {
          'candidateIds': [v2],
        },
      );
    } finally {
      Api.dioClient.interceptors.removeAt(0);
      Api.dioClient.options.baseUrl = normalBase;
    }
    record('E1 response dropped after commit -> outcome $lost');
    expect(lost, VoteSubmitOutcome.recorded);
    expect(await ballots(), hasLength(2));
    expect(
      UserController.instance.userInfo.value!.voteStatus,
      VoteStatus.voted,
    );
    expect(snacks.last, 'OK:${'vote_submitted_successfully'.tr}');
    record(
      'E2 app verified the vote server-side; DB holds 2 ballots, no retry',
    );

    final retry = await voters.submitVoting(
      data: {
        'candidateIds': [v2],
      },
    );
    expect(retry, VoteSubmitOutcome.alreadyVoted);
    expect(await ballots(), hasLength(2));
    record('E3 a manual re-submit is blocked; still 2 ballots');

    // ---------- F. Results ----------
    await control('stage', {'name': 'PublicationResultsObjections'});
    await settings.getElectionSettings();
    expect(settings.isResultsStage, isTrue);
    expect(await results.getVoting(), isTrue);
    final hidden = results.results!.data;
    expect(hidden.every((r) => !r.voteCountsVisible && r.votes == 0), isTrue);
    record('F1 preliminary results with counts unpublished: tallies redacted');

    await control('election', {
      'set': {'showAllCandidateVotes': true},
    });
    await results.getVoting();
    final byId = {for (final r in results.results!.data) r.candidateId: r};
    expect(byId[v2]!.votes, 2);
    expect(byId[v3]!.votes, 1);
    expect(byId[v2]!.rank, 1);
    expect(byId[v3]!.rank, 2);
    record('F2 totals v2=2 (rank 1), v3=1 (rank 2) match the 2 ballots cast');

    // ---------- G. Appeals ----------
    final tmp = File('${Directory.systemTemp.path}/e2e-appeal.png');
    await tmp.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
      ),
    );
    final url = await Api.uploadFile(
      path: Paths.storage,
      formData: dio.FormData.fromMap({
        'file': await dio.MultipartFile.fromFile(tmp.path, filename: 'a.png'),
      }),
    );
    expect(url, isNotNull);
    record('G1 attachment uploaded');
    final res = await Api.postApi(
      path: Paths.appeal,
      data: {
        'type': 'Result',
        'filedAgainst': null,
        'summary': 'E2E appeal',
        'attachments': [url],
      },
    );
    expect(res.data['ok'], isTrue);
    final appeals = (await control('state'))['appeals'] as List;
    expect(appeals.single['status'], 'Pending');
    expect(appeals.single['attachments'], 1);
    record('G2 appeal submitted (DB: Pending, 1 attachment)');
    final wrongType = await errorKeyOf(
      () => Api.postApi(
        path: Paths.appeal,
        data: {'type': 'Member', 'summary': 'x', 'attachments': []},
      ),
    );
    expect(wrongType, 'FORBIDDEN');
    record('G3 appeal type not allowed in this stage rejected: $wrongType');
    await control('appealStatus', {
      'id': appeals.single['id'],
      'status': 'Acceptable',
    });
    record('G4 committee set appeal to Acceptable (no appeal list in Flutter)');

    // ---------- H. Permissions ----------
    final staff = await errorKeyOf(
      () => Api.getApi(path: '/api/settings/elections/'),
    );
    expect(
      staff,
      anyOf('UNAUTHORIZED', 'FORBIDDEN', 'number_is_not_registered'),
    );
    record('H1 voter token on staff settings API rejected: $staff');
    final adminPoll = await errorKeyOf(
      () => Api.postApi(path: Paths.polls, data: {}),
    );
    expect(adminPoll, isNot('NO_ERROR'));
    record('H2 voter creating a poll rejected: $adminPoll');

    // ---------- F (final) ----------
    await control('stage', {'name': 'PublicationFinalResults'});
    await settings.getElectionSettings();
    await results.getVoting();
    expect(results.results!.data.first.candidateId, v2);
    record('F3 final results published; top-ranked candidate v2');

    await AuthenController.instance.logout();
    await until(() => !AuthenController.instance.isLoggedIn, what: 'logout');
    expect(UserController.instance.userInfo.value, isNull);
    expect(voters.voters, isNull);
    expect(results.results, isNull);
    record('A4 logout cleared Firebase session and all session state');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
